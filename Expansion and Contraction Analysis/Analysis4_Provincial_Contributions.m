%% ========================================================================
%  Analysis 4: Provincial contributions to national PV gain and loss
%
%  MATLAB R2020a
%
%  输入目录结构示例：
%  F:\minexperiment\output\扩张和收缩分析\
%      aomen\     ...某个Excel工作簿.xlsx
%      beijing\   ...某个Excel工作簿.xlsx
%      GD\        ...某个Excel工作簿.xlsx
%      ...
%
%  每省读取名称含"逐年演变趋势"的工作表。
%  Gain、Loss应为非负面积，单位为 km²。
%
%  年份口径：
%      2018 = 2017—2018 年度间隔
%      ...
%      2024 = 2023—2024 年度间隔
%
%  图件：
%      a  累计Gain前10省，突出前5省
%      b  累计Loss前10省，突出前5省
%      c  累计Gain前5省的年度贡献率
%      d  累计Loss前5省的年度贡献率
%% ========================================================================

clear;
clc;
close all;

%% 1. 参数设置

rootDir = 'F:\minexperiment\output\扩张和收缩分析';
outDir  = fullfile(rootDir,'Analysis4_Output');

years = 2018:2024;
expectedProvinces = 34;
topK = 5;
showN = 10;

sheetKeyword = '逐年演变趋势';

% 默认自动识别表头。
% 如程序报告列名不明确，把实际表头填在这里即可。
% 例如：gainHeader = '新增面积(km²)';
yearHeader = '';
gainHeader = '';
lossHeader = '';

% 论文英文图字体
fontName = 'Arial';

% 上排：Gain蓝，Loss朱红，第6—10名灰色
gainColor = [0 114 178]/255;
lossColor = [213 94 0]/255;
grayColor = [190 195 199]/255;

if ~isfolder(rootDir)
    error('输入总目录不存在，请检查 rootDir：\n%s',rootDir);
end

%% 2. 自动读取各省 Excel

folders = dir(rootDir);
folders = folders([folders.isdir]);

provinceFolder = strings(0,1);
sourceFile     = strings(0,1);
sourceSheet    = strings(0,1);
sourceGainCol  = strings(0,1);
sourceLossCol  = strings(0,1);

G = zeros(0,numel(years));
L = zeros(0,numel(years));

fprintf('输入目录：%s\n\n',rootDir);

for k = 1:numel(folders)

    name = folders(k).name;

    if any(strcmpi(name,{'.','..','Analysis4_Output'}))
        continue;
    end

    provinceDir = fullfile(rootDir,name);

    % 递归查找Excel，兼容工作簿放在省目录下一级子目录中。
    files = dir(fullfile(provinceDir,'**','*'));
    files = files(~[files.isdir]);

    matchedFiles  = strings(0,1);
    matchedSheets = strings(0,1);

    for j = 1:numel(files)

        fileName = files(j).name;
        [~,~,ext] = fileparts(fileName);

        if startsWith(fileName,'~$') || ...
                ~any(strcmpi(ext,{'.xlsx','.xls','.xlsm'}))
            continue;
        end

        fullName = fullfile(files(j).folder,fileName);

        try
            sheets = string(sheetnames(fullName));
        catch ME
            error('无法读取工作簿：\n%s\n原因：%s',fullName,ME.message);
        end

        sheetKeys = regexprep(sheets,'\s','');
        ids = find(contains(sheetKeys,sheetKeyword));

        for h = 1:numel(ids)
            matchedFiles(end+1,1)  = string(fullName);
            matchedSheets(end+1,1) = sheets(ids(h));
        end
    end

    if isempty(matchedFiles)
        fprintf('[跳过] %s：没有找到名称含"%s"的工作表。\n', ...
            name,sheetKeyword);
        continue;
    end

    if numel(matchedFiles)>1
        disp(table(matchedFiles,matchedSheets));
        error(['目录 %s 匹配到多个年度表，见上方清单。' ...
               '请将旧版或备份工作簿移出该省目录后重新运行。'],name);
    end

    file = char(matchedFiles(1));
    sheet = char(matchedSheets(1));

    raw = readcell(file,'Sheet',sheet);

    [g,l,gName,lName] = readTrendSheet( ...
        raw,years,yearHeader,gainHeader,lossHeader,file,sheet);

    provinceFolder(end+1,1) = string(name);
    sourceFile(end+1,1)     = string(file);
    sourceSheet(end+1,1)    = string(sheet);
    sourceGainCol(end+1,1)  = gName;
    sourceLossCol(end+1,1)  = lName;

    G(end+1,:) = g;
    L(end+1,:) = l;

    fprintf('[%02d] %-15s  成功读取 %d 期；Gain列：%s；Loss列：%s\n', ...
        numel(provinceFolder),name,numel(years),char(gName),char(lName));
