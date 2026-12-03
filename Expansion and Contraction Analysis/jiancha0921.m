% =========================================================================
% 西藏2017—2023光伏空间清洗：备份后覆盖同名原文件
% MATLAB R2020a及以上，需要Image Processing Toolbox
%
% 2024年完全不处理。
%
% 流程：
% 自适应开闭 -> 51×51密度 ->
% 膨胀r=3 -> 全图连通域>=200像元 -> 与密度掩膜相交恢复
%
% 特点：
% 1. 只读取严格命名的XZ_年份_final.tif
% 2. 不读取XZ_2021_fina.tif等其他文件
% 3. 分块计算，自动Padding
% 4. 合并跨块连通域
% 5. 先备份、临时输出、检查成功后覆盖
% 6. 成功年份记录标记，避免重复清洗
%
% 输入及覆盖位置：
% F:\minexperiment\output\最终面积剔除结果0925\XZ_final_area
%
% 备份、日志、中间文件：
% 上述目录\XZ_cleanup_backup_v1
%
% 注意：
% 不做跨年对齐，不强制面积逐年增长。
% 旧的省级Excel及状态图不会自动更新，需随后重新统计。
% =========================================================================
clear; clc; close all;

%% 1. 路径及参数
inputDir = ...
    'F:\minexperiment\output\最终面积剔除结果0925\XZ_final_area';

backupRoot = fullfile(inputDir,'XZ_cleanup_backup_v1');

years = 2017:2023;

tileSize = 2048;

openBase = 8;
closeBase = 3;
annualStep = 2;

densityWindow = 51;
densityThreshold = 0.005;

dilateRadius = 3;
minDilatedArea = 200;
connectivity = 8;

pvValue = 1;
backgroundValue = 0;

% 只有确认255为无效编码时使用。
% 输入没有255时不影响。
nodataValues = 255;
outputNoData = uint8(255);

% 清洗成功后删除大型磁盘中间文件。
keepWorkFiles = false;

if ~exist(inputDir,'dir')
    error('输入目录不存在：%s',inputDir);
end

if ~exist(backupRoot,'dir')
    mkdir(backupRoot);
end

if ~isempty(intersect([pvValue backgroundValue],nodataValues))
    error('NoData不能与光伏或背景编码重叠。');
end

if exist('imopen','file')~=2 || exist('bwconncomp','file')~=2
    error('需要Image Processing Toolbox。');
end

% 固定处理版本标识，用于避免参数不同却误用旧成功记录。
versionID = sprintf( ...
    'XZ_open%d_close%d_step%d_density%d_%.6f_dilate%d_min%d_conn%d', ...
    openBase,closeBase,annualStep,densityWindow,...
    densityThreshold,dilateRadius,minDilatedArea,connectivity);

for year=years
    file=fullfile(inputDir,sprintf('XZ_%d_final.tif',year));
    if ~exist(file,'file')
        error('缺少输入：%s',file);
    end
end

fprintf('仅清洗2017—2023；2024保持原样。\n');
fprintf('覆盖位置：%s\n',inputDir);
fprintf('备份位置：%s\n',backupRoot);

