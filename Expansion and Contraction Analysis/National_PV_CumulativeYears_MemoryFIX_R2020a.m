unction National_PV_CumulativeYears_MemoryFIX_R2020a()
% =========================================================================
% China PV cumulative detection years (2017-2024) - MATLAB R2020a
% MEMORY FIX for 'imread(...,PixelRegion,...)' failures on huge TIFFs.
%
% - Loads TIFF tiles / strips using Tiff.readEncodedTile/readEncodedStrip;
%   never calls readgeoraster on a complete provincial TIFF.
% - Handles UNCOMPRESSED huge strips with direct file reads.
% - For huge COMPRESSED strips, attempts a one-time GDAL retile if available;
%   otherwise stops with an actionable error, without corrupting results.
% - Saves an on-disk checkpoint after EACH completed province and resumes.
% - Produces a 600-DPI OVERVIEW figure, small overview GeoTIFF and exact
%   nationwide / provincial COUNTS of 1-8 years. No 10m national mosaic.
%
% IMPORTANT: source TIFF values 0..8 must represent SUM of 8 annual PV masks.
% File name must include 光伏存续寿命 or 存续寿命 / Lifetime.
% The heatmap shows the MEAN detection years among PV pixels in each overview
% cell (conditional mean), NOT the full-resolution PV pixel class raster.
% =========================================================================
clc;

%% ---------- User settings ----------
rootDir = 'F:\minexperiment\output\扩张和收缩分析';
outDir  = fullfile(rootDir,'National_Cumulative_Detection_Years');
if ~exist(outDir,'dir'), mkdir(outDir); end

BLOCK = 256;             % Smaller analysis chunks; TIFF units are read separately
MAP_COLS = 1800;         % Small national preview grid, not the source resolution
MAP_ROWS = 1100;
MAX_DECODE_MB = 32;     % Max bytes decoded in a single TIFF tile / strip
RAW_ROWS = 16;          % For huge uncompressed strips, rows per direct fread
provinceShp = '';       % Optional geographic provincial boundary shapefile
WRITE_OVERVIEW_TIF = true;
RESUME_FROM_CHECKPOINT = true;

checkpointPath = fullfile(outDir,'_National_CumulativeYears_Checkpoint.mat');

%% ---------- Discover exactly one TIFF per province ----------
folders = dir(rootDir);
folders = folders([folders.isdir]);
fileList = {};
provNames = {};
for j=1:numel(folders)
    nm = folders(j).name;
    if ismember(nm,{'.','..','National_Cumulative_Detection_Years'}), continue; end
    fd = fullfile(rootDir,nm);
    found = dir(fullfile(fd,'*光伏存续寿命*.tif'));
    if isempty(found), found=dir(fullfile(fd,'*存续寿命*.tif')); end
    if isempty(found), found=dir(fullfile(fd,'*Lifetime*.tif')); end
    if isempty(found), found=dir(fullfile(fd,'*lifetime*.tif')); end
    if isempty(found), continue; end
    assert(numel(found)==1,'省份%s找到多个待选TIFF，请保留唯一源文件。',nm);
    provNames{end+1,1}=nm; %#ok<AGROW>
    fileList{end+1,1}=fullfile(fd,found(1).name); %#ok<AGROW>
end
N=numel(fileList);
fprintf('发现 %d 个省级累计识别年数影像。\n',N);
assert(N==34,'需要34个省份，现在找到%d个；请核对文件夹。',N);
[provNames,ix]=sort(provNames);
fileList=fileList(ix);

%% ---------- Read ONLY spatial metadata + source signatures ----------
meta=repmat(struct('nRows',0,'nCols',0,'dx',0,'dy',0,'x0',0,'y0',0, ...
    'xmin',0,'xmax',0,'ymin',0,'ymax',0),N,1);
fileBytes=zeros(N,1); fileDatenum=zeros(N,1);
for p=1:N
    meta(p)=geo_meta_only(fileList{p});
    fi=dir(fileList{p});
    fileBytes(p)=fi.bytes;
    fileDatenum(p)=fi.datenum;
    fprintf('源影像 %2d/%d %-14s %7d x %7d\n',p,N,provNames{p}, ...
        meta(p).nRows,meta(p).nCols);
end

xmin=min([meta.xmin]); xmax=max([meta.xmax]);
ymin=min([meta.ymin]); ymax=max([meta.ymax]);
assert(xmin>=-180 && xmax<=180 && ymin>=-90 && ymax<=90, ...
    '源文件似乎并非经纬度坐标；本程序要求经纬度栅格。');
lonMin=floor(xmin*2)/2-0.25;
lonMax=ceil(xmax*2)/2+0.25;
latMin=floor(ymin*2)/2-0.25;
latMax=ceil(ymax*2)/2+0.25;
dlon=(lonMax-lonMin)/MAP_COLS;
dlat=(latMax-latMin)/MAP_ROWS;

%% ---------- Resume after last successfully completed province ----------
if RESUME_FROM_CHECKPOINT && exist(checkpointPath,'file')==2
    C=load(checkpointPath);
    assert(isequal(C.fileList,fileList) && isequal(C.provNames,provNames), ...
        '省份文件列表已变动。请删掉旧checkpoint后再运行。');
    assert(isequal(C.fileBytes,fileBytes) && isequal(C.fileDatenum,fileDatenum), ...
        '某源TIFF被修改过。旧checkpoint已失效，请删除后再运行。');
    assert(C.MAP_COLS==MAP_COLS && C.MAP_ROWS==MAP_ROWS, ...
        '概览网格改变。请删除旧checkpoint后再运行。');
    countMap=C.countMap; sumMap=C.sumMap;
    nationalCounts=C.nationalCounts;
    provinceCounts=C.provinceCounts;
    done=C.done;
    fprintf('\n已恢复检查点：完成 %d/%d 省，已完成省份不再重算。\n',sum(done),N);
else
    countMap=zeros(MAP_ROWS,MAP_COLS,'double');
    sumMap=zeros(MAP_ROWS,MAP_COLS,'double');
    nationalCounts=zeros(8,1,'double');
    provinceCounts=zeros(N,8,'double');
    done=false(N,1);
end

%% ---------- Stream all 34 source rasters ----------
for p=1:N
    if done(p)
        fprintf('跳过已完成 %2d/%d: %s\n',p,N,provNames{p});
        continue;
    end
    f=fileList{p}; M=meta(p);
    fprintf('\n===== %d/%d: %s =====\n',p,N,provNames{p});
    t=Tiff(f,'r');
    try
        spp=double(t.getTag('SamplesPerPixel'));
        bits=double(t.getTag('BitsPerSample'));
        assert(spp==1 && numel(bits)==1,'影像不是单波段: %s',f);
        bytesPerPixel=bits/8;
        assert(bytesPerPixel>=1 && mod(bytesPerPixel,1)==0, ...
            '暂不支持小于8bit的压缩位图: %s',f);

        tiled=t.isTiled();
        if tiled
            unitH=double(t.getTag('TileLength'));
            unitW=double(t.getTag('TileWidth'));
        else
            unitH=min(M.nRows,double(t.getTag('RowsPerStrip')));
            unitW=M.nCols;
        end
        unitMB=unitH*unitW*bytesPerPixel/(1024^2);
        fprintf('布局：%s；单存储块约%.1f MB（%d × %d）\n', ...
            choose(tiled,'Tile','Strip'),unitMB,unitH,unitW);

        if unitMB>MAX_DECODE_MB
            if ~tiled && is_uncompressed(t)
                fprintf('大条带未压缩：改为逐行直接读取，避免一次解码%.1f MB。\n',unitMB);
                close(t);
                read_uncompressed_rows(f,M,bits,RAW_ROWS);
                t=[];
            else
                close(t);
                t=[];
                newFile=retile_with_gdal(f,outDir,provNames{p});
                if isempty(newFile)
                    error(['文件 %s 的最小解码块约%.1f MB，且没有检测到可用的gdal_translate。\n' ...
                           '请先用ArcGIS Pro的Copy Raster或GDAL把此TIFF转换成TILED=YES、' ...
                           'BLOCKXSIZE=256、BLOCKYSIZE=256的瓦片TIFF；保留源文件及TFW不变。\n' ...
                           '然后把转好的TIFF放回原位置，删除旧checkpoint，重新运行。'], ...
                           f,unitMB);
                end
                t=Tiff(newFile,'r');
                assert(t.isTiled(),'GDAL重分块后未生成瓦片TIFF: %s',newFile);
                scan_tiled(t,M);
                close(t); t=[];
            end
        elseif tiled
            scan_tiled(t,M);
            close(t); t=[];
        else
            nStrips=t.numberOfStrips();
            rowsPerStrip=double(t.getTag('RowsPerStrip'));
            for s=1:nStrips
                r0=(s-1)*rowsPerStrip+1;
                B=t.readEncodedStrip(s);
                assert(ndims(B)==2,'多波段/异常Strip: %s',f);
                consume_unit(B,r0,1);
                clear B;
                if mod(s,500)==0
                    fprintf('  Strip: %d / %d\n',s,nStrips);
                end
            end
            close(t); t=[];
        end
    catch ME
        if ~isempty(t), try, close(t); catch, end, end
        fprintf(2,'\n处理省份 %s 失败。已完成省份的检查点仍然有效。\n',provNames{p});
        rethrow(ME);
    end

    done(p)=true;
    % Save after EACH province: allows safe restart after memory / I/O failure.
    tempCheckpoint=[checkpointPath '.tmp.mat'];
    save(tempCheckpoint,'countMap','sumMap','nationalCounts','provinceCounts', ...
        'done','fileList','provNames','fileBytes','fileDatenum','MAP_COLS','MAP_ROWS','-v7.3');
    [ok,msg]=movefile(tempCheckpoint,checkpointPath,'f');
    assert(ok,'无法保存检查点：%s',msg);
    fprintf('  成功：有效PV像元 %.0f；检查点已保存。\n',sum(provinceCounts(p,:)));