end

nP = numel(provinceFolder);
nY = numel(years);

if nP ~= expectedProvinces
    fprintf('\n实际读到的省级文件夹：\n');
    disp(provinceFolder);
    error(['预期 %d 个省级单元，实际读取 %d 个。' ...
           '请检查跳过记录、文件夹层级和工作表名称。'], ...
           expectedProvinces,nP);
end

provinceName = displayNames(provinceFolder);

if numel(unique(lower(provinceName))) ~= nP
    error('有不同文件夹映射到了相同的省名，请检查 displayNames()。');
end

fprintf('\n读取完成：%d 个省级单元 × %d 个年度间隔 = %d 条记录。\n', ...
    nP,nY,nP*nY);

%% 3. 计算累计贡献率、排名和年度贡献率

nationalG = sum(G,1);              % 1 × 7，各年全国Gain
nationalL = sum(L,1);              % 1 × 7，各年全国Loss

cumG = sum(G,2);                   % 34 × 1，各省累计Gain
cumL = sum(L,2);                   % 34 × 1，各省累计Loss

if sum(cumG)<=0 || sum(cumL)<=0
    error('全期全国Gain或Loss为零，无法计算累计贡献率。');
end

pctG = 100*cumG/sum(cumG);
pctL = 100*cumL/sum(cumL);

% 按累计面积降序排列。面积完全相同时按文件夹名排序。
T = table((1:nP)',provinceFolder,cumG,cumL, ...
    'VariableNames',{'ID','Folder','Gain','Loss'});

TG = sortrows(T,{'Gain','Folder'},{'descend','ascend'});
TL = sortrows(T,{'Loss','Folder'},{'descend','ascend'});

orderG = TG.ID;
orderL = TL.ID;

topG = orderG(1:topK);
topL = orderL(1:topK);

if cumG(topG(end))<=0 || cumL(topL(end))<=0
    error('累计Gain或Loss为正的省份不足五个。');
end

if cumG(orderG(topK))==cumG(orderG(topK+1)) || ...
        cumL(orderL(topK))==cumL(orderL(topK+1))
    warning('第五与第六名存在同面积并列。图中按文件夹名确定展示顺序。');
end

topPctG = sum(pctG(topG));
topPctL = sum(pctL(topL));

shared = topG(ismember(topG,topL));

if isempty(shared)
    sharedText = 'None';
else
    sharedText = strjoin(cellstr(provinceName(shared)),', ');
end

annualPctG = nan(nP,nY);
annualPctL = nan(nP,nY);

okG = nationalG>0;
okL = nationalL>0;

annualPctG(:,okG) = 100*bsxfun(@rdivide,G(:,okG),nationalG(okG));
annualPctL(:,okL) = 100*bsxfun(@rdivide,L(:,okL),nationalL(okL));

% 固定的累计前五省在各年的合计份额。
combinedG = sum(annualPctG(topG,:),1);
combinedL = sum(annualPctL(topL,:),1);

%% 4. 输出统计表

if ~isfolder(outDir)
    mkdir(outDir);
end

sources = table(provinceFolder,provinceName,sourceFile,sourceSheet, ...
    sourceGainCol,sourceLossCol, ...
    'VariableNames',{'ProvinceFolder','ProvinceLabel','Workbook', ...
    'Worksheet','GainColumn','LossColumn'});

writeCsv(sources,fullfile(outDir,'Analysis4_Source_Files.csv'));

rankG = zeros(nP,1);
rankL = zeros(nP,1);
rankG(orderG) = (1:nP)';
rankL(orderL) = (1:nP)';

rankTable = table(provinceFolder,provinceName,cumG,pctG,rankG, ...
    cumL,pctL,rankL,ismember((1:nP)',topG),ismember((1:nP)',topL), ...
    'VariableNames',{'ProvinceFolder','ProvinceLabel', ...
    'CumulativeGain_km2','GainContribution_pct','GainRank', ...
    'CumulativeLoss_km2','LossContribution_pct','LossRank', ...
    'Top5Gain','Top5Loss'});