%% 2. 逐年清洗
for year=years

    fprintf('\n====================================================\n');
    fprintf('处理年份：%d\n',year);

    source=fullfile(inputDir,sprintf('XZ_%d_final.tif',year));
    yearBackup=fullfile(backupRoot,sprintf('%d',year));

    if ~exist(yearBackup,'dir')
        mkdir(yearBackup);
    end

    doneFile=fullfile(yearBackup,'SUCCESS.mat');
    pendingFile=fullfile(yearBackup,'PENDING.mat');
    backupSource=fullfile(yearBackup,sprintf('XZ_%d_final.tif',year));
    backupReady=fullfile(yearBackup,'BACKUP_READY.mat');
    workFile=fullfile(yearBackup,'working.mat');

    if exist(doneFile,'file')
        s=load(doneFile,'versionID');

        if ~strcmp(s.versionID,versionID)
            error(['%d已有其他参数的成功记录。不能直接对已清洗结果' ...
                '再次处理；应先从备份恢复。'],year);
        end

        fprintf('%d已成功清洗，跳过，避免二次处理。\n',year);
        continue;
    end

    if exist(pendingFile,'file')
        error(['%d上次在替换阶段中断。原始备份位于：\n%s\n' ...
            '请先检查或恢复该年份，不能直接重复覆盖。'], ...
            year,yearBackup);
    end

    %% 2.1 首次处理时备份原TIF及相关辅助文件
    if ~exist(backupReady,'file')
        logText('正在备份原始TIF及辅助文件');

        [srcFolder,srcName,srcExt]=fileparts(source);
        related=dir(fullfile(srcFolder,[srcName,'.*']));

        for k=1:numel(related)
            if ~related(k).isdir
                from=fullfile(srcFolder,related(k).name);
                to=fullfile(yearBackup,related(k).name);

                [ok,msg]=copyfile(from,to);
                if ~ok
                    error('备份失败：%s',msg);
                end
            end
        end

        if ~exist(backupSource,'file')
            error('原始TIF备份未生成。');
        end

        sourceInfo=dir(source);
        backupInfo=dir(backupSource);

        if sourceInfo.bytes~=backupInfo.bytes
            error('原始TIF与备份大小不一致。');
        end

        save(backupReady,'source','versionID');
    end

    % 始终从首次备份计算，避免失败重试产生累计过滤。
    processInput=backupSource;

    info=imfinfo(processInput);
    if numel(info)~=1
        error('输入不是单幅分类TIF：%s',processInput);
    end

    H=info(1).Height;
    W=info(1).Width;

    % 获取可以复制的原始GeoTIFF标签。
    geoTags=readGeoTags(processInput);

    % 没有内部定位时，至少要求输入存在外部世界文件。
    if isempty(geoTags) && ~hasWorldFile(processInput)
        error(['输入没有可识别的GeoTIFF标签或世界文件。' ...
            '停止处理，避免输出无法定位。']);
    end

    rOpen=openBase+(2024-year)*annualStep;
    rClose=closeBase+(2024-year)*annualStep;

    halo=2*rOpen+2*rClose+floor(densityWindow/2)+2;

    fprintf('尺寸：%d×%d\n',H,W);
    fprintf('开半径=%d；闭半径=%d；Padding=%d\n',...
        rOpen,rClose,halo);

    seOpen=strel('disk',rOpen,0);
    seClose=strel('disk',rClose,0);
    seDilate=strel('disk',dilateRadius,0);

    if exist(workFile,'file')
        delete(workFile);
    end

    diskData=matfile(workFile,'Writable',true);
    diskData.D(H,W)=uint8(0);
    diskData.V(H,W)=uint8(0);
    diskData.L(H,W)=uint32(0);

    nOriginal=0;
    nMorph=0;
    nDensity=0;

    nTiles=ceil(H/tileSize)*ceil(W/tileSize);
    blockNumber=0;

    %% 2.2 时间自适应形态学及局部密度
    for r0=1:tileSize:H
        r1=min(H,r0+tileSize-1);

        for c0=1:tileSize:W
            c1=min(W,c0+tileSize-1);

            er0=max(1,r0-halo);
            er1=min(H,r1+halo);
            ec0=max(1,c0-halo);
            ec1=min(W,c1+halo);

            raw=imread(processInput,'PixelRegion',...
                {[er0 er1],[ec0 ec1]});

            if ndims(raw)>2
                error('输入必须为单波段分类TIF。');
            end

            x=double(raw);
            valid=isfinite(x) & ~ismember(x,nodataValues);
            unknown=valid & x~=pvValue & x~=backgroundValue;

            if any(unknown(:))
                error('发现未定义类别：%s。请先确认编码。',...
                    mat2str(unique(x(unknown))'));
            end

            candidate=valid & x==pvValue;

            opened=imopen(candidate,seOpen);
            morphed=imclose(opened,seClose) & valid;

            rho=imboxfilt(single(morphed),densityWindow,...
                'Padding',0);

            dense=morphed & rho>=densityThreshold & valid;

            rr=(r0:r1)-er0+1;
            cc=(c0:c1)-ec0+1;

            originalCore=candidate(rr,cc);
            morphCore=morphed(rr,cc);
            denseCore=dense(rr,cc);
            validCore=valid(rr,cc);

            nOriginal=nOriginal+nnz(originalCore);
            nMorph=nMorph+nnz(morphCore);
            nDensity=nDensity+nnz(denseCore);

            diskData.D(r0:r1,c0:c1)=uint8(denseCore);
            diskData.V(r0:r1,c0:c1)=uint8(validCore);

            blockNumber=blockNumber+1;
            fprintf('  开闭+密度：%d/%d块\n',blockNumber,nTiles);
        end
    end

    %% 2.3 膨胀及局部标签
    componentCounts=zeros(0,1);
    labelOffset=0;
    blockNumber=0;

    for r0=1:tileSize:H
        r1=min(H,r0+tileSize-1);

        for c0=1:tileSize:W
            c1=min(W,c0+tileSize-1);

            er0=max(1,r0-dilateRadius);
            er1=min(H,r1+dilateRadius);
            ec0=max(1,c0-dilateRadius);
            ec1=min(W,c1+dilateRadius);

            block=logical(diskData.D(er0:er1,ec0:ec1));
            dilated=imdilate(block,seDilate);

            rr=(r0:r1)-er0+1;
            cc=(c0:c1)-ec0+1;

            core=dilated(rr,cc);
            core=core & logical(diskData.V(r0:r1,c0:c1));

            CC=bwconncomp(core,connectivity);
            localLabels=zeros(size(core),'uint32');
            n=CC.NumObjects;

            if labelOffset+n>double(intmax('uint32'))
                error('连通域标签超过uint32范围。');
            end

            counts=zeros(n,1);

            for j=1:n
                localLabels(CC.PixelIdxList{j})=uint32(labelOffset+j);
                counts(j)=numel(CC.PixelIdxList{j});
            end

            diskData.L(r0:r1,c0:c1)=localLabels;
            componentCounts=[componentCounts;counts]; %#ok<AGROW>
            labelOffset=labelOffset+n;

            blockNumber=blockNumber+1;
            fprintf('  膨胀+标签：%d/%d块\n',blockNumber,nTiles);
        end
    end

    %% 2.4 跨块合并连通域
    nLabels=labelOffset;
    parent=uint32((1:nLabels)');
    ranks=zeros(nLabels,1,'uint8');

    logText('合并跨块连通域');

    for rb=tileSize:tileSize:H-1
        upper=diskData.L(rb,1:W);
        lower=diskData.L(rb+1,1:W);

        [parent,ranks]=joinPairs(upper,lower,parent,ranks);

        if connectivity==8 && W>1
            [parent,ranks]=joinPairs(...
                upper(1:end-1),lower(2:end),parent,ranks);
            [parent,ranks]=joinPairs(...
                upper(2:end),lower(1:end-1),parent,ranks);
        end
    end

    for cb=tileSize:tileSize:W-1
        left=diskData.L(1:H,cb);
        right=diskData.L(1:H,cb+1);

        [parent,ranks]=joinPairs(left,right,parent,ranks);

        if connectivity==8 && H>1
            [parent,ranks]=joinPairs(...
                left(1:end-1),right(2:end),parent,ranks);
            [parent,ranks]=joinPairs(...
                left(2:end),right(1:end-1),parent,ranks);
        end
    end

    roots=zeros(nLabels,1,'uint32');

    for j=1:nLabels
        root=uint32(j);
        while parent(double(root))~=root
            root=parent(double(root));
        end
        roots(j)=root;
    end

    if nLabels>0
        totalCounts=accumarray(double(roots),componentCounts,...
            [nLabels 1],@sum,0);
        keepLabel=totalCounts(double(roots))>=minDilatedArea;
    else
        keepLabel=false(0,1);
    end

    %% 2.5 临时输出最终TIF
    % 临时文件位于原目录，最后替换同名原文件。
    tempFile=fullfile(inputDir,...
        sprintf('XZ_%d_cleanup_TEMP.tif',year));

    if exist(tempFile,'file')
        delete(tempFile);
    end

    stripRows=min(256,H);
    writer=openOutputTiff(tempFile,H,W,stripRows,geoTags);

    nFinal=0;
    nAdded=0;
    nRemoved=0;

    try
        for r0=1:stripRows:H
            r1=min(H,r0+stripRows-1);

            dense=logical(diskData.D(r0:r1,1:W));
            valid=logical(diskData.V(r0:r1,1:W));
            labels=diskData.L(r0:r1,1:W);

            keep=false(size(labels));
            positive=labels>0;

            if any(positive(:))
                keep(positive)=keepLabel(double(labels(positive)));
            end

            % 恢复密度掩膜形状：不保留膨胀增加的边缘。
            final=dense & keep & valid;

            raw=imread(processInput,'PixelRegion',...
                {[r0 r1],[1 W]});

            original=double(raw)==pvValue & valid;

            nFinal=nFinal+nnz(final);
            nAdded=nAdded+nnz(final & ~original);
            nRemoved=nRemoved+nnz(original & ~final);

            out=uint8(final);
            out(~valid)=outputNoData;

            stripIndex=floor((r0-1)/stripRows)+1;
            writer.writeEncodedStrip(stripIndex,out);
        end

        writer.close();

    catch ME
        try
            writer.close();
        catch
        end
        rethrow(ME);
    end

    if nFinal-nOriginal~=nAdded-nRemoved
        error('输出像元数量关系检查失败，未覆盖原文件。');
    end

    %% 2.6 验证临时输出
    logText('验证临时输出');

    checkInfo=imfinfo(tempFile);
    if checkInfo(1).Height~=H || checkInfo(1).Width~=W
        error('输出尺寸错误，未覆盖原文件。');
    end

    outputGeoTags=readGeoTags(tempFile);
    if ~isequaln(geoTags,outputGeoTags)
        error('输出地理标签与输入不一致，未覆盖原文件。');
    end

    verifyPV=0;

    for r0=1:stripRows:H
        r1=min(H,r0+stripRows-1);

        out=imread(tempFile,'PixelRegion',{[r0 r1],[1 W]});

        bad=out~=0 & out~=1 & out~=outputNoData;
        if any(bad(:))
            error('输出存在异常类别，未覆盖原文件。');
        end

        verifyPV=verifyPV+nnz(out==1);
    end

    if verifyPV~=nFinal
        error('输出读回像元数不一致，未覆盖原文件。');
    end

    %% 2.7 记录替换状态，再覆盖原结果
    rec=struct(...
        'Year',year,...
        'OpenRadius',rOpen,...
        'CloseRadius',rClose,...
        'Padding',halo,...
        'OriginalPV_pixels',nOriginal,...
        'AfterMorphology_pixels',nMorph,...
        'AfterDensity_pixels',nDensity,...
        'FinalPV_pixels',nFinal,...
        'AddedVsInput_pixels',nAdded,...
        'RemovedVsInput_pixels',nRemoved,...
        'NetReduction_pct',...
            100*(nOriginal-nFinal)/max(nOriginal,1));

    save(pendingFile,'rec','versionID','tempFile','source');

    % 世界文件和PRJ保留原位置原内容；
    % aux.xml保留空间信息，但清除旧统计、直方图并更新NoData。
    updateAuxXml(source,yearBackup);

    % 清理已备份的旧金字塔和类别属性表，避免显示旧结果。
    staleFiles={...
        [source,'.ovr'],...
        [source,'.rrd'],...
        [source,'.vat.dbf'],...
        [source,'.vat.cpg']};

    for k=1:numel(staleFiles)
        if exist(staleFiles{k},'file')
            delete(staleFiles{k});
        end
    end

    [ok,msg]=movefile(tempFile,source,'f');
    if ~ok
        error('替换失败：%s。原始备份位于%s',msg,yearBackup);
    end

    save(doneFile,'rec','versionID');
    delete(pendingFile);

    writetable(struct2table(rec),...
        fullfile(yearBackup,'cleaning_summary.csv'));

    clear diskData;
    if ~keepWorkFiles && exist(workFile,'file')
        delete(workFile);
    end

    fprintf('%d覆盖完成：%.0f -> %.0f像元\n',...
        year,nOriginal,nFinal);
    fprintf('删除%.0f；新增%.0f；净减少%.2f%%\n',...
        nRemoved,nAdded,rec.NetReduction_pct);
end

%% 3. 合并本版本成功记录
allRecords={};

for year=years
    doneFile=fullfile(backupRoot,sprintf('%d',year),'SUCCESS.mat');

    if exist(doneFile,'file')
        s=load(doneFile,'rec','versionID');

        if strcmp(s.versionID,versionID)
            allRecords{end+1,1}=s.rec; %#ok<SAGROW>
        end
    end
end

if ~isempty(allRecords)
    summary=struct2table(vertcat(allRecords{:}));
    writetable(summary,fullfile(backupRoot,'XZ_cleaning_summary.csv'));
    disp(summary);
end

fprintf('\n2017—2023清洗结束；2024未处理。\n');
fprintf('原结果已按年份备份至：\n%s\n',backupRoot);
fprintf('下一步需重新生成西藏省级统计及全国汇总。\n');

%% ======================== 局部函数 ========================

function logText(s)
    fprintf('[%s] %s\n',datestr(now,'HH:MM:SS'),s);
end

function tf=hasWorldFile(file)
    [folder,name,~]=fileparts(file);
    candidates={...
        fullfile(folder,[name,'.tfw']),...
        fullfile(folder,[name,'.TFW']),...
        fullfile(folder,[name,'.tifw'])};

    tf=false;
    for k=1:numel(candidates)
        if exist(candidates{k},'file')
            tf=true;
            return;
        end
    end
end

function tags=readGeoTags(file)
% 原样提取GeoTIFF定位、坐标系和像元解释标签。
    ids=[33550 33922 34264 34735 34736 34737];
    tags={};

    reader=Tiff(file,'r');
    cleanup=onCleanup(@()reader.close());

    for k=1:numel(ids)
        try
            value=reader.getTag(ids(k));
            tags(end+1,:)={ids(k),value}; %#ok<AGROW>
        catch
            % 输入不存在此标签。
        end
    end

    clear cleanup;
end

function writer=openOutputTiff(file,H,W,stripRows,geoTags)
    writer=Tiff(file,'w8');

    try
        tags=struct();
        tags.ImageLength=H;
        tags.ImageWidth=W;
        tags.Photometric=Tiff.Photometric.MinIsBlack;
        tags.BitsPerSample=8;
        tags.SamplesPerPixel=1;
        tags.SampleFormat=Tiff.SampleFormat.UInt;
        tags.PlanarConfiguration=Tiff.PlanarConfiguration.Chunky;
        tags.Compression=Tiff.Compression.LZW;
        tags.RowsPerStrip=stripRows;
        tags.Software='MATLAB XZ cleanup';

        writer.setTag(tags);

        for k=1:size(geoTags,1)
            writer.setTag(geoTags{k,1},geoTags{k,2});
        end

    catch ME
        writer.close();
        error('临时TIF标签写入失败，原文件未覆盖：%s',ME.message);
    end
end

function [parent,ranks]=joinPairs(a,b,parent,ranks)
    a=a(:);
    b=b(:);

    ok=a>0 & b>0 & a~=b;
    if ~any(ok)
        return;
    end

    pairs=unique([a(ok),b(ok)],'rows');

    for k=1:size(pairs,1)
        x=pairs(k,1);
        y=pairs(k,2);

        while parent(double(x))~=x
            x=parent(double(x));
        end

        while parent(double(y))~=y
            y=parent(double(y));
        end

        if x==y
            continue;
        end

        if ranks(double(x))<ranks(double(y))
            parent(double(x))=y;
        elseif ranks(double(x))>ranks(double(y))
            parent(double(y))=x;
        else
            parent(double(y))=x;
            ranks(double(x))=ranks(double(x))+1;
        end
    end
end

function updateAuxXml(source,backupFolder)
% 从备份的辅助文件构造新aux.xml：
% 保留SRS、GeoTransform等空间信息；
% 删除旧统计、直方图、类别属性表，更新NoData=255。
    [~,name,ext]=fileparts(source);
    backupAux=fullfile(backupFolder,[name,ext,'.aux.xml']);
    outputAux=[source,'.aux.xml'];

    if exist(backupAux,'file')
        doc=xmlread(backupAux);
    else
        doc=com.mathworks.xml.XMLUtils.createDocument('PAMDataset');
    end

    % 删除旧统计MDI。
    mdi=doc.getElementsByTagName('MDI');

    for j=mdi.getLength-1:-1:0
        node=mdi.item(j);
        key=char(node.getAttribute('key'));

        if startsWith(upper(key),'STATISTICS_')
            node.getParentNode.removeChild(node);
        end
    end

    % 删除旧直方图和嵌入式类别属性表。
    removeTags={'Histograms','GDALRasterAttributeTable'};

    for k=1:numel(removeTags)
        nodes=doc.getElementsByTagName(removeTags{k});

        for j=nodes.getLength-1:-1:0
            node=nodes.item(j);
            node.getParentNode.removeChild(node);
        end
    end

    bands=doc.getElementsByTagName('PAMRasterBand');
    band=[];

    for j=0:bands.getLength-1
        node=bands.item(j);

        if strcmp(char(node.getAttribute('band')),'1')
            band=node;
            break;
        end
    end

    if isempty(band)
        band=doc.createElement('PAMRasterBand');
        band.setAttribute('band','1');
        doc.getDocumentElement.appendChild(band);
    end

    oldNodes=band.getElementsByTagName('NoDataValue');

    for j=oldNodes.getLength-1:-1:0
        node=oldNodes.item(j);
        node.getParentNode.removeChild(node);
    end

    nd=doc.createElement('NoDataValue');
    nd.appendChild(doc.createTextNode('255'));
    band.appendChild(nd);

    xmlwrite(outputAux,doc);
end