end

%% ---------- Exact statistics ----------
CumulativeDetectionYears=(1:8)';
PixelCount=nationalCounts;
PercentOfDetectedPixels=100*nationalCounts/max(1,sum(nationalCounts));
Nat=table(CumulativeDetectionYears,PixelCount,PercentOfDetectedPixels);
writetable(Nat,fullfile(outDir,'National_CumulativeYears_ExactPixelCounts.csv'));
Prov=table(provNames,'VariableNames',{'Province'});
for k=1:8
    Prov.(sprintf('Detected_%d_Years',k))=provinceCounts(:,k);
end
Prov.TotalDetectedPixels=sum(provinceCounts,2);
writetable(Prov,fullfile(outDir,'Province_CumulativeYears_ExactPixelCounts.csv'));

%% ---------- Overview raster & 600 DPI figure ----------
meanMap=zeros(MAP_ROWS,MAP_COLS,'single');
occupied=(countMap>0);
meanMap(occupied)=single(sumMap(occupied)./countMap(occupied));
if WRITE_OVERVIEW_TIF
    try
        R=georefcells([latMin latMax],[lonMin lonMax], ...
            [MAP_ROWS MAP_COLS],'RowsStartFrom','north','ColumnsStartFrom','west');
        geotiffwrite(fullfile(outDir,'National_CumulativeYears_OverviewMean.tif'), ...
            meanMap,R,'CoordRefSysCode',4326);
    catch ME
        warning('概览GeoTIFF未成功写入，不影响图和CSV: %s',ME.message);
    end
end

fig=figure('Color','w','Position',[100 100 1450 900]);
ax=axes('Parent',fig,'Position',[0.075 0.13 0.79 0.77]);
hImg=imagesc(ax,[lonMin lonMax],[latMin latMax],flipud(meanMap));
set(ax,'YDir','normal','Color',[0.96 0.96 0.96]);
hImg.AlphaData=flipud(double(occupied));
axis(ax,'equal'); axis(ax,'tight'); box(ax,'on');
set(ax,'FontName','Times New Roman','FontSize',12,'LineWidth',1.1,'Layer','top');
colormap(ax,parula(256)); caxis(ax,[1 8]);
cb=colorbar(ax); cb.Ticks=1:8;
cb.Label.String='Mean cumulative detection years';
cb.FontName='Times New Roman'; cb.FontSize=12;
xlabel(ax,'Longitude (°E)','FontWeight','bold');
ylabel(ax,'Latitude (°N)','FontWeight','bold');
title(ax,'PV cumulative detection years across China (2017-2024)', ...
    'FontName','Times New Roman','FontSize',16,'FontWeight','bold');
if ~isempty(provinceShp) && exist(provinceShp,'file')==2
    hold(ax,'on');
    try
        S=shaperead(provinceShp,'UseGeoCoords',true);
        for k=1:numel(S)
            plot(ax,S(k).Lon,S(k).Lat,'Color',[0.4 0.4 0.4],'LineWidth',0.4);
        end
    catch ME
        warning('省界叠加跳过：%s',ME.message);
    end