rankTable = sortrows(rankTable,'GainRank');
writeCsv(rankTable,fullfile(outDir,'Analysis4_Province_Ranking.csv'));

% MATLAB按列展开，此处与G(:)、L(:)顺序一致。
pLong = repmat((1:nP)',nY,1);
yLong = kron(years(:),ones(nP,1));

annualTable = table(provinceFolder(pLong),provinceName(pLong),yLong, ...
    G(:),L(:),annualPctG(:),annualPctL(:), ...
    'VariableNames',{'ProvinceFolder','ProvinceLabel','EndYear', ...
    'Gain_km2','Loss_km2','AnnualGainContribution_pct', ...
    'AnnualLossContribution_pct'});

annualTable = sortrows(annualTable,{'ProvinceFolder','EndYear'});
writeCsv(annualTable,fullfile(outDir,'Analysis4_Annual_Contributions.csv'));

nationalTable = table(years(:),nationalG(:),nationalL(:), ...
    combinedG(:),combinedL(:), ...
    'VariableNames',{'EndYear','NationalGain_km2','NationalLoss_km2', ...
    'FixedGainTop5_AnnualShare_pct','FixedLossTop5_AnnualShare_pct'});

writeCsv(nationalTable,fullfile(outDir,'Analysis4_National_Annual.csv'));

%% 5. 构建四联图

% 下排曲线按"省份"编码。重合省份在两幅图中样式一致。
selected = unique([topG;topL],'stable');

styleID = zeros(nP,1);
styleID(selected) = (1:numel(selected))';

lineColors = [ ...
      0 114 178
    213  94   0
      0 145 110
    170  85 143
    117  88  48
     65 155 195
    105 105 105
    135 105 175
    170 125  15
    130  65  80]/255;

markers = {'o','s','^','d','v','>','<','p','h','x'};

fig = figure('Color','w','Units','centimeters', ...
    'Position',[2 2 18.3 18.5], ...
    'Renderer','painters','InvertHardcopy','off');

set(fig,'DefaultAxesFontName',fontName, ...
    'DefaultTextFontName',fontName, ...
    'DefaultAxesFontSize',8, ...
    'DefaultTextFontSize',8);

% 固定轴位置；上下排图例单独预留区域。
axA = axes('Parent',fig,'Position',[0.152 0.610 0.325 0.295]);
axB = axes('Parent',fig,'Position',[0.646 0.610 0.325 0.295]);
axC = axes('Parent',fig,'Position',[0.105 0.182 0.365 0.200]);
axD = axes('Parent',fig,'Position',[0.600 0.182 0.365 0.200]);

% a/b共用面积尺度，使两幅图的柱长可以直接比较。
commonMax = max([cumG(orderG(1)),cumL(orderL(1))]);

drawRank(axA,orderG,cumG,pctG,provinceName,showN,topK, ...
    gainColor,grayColor,commonMax);
drawRank(axB,orderL,cumL,pctL,provinceName,showN,topK, ...
    lossColor,grayColor,commonMax);

figureText(fig,[0.016 0.948 0.470 0.028], ...
    'a   Cumulative PV gain',9,true);
figureText(fig,[0.510 0.948 0.470 0.028], ...
    'b   Cumulative PV loss',9,true);

figureText(fig,[0.152 0.912 0.340 0.026], ...
    sprintf('Top five: %.1f%% of national gain',topPctG),8,false);
figureText(fig,[0.646 0.912 0.340 0.026], ...
    sprintf('Top five: %.1f%% of national loss',topPctL),8,false);

% c/d共用贡献率尺度。
visibleValues = [annualPctG(topG,:); annualPctL(topL,:)];
visibleValues = visibleValues(isfinite(visibleValues));

yMax = min(100,max(10,5*ceil(1.08*max(visibleValues)/5)));

hC = drawAnnual(axC,years,annualPctG,topG,styleID, ...
    lineColors,markers,yMax);
hD = drawAnnual(axD,years,annualPctL,topL,styleID, ...
    lineColors,markers,yMax);

figureText(fig,[0.016 0.508 0.480 0.032], ...
    'c   Annual shares of gain leaders',9,true);
figureText(fig,[0.510 0.508 0.480 0.032], ...
    'd   Annual shares of loss leaders',9,true);

lgC = legend(axC,hC,cellstr(provinceName(topG)), ...
    'NumColumns',2,'Box','off','Interpreter','none','FontSize',7);
lgD = legend(axD,hD,cellstr(provinceName(topL)), ...
    'NumColumns',2,'Box','off','Interpreter','none','FontSize',7);

set(lgC,'Units','normalized','Position',[0.082 0.392 0.380 0.100]);
set(lgD,'Units','normalized','Position',[0.577 0.392 0.380 0.100]);

% 横坐标与下方注记分开。注记中的7个数字依次对应2018—2024。
figureText(fig,[0.060 0.075 0.440 0.051], ...
    sprintf('Combined share (%%), 2018–2024\n%s', ...
    shareSequence(combinedG)),7,false);

figureText(fig,[0.555 0.075 0.440 0.051], ...
    sprintf('Combined share (%%), 2018–2024\n%s', ...
    shareSequence(combinedL)),7,false);

figureText(fig,[0.045 0.010 0.925 0.050], ...
    sprintf('Shared top-five provinces (%d/5): %s', ...
    numel(shared),sharedText),8,true);

drawnow;

%% 6. 导出 600 DPI PNG、矢量 PDF 和可编辑 FIG

base = fullfile(outDir,'Analysis4_Provincial_Contributions');

set(fig,'PaperUnits','centimeters', ...
    'PaperPositionMode','manual', ...
    'PaperPosition',[0 0 18.3 18.5], ...
    'PaperSize',[18.3 18.5]);

print(fig,[base '_600dpi.png'],'-dpng','-r600');
print(fig,[base '_Vector.pdf'],'-dpdf','-painters');
savefig(fig,[base '.fig']);

%% 7. 在命令窗口直接显示结果

fprintf('\n================ 分析4完成 ================\n');

fprintf('\n累计Gain前五省：\n');
for j = 1:topK
    i = topG(j);
    fprintf('%d. %-16s  %10.2f km²   %6.2f%%\n', ...
        j,char(provinceName(i)),cumG(i),pctG(i));
end
fprintf('前五省合计占全国累计Gain的 %.2f%%。\n',topPctG);

fprintf('\n累计Loss前五省：\n');
for j = 1:topK
    i = topL(j);
    fprintf('%d. %-16s  %10.2f km²   %6.2f%%\n', ...
        j,char(provinceName(i)),cumL(i),pctL(i));
end
fprintf('前五省合计占全国累计Loss的 %.2f%%。\n',topPctL);

fprintf('\n两组前五重合 %d 个：%s\n',numel(shared),sharedText);
fprintf('\n全国年度汇总：\n');
disp(nationalTable);
fprintf('输出目录：%s\n',outDir);
fprintf('600 DPI图片：%s\n',[base '_600dpi.png']);

%% ========================================================================
%  局部函数
%% ========================================================================

function [g,l,gName,lName] = readTrendSheet( ...
    raw,years,yearHeader,gainHeader,lossHeader,file,sheet)

    if isempty(raw)
        error('工作表为空：%s，工作表：%s',file,sheet);
    end

    headerRow = 0;

    % 允许工作表前面有标题行。
    for r = 1:min(40,size(raw,1))
        hdr = strings(1,size(raw,2));
        for j = 1:size(raw,2)
            hdr(j) = cellText(raw{r,j});
        end

        key = lower(regexprep(hdr,'[\s_\-（）()]',''));

        iy = contains(key,'年份') | key=="年度" | key=="时间" | ...
             key=="年" | key=="year" | key=="endyear" | ...
             key=="结束年度" | key=="年度间隔";

        % 排除变化率、数量、累计值，避免误读为面积。
        exclude = contains(key,'率') | contains(key,'占比') | ...
            contains(key,'%') | contains(key,'％') | ...
            contains(key,'rate') | contains(key,'pct') | ...
            contains(key,'percent') | contains(key,'数量') | ...
            contains(key,'像元') | contains(key,'pixel') | ...
            contains(key,'累计') | contains(key,'cumulative');

        ig = (contains(key,'gain') | contains(key,'新增') | ...
              contains(key,'扩张') | contains(key,'增加')) & ~exclude;

        il = (contains(key,'loss') | contains(key,'消失') | ...
              contains(key,'收缩') | contains(key,'减少') | ...
              contains(key,'损失')) & ~exclude;

        if ~isempty(yearHeader), iy = hdr==string(yearHeader); end
        if ~isempty(gainHeader), ig = hdr==string(gainHeader); end
        if ~isempty(lossHeader), il = hdr==string(lossHeader); end

        if any(iy) && any(ig) && any(il)
            if nnz(iy)~=1 || nnz(ig)~=1 || nnz(il)~=1
                disp(hdr);
                error(['表头存在多个候选列，请在第1节指定准确列名。\n' ...
                       '文件：%s\n工作表：%s'],file,sheet);
            end
            headerRow = r;
            yCol = find(iy);
            gCol = find(ig);
            lCol = find(il);
            gName = hdr(gCol);
            lName = hdr(lCol);
            break;
        end
    end

    if headerRow==0
        disp(raw(1:min(8,size(raw,1)),:));
        error(['未识别到年份、Gain面积、Loss面积三列。' ...
               '请按上方实际表头设置第1节的三个 Header 参数。\n' ...
               '文件：%s\n工作表：%s'],file,sheet);
    end

    g = nan(1,numel(years));
    l = nan(1,numel(years));
    seen = false(1,numel(years));

    for r = headerRow+1:size(raw,1)
        token = char(cellText(raw{r,yCol}));

        % 支持 2018、2018年、2017—2018、2017年-2018年。
        parts = regexp(token, ...
            '^(20\d{2})年?(?:\s*[-–—~～至/]\s*(20\d{2})年?)?$', ...
            'tokens','once');

        if isempty(parts), continue; end

        nums = str2double(parts);
        if numel(nums)==2 && nums(2)~=nums(1)+1
            continue;
        end

        yr = nums(end);
        j = find(years==yr,1);
        if isempty(j), continue; end

        if seen(j)
            error('同一年度出现多行：%d。\n文件：%s\n工作表：%s', ...
                yr,file,sheet);
        end

        gv = areaNumber(raw{r,gCol});
        lv = areaNumber(raw{r,lCol});

        if ~isfinite(gv) || ~isfinite(lv) || gv<0 || lv<0
            error(['第%d行（%d年）的Gain或Loss为空、非数字或为负。\n' ...
                   '文件：%s\n工作表：%s'],r,yr,file,sheet);
        end

        g(j) = gv;
        l(j) = lv;
        seen(j) = true;
    end

    if ~all(seen)
        error('缺少年度 %s。\n文件：%s\n工作表：%s', ...
            mat2str(years(~seen)),file,sheet);
    end
end

function s = cellText(v)
    s = "";
    if isempty(v), return; end
    if ischar(v) || (isstring(v) && isscalar(v)) || ...
            (isnumeric(v) && isscalar(v))
        t = strtrim(string(v));
        if ~ismissing(t)
            s = t;
        end
    end
end

function x = areaNumber(v)
    if isnumeric(v) && isscalar(v)
        x = double(v);
    else
        s = erase(cellText(v),',');
        s = erase(s,'，');
        x = str2double(s);
    end
end

function names = displayNames(folders)
    % 完整拼音、中文省名，以及截图中可以识别的文件夹缩写。
    % 无法确认的自定义缩写按原文件夹名显示。
    en = ["Beijing","Tianjin","Hebei","Shanxi","Inner Mongolia", ...
        "Liaoning","Jilin","Heilongjiang","Shanghai","Jiangsu", ...
        "Zhejiang","Anhui","Fujian","Jiangxi","Shandong","Henan", ...
        "Hubei","Hunan","Guangdong","Guangxi","Hainan","Chongqing", ...
        "Sichuan","Guizhou","Yunnan","Tibet","Shaanxi","Gansu", ...
        "Qinghai","Ningxia","Xinjiang","Taiwan","Hong Kong","Macao"];

    cn = ["北京","天津","河北","山西","内蒙古","辽宁","吉林","黑龙江", ...
        "上海","江苏","浙江","安徽","福建","江西","山东","河南", ...
        "湖北","湖南","广东","广西","海南","重庆","四川","贵州", ...
        "云南","西藏","陕西","甘肃","青海","宁夏","新疆","台湾", ...
        "香港","澳门"];

    alias = ["aomen","macau","xianggang","neimenggu","xizang", ...
             "gd","gs","gx","gzh","hain","heb"];
    aliasEN = ["Macao","Macao","Hong Kong","Inner Mongolia","Tibet", ...
               "Guangdong","Gansu","Guangxi","Guizhou","Hainan","Hebei"];

    names = folders;
    englishKeys = lower(erase(en," "));

    for i = 1:numel(folders)
        key = lower(strtrim(folders(i)));
        key = regexprep(key,'_final_area$','');
        key = regexprep(key, ...
            '维吾尔自治区$|壮族自治区$|回族自治区$|特别行政区$|自治区$|省$|市$','');
        key = regexprep(key,'[\s_\-]','');

        j = find(cn==key | englishKeys==key,1);
        if ~isempty(j)
            names(i) = en(j);
            continue;
        end

        j = find(alias==key,1);
        if ~isempty(j)
            names(i) = aliasEN(j);
        end
    end
end

function drawRank(ax,order,total,pct,names,nShow,k,mainColor,grayColor,mx)
    ids = order(1:min(nShow,numel(order)));
    n = numel(ids);

    hold(ax,'on');
    b = barh(ax,1:n,total(ids),0.64, ...
        'FaceColor','flat','EdgeColor','none');

    colors = repmat(grayColor,n,1);
    colors(1:k,:) = repmat(mainColor,k,1);
    b.CData = colors;

    set(ax,'YDir','reverse','YTick',1:n, ...
        'YTickLabel',cellstr(names(ids)), ...
        'TickLabelInterpreter','none','FontSize',7.5);

    ylim(ax,[0.35 n+0.65]);
    xlim(ax,[0 mx*1.85]);

    % 留出右侧空间给"面积 | 贡献率"标签。
    for j = 1:n
        i = ids(j);
        text(ax,total(i)+0.025*mx,j, ...
            sprintf('%.1f | %.1f%%',total(i),pct(i)), ...
            'FontSize',6.8,'VerticalAlignment','middle', ...
            'Interpreter','none');
    end

    ticks = get(ax,'XTick');
    set(ax,'XTick',ticks(ticks<=mx*1.05));

    xlabel(ax,'Cumulative area (km^2)','Interpreter','tex');
    styleAxes(ax);
end

function h = drawAnnual(ax,years,pct,ids,styleID,colors,markers,yMax)
    hold(ax,'on');
    h = gobjects(numel(ids),1);

    for j = 1:numel(ids)
        i = ids(j);
        s = styleID(i);

        if s<=5
            ls = '-';
        else
            ls = '--';
        end

        h(j) = plot(ax,years,pct(i,:), ...
            'Color',colors(s,:),'LineStyle',ls, ...
            'LineWidth',1.15,'Marker',markers{s}, ...
            'MarkerSize',4,'MarkerFaceColor','w', ...
            'MarkerEdgeColor',colors(s,:));
    end

    xlim(ax,[years(1)-0.25 years(end)+0.25]);
    ylim(ax,[0 yMax]);
    xticks(ax,years);
    xticklabels(ax,string(years));
    xtickangle(ax,45);
    ylabel(ax,'National share (%)');
    styleAxes(ax);
end

function styleAxes(ax)
    set(ax,'Box','off','TickDir','out', ...
        'LineWidth',0.7,'TickLength',[0.014 0.014], ...
        'XColor',[0.18 0.18 0.18],'YColor',[0.18 0.18 0.18], ...
        'XGrid','off','YGrid','off','Layer','top');
end

function figureText(fig,pos,str,sz,isBold)
    if isBold
        weight = 'bold';
    else
        weight = 'normal';
    end

    annotation(fig,'textbox',pos,'String',str, ...
        'FontName',get(fig,'DefaultTextFontName'), ...
        'FontSize',sz,'FontWeight',weight,'Interpreter','none', ...
        'EdgeColor','none','Margin',0, ...
        'VerticalAlignment','middle');
end

function s = shareSequence(values)
    parts = cell(1,numel(values));
    for i = 1:numel(values)
        if isfinite(values(i))
            parts{i} = sprintf('%.1f',values(i));
        else
            parts{i} = 'NA';
        end
    end
    s = strjoin(parts,'  /  ');
end

function writeCsv(T,path)
    writetable(T,path,'Encoding','UTF-8');
end