end
annotation(fig,'textbox',[0.06 0.015 0.90 0.045], ...
    'String',['Overview cells show mean detection years among mapped PV pixels; ' ...
    'counts use all original pixels. Not verified operating lifetime.'], ...
    'EdgeColor','none','FontSize',10,'FontName','Times New Roman');
set(fig,'PaperUnits','centimeters','PaperPosition',[0 0 30 19], ...
    'PaperSize',[30 19]);
print(fig,fullfile(outDir,'National_PV_CumulativeDetectionYears_Heatmap_600DPI.png'), ...
    '-dpng','-r600');

fprintf('\n全部34省完成！热力图、统计CSV和概览GeoTIFF已输出到：\n%s\n',outDir);
fprintf('注意：概览GeoTIFF并非全国10m原分辨率拼接。\n');

%% ---------- Nested low-memory aggregators ----------
    function scan_tiled(tt,MM)
        th=double(tt.getTag('TileLength'));
        tw=double(tt.getTag('TileWidth'));
        nR=ceil(MM.nRows/th); nC=ceil(MM.nCols/tw);
        for ti=1:nR
            r0=(ti-1)*th+1;
            for tj=1:nC
                c0=(tj-1)*tw+1;
                tileNo=tt.computeTile([r0 c0]);
                B=tt.readEncodedTile(tileNo);
                assert(ndims(B)==2,'TIFF瓦片不是单波段。');
                B=B(1:min(size(B,1),MM.nRows-r0+1), ...
                    1:min(size(B,2),MM.nCols-c0+1));
                consume_unit(B,r0,c0);
                clear B;
            end
            if mod(ti,100)==0
                fprintf('  Tile rows: %d / %d\n',ti,nR);
            end
        end
    end

    function read_uncompressed_rows(src,MM,bitDepth,nr)
        % For UNCOMPRESSED strips only; read original storage bytes without
        % ever decoding full strip. Handles 8-bit and 16-bit unsigned samples.
        assert(any(bitDepth==[8 16]), ...
            '直接读取只支持8/16bit无压缩TIFF；请用GDAL转换为分块TIFF。');
        tr=Tiff(src,'r');
        stripOffsets=double(tr.getTag('StripOffsets'));
        rps=double(tr.getTag('RowsPerStrip'));
        close(tr);
        fd=fopen(src,'r');
        assert(fd>=0,'无法打开TIFF字节流: %s',src);
        marker=fread(fd,2,'*uint8'); fclose(fd);
        if isequal(marker(:)',[73 73]), machine='ieee-le';
        elseif isequal(marker(:)',[77 77]), machine='ieee-be';
        else, error('未知TIFF字节序'); end
        fd=fopen(src,'r',machine);
        assert(fd>=0,'无法按字节序打开TIFF: %s',src);
        if bitDepth==8, cls='uint8'; else, cls='uint16'; end
        rowBytes=MM.nCols*bitDepth/8;
        try
            for s=1:numel(stripOffsets)
                rs=(s-1)*rps+1;
                re=min(s*rps,MM.nRows);
                for rr=rs:nr:re
                    rend=min(rr+nr-1,re);
                    offset=stripOffsets(s)+(rr-rs)*rowBytes;
                    status=fseek(fd,offset,'bof');
                    assert(status==0,'跳转到Strip字节偏移失败');
                    B=fread(fd,[MM.nCols,rend-rr+1],['*' cls])';
                    assert(numel(B)==(rend-rr+1)*MM.nCols,'读取条带字节数不足');
                    consume_unit(B,rr,1);
                    clear B;
                end
            end
        catch ME
            fclose(fd);
            rethrow(ME);
        end
        fclose(fd);
    end

    function consume_unit(B,r0,c0)
        % Split even large TIFF units into small analysis blocks.
        h=size(B,1); w=size(B,2);
        for ra=1:BLOCK:h
            rb=min(ra+BLOCK-1,h);
            for ca=1:BLOCK:w
                cb=min(ca+BLOCK-1,w);
                X=B(ra:rb,ca:cb);
                good=isfinite(double(X)) & X>=1 & X<=8 & ...
                    (double(X)==floor(double(X)));
                if ~any(good(:)), continue; end
                [ir,ic]=find(good);
                val=double(X(good));
                ct=accumarray(val(:),1,[8 1]);
                provinceCounts(p,:)=provinceCounts(p,:)+ct';
                nationalCounts=nationalCounts+ct;
                row0=r0+ra-1; col0=c0+ca-1;
                lo=meta(p).x0+(double(col0)+double(ic)-2)*meta(p).dx;
                la=meta(p).y0+(double(row0)+double(ir)-2)*meta(p).dy;
                jj=floor((lo-lonMin)/dlon)+1;
                ii=floor((latMax-la)/dlat)+1;
                keep=ii>=1 & ii<=MAP_ROWS & jj>=1 & jj<=MAP_COLS;
                if ~any(keep), continue; end
                ixCell=sub2ind([MAP_ROWS MAP_COLS],ii(keep),jj(keep));
                vv=val(keep);
                [uni,~,g]=unique(ixCell);
                nHere=accumarray(g,1);
                sHere=accumarray(g,vv);
                countMap(uni)=countMap(uni)+nHere;
                sumMap(uni)=sumMap(uni)+sHere;
            end
        end
    end
end

%% ---------- Local helper functions ----------
function tf=is_uncompressed(t)
    comp=t.getTag('Compression');
    tf=(double(comp)==1); % TIFF Compression=1 (NONE)
end

function v=choose(flag,a,b)
    if flag, v=a; else, v=b; end
end

function out=retile_with_gdal(src,outDir,prov)
    out='';
    cacheDir=fullfile(outDir,'_tiled_cache');
    if ~exist(cacheDir,'dir'), mkdir(cacheDir); end
    candidate=fullfile(cacheDir,[prov '_TILED_256.tif']);
    if exist(candidate,'file')==2
        out=candidate;
        fprintf('使用此前转换的瓦片缓存：%s\n',out);
        return;
    end
    if ispc
        [status,info]=system('where gdal_translate');
    else
        [status,info]=system('command -v gdal_translate');
    end
    if status~=0, return; end
    lines=regexp(strtrim(info),'\r?\n','split');
    exe=strtrim(lines{1});
    if isempty(exe), return; end
    fprintf('使用GDAL自动将超大条带转换为256×256瓦片（仅一次）...\n');
    cmd=sprintf('"%s" -of GTiff -co TILED=YES -co BLOCKXSIZE=256 -co BLOCKYSIZE=256 -co COMPRESS=LZW -co BIGTIFF=IF_SAFER "%s" "%s"', ...
        exe,src,candidate);
    [status,outMsg]=system(cmd);
    if status~=0
        warning('GDAL重新分块失败：%s',outMsg);
        if exist(candidate,'file')==2, delete(candidate); end
        return;
    end
    out=candidate;
end

function M=geo_meta_only(f)
    inf=imfinfo(f); H=double(inf(1).Height); W=double(inf(1).Width);
    [fd,stem,~]=fileparts(f);
    tfw=fullfile(fd,[stem '.tfw']);
    if exist(tfw,'file')==2
        fp=fopen(tfw,'r'); assert(fp>=0,'无法打开TFW: %s',tfw);
        a=fscanf(fp,'%f'); fclose(fp);
        assert(numel(a)>=6,'TFW数据不完整: %s',tfw);
        dx=a(1); dy=a(4); x0=a(5); y0=a(6);
        assert(abs(a(2))<1e-10 && abs(a(3))<1e-10,'不支持旋转TFW: %s',tfw);
    else
        % Metadata only; does not read raster pixel values.
        info=geotiffinfo(f); R=info.SpatialRef;
        if isprop(R,'LongitudeLimits')
            dx=R.CellExtentInLongitude;
            dy=-R.CellExtentInLatitude;
            x0=R.LongitudeLimits(1)+dx/2;
            y0=R.LatitudeLimits(2)+dy/2;
        else
            dx=R.CellExtentInWorldX;
            dy=-R.CellExtentInWorldY;
            x0=R.XWorldLimits(1)+dx/2;
            y0=R.YWorldLimits(2)+dy/2;
        end
    end
    assert(dx>0 && dy<0,'要求北向上、无旋转栅格: %s',f);
    M=struct('nRows',H,'nCols',W,'dx',dx,'dy',dy,'x0',x0,'y0',y0, ...
        'xmin',x0-dx/2,'xmax',x0+(W-0.5)*dx, ...
        'ymin',y0+(H-0.5)*dy,'ymax',y0-dy/2);
end
