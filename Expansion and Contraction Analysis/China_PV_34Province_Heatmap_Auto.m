function China_PV_Result2_Heatmap_Final()
% 全国34省光伏年度变化热力图
%
% 独立函数文件：不依赖工作区变量或外部自定义函数。
%
% 输入：
%   各省目录中的正式"时空统计面板.xlsx"
%   工作表"逐年演变趋势"
%
% 年度面积：2017—2024
% 年度变化：2018—2024，年份代表变化区间的结束年份。
%
% 图件：
%   上方：(a) Net PV Area Change
%   下方：(b) PV Gain
%         (c) PV Loss
%         (d) Pixel-State Turnover
%
% 输出：
%   PNG/TIFF：600 DPI
%   PDF、FIG、Excel、CSV、MAT
%
% 新疆：
%   优先读取 XJ\XJ_时空统计面板.xlsx
%   不递归读取备份子文件夹，不读取WORKING文件。
%
% 适用于当前截图中的MATLAB R2025b。
% 请保存为 China_PV_Result2_Heatmap_Final.m。

clc;

%% 1. 配置

ROOT_DIR = 'F:\minexperiment\output\扩张和收缩分析';

SHEET_NAME = '逐年演变趋势';

AREA_YEARS = 2017:2024;
CHANGE_YEARS = 2018:2024;

% 输入面积已为平方公里时使用1；
% 输入面积为平方米时使用1e-6。
AREA_TO_KM2 = 1;

% 面积平衡检查容差，单位km^2。
BALANCE_TOL = 0.03;

% 非线性面积着色：
% z = asinh(area / AREA_SCALE_KM2)
% 色标仍显示原始面积，单位km^2。
AREA_SCALE_KM2 = 10;

DPI = 600;
FONT_NAME = 'Times New Roman';

FIG_WIDTH_CM = 24;
FIG_HEIGHT_CM = 20;

% 留空自动识别。
% 若自动识别不唯一，会弹窗选择对应列。
YEAR_HEADER = '';
AREA_HEADER = '';
GAIN_HEADER = '';
LOSS_HEADER = '';

%% 2. 省份目录映射

% 每行：标准代码、英文名称、允许的文件夹名称。
provinceSpec = {
    'AH',     'Anhui',          {'AH','Anhui','安徽','安徽省'}
    'BJ',     'Beijing',        {'BJ','Beijing','北京','北京市'}
    'CQ',     'Chongqing',      {'CQ','Chongqing','重庆','重庆市'}
    'FJ',     'Fujian',         {'FJ','Fujian','福建','福建省'}
    'GD',     'Guangdong',      {'GD','Guangdong','广东','广东省'}
    'GS',     'Gansu',          {'GS','Gansu','甘肃','甘肃省'}
    'GX',     'Guangxi',        {'GX','Guangxi','广西','广西壮族自治区'}
    'GZH',    'Guizhou',        {'GZH','GZ','Guizhou','贵州','贵州省'}
    'HaiN',   'Hainan',         {'HaiN','Hainan','海南','海南省'}
    'HeB',    'Hebei',          {'HeB','Hebei','河北','河北省'}
    'HeN',    'Henan',          {'HeN','Henan','河南','河南省'}
    'HLJ',    'Heilongjiang',   {'HLJ','Heilongjiang','黑龙江','黑龙江省'}
    'HuB',    'Hubei',          {'HuB','Hubei','湖北','湖北省'}
    'HuN',    'Hunan',          {'HuN','Hunan','湖南','湖南省'}
    'JL',     'Jilin',          {'JL','Jilin','吉林','吉林省'}
    'JS',     'Jiangsu',        {'JS','Jiangsu','江苏','江苏省'}
    'JX',     'Jiangxi',        {'JX','Jiangxi','江西','江西省'}
    'LN',     'Liaoning',       {'LN','Liaoning','辽宁','辽宁省'}
    'NMG',    'Inner Mongolia', {'NMG','InnerMongolia','内蒙古','内蒙古自治区'}
    'NX',     'Ningxia',        {'NX','Ningxia','宁夏','宁夏回族自治区'}
    'QH',     'Qinghai',        {'QH','Qinghai','青海','青海省'}
    'SC',     'Sichuan',        {'SC','Sichuan','四川','四川省'}
    'SD',     'Shandong',       {'SD','Shandong','山东','山东省'}
    'SH',     'Shanghai',       {'SH','Shanghai','上海','上海市'}
    'SX',     'Shanxi',         {'SX','Shanxi','山西','山西省'}
    'ShaanX', 'Shaanxi',        {'ShaanX','Shaanxi','陕西','陕西省'}
    'TJ',     'Tianjin',        {'TJ','Tianjin','天津','天津市'}
    'TW',     'Taiwan',         {'TW','Taiwan','台湾','台湾省'}
    'XJ',     'Xinjiang',       {'XJ','Xinjiang','新疆','新疆维吾尔自治区'}
    'XZ',     'Xizang',         {'XZ','Xizang','Tibet','西藏','西藏自治区'}
    'YN',     'Yunnan',         {'YN','Yunnan','云南','云南省'}
    'ZJ',     'Zhejiang',       {'ZJ','Zhejiang','浙江','浙江省'}
    'HK',     'Hong Kong',      {'HK','XG','Xianggang','HongKong','香港','香港特别行政区'}
    'MO',     'Macao',          {'MO','AM','Aomen','Macao','Macau','澳门','澳门特别行政区'}
};

codes = string(provinceSpec(:,1));
provinceNames = string(provinceSpec(:,2));

nProvince = size(provinceSpec,1);
nAreaYear = numel(AREA_YEARS);
nChangeYear = numel(CHANGE_YEARS);

%% 3. 选择输入目录

if ~isfolder(ROOT_DIR)
    selected = uigetdir(pwd,'选择包含各省文件夹的统计结果目录');

    if isequal(selected,0)
        error('未选择输入目录。');
    end

    ROOT_DIR = selected;
end

assert(AREA_TO_KM2 > 0,'AREA_TO_KM2必须大于0。');
assert(AREA_SCALE_KM2 > 0,'AREA_SCALE_KM2必须大于0。');

fprintf('\n输入目录：%s\n\n',ROOT_DIR);

folders = dir(ROOT_DIR);
folders = folders([folders.isdir]);
folders = folders(~ismember({folders.name},{'.','..'}));

folderKeys = strings(numel(folders),1);

for k = 1:numel(folders)
    folderKeys(k) = normalizeName(folders(k).name);
end

%% 4. 读取各省正式统计面板

A = nan(nProvince,nAreaYear);
G = nan(nProvince,nChangeYear);
L = nan(nProvince,nChangeYear);

sourceFiles = strings(nProvince,1);
sourceSheets = strings(nProvince,1);
sourceModified = strings(nProvince,1);
usedHeaders = strings(nProvince,4);

overrides = string({ ...
    YEAR_HEADER,AREA_HEADER,GAIN_HEADER,LOSS_HEADER});

for p = 1:nProvince

    aliases = provinceSpec{p,3};
    aliasKeys = strings(numel(aliases),1);

    for k = 1:numel(aliases)
        aliasKeys(k) = normalizeName(aliases{k});
    end

    hit = find(ismember(folderKeys,aliasKeys));

    if isempty(hit)
        error('未找到省份目录：%s (%s)', ...
            char(provinceNames(p)),char(codes(p)));
    end

    if numel(hit) > 1
        error('省份%s匹配到多个目录：%s', ...
            char(provinceNames(p)), ...
            strjoin({folders(hit).name},', '));
    end

    folderName = folders(hit).name;
    provinceDir = fullfile(ROOT_DIR,folderName);

    workbook = findFormalWorkbook(provinceDir,folderName);
    sheet = findAnnualSheet(workbook,SHEET_NAME);

    [A(p,:),G(p,:),L(p,:),headers] = readAnnualPanel( ...
        workbook,sheet,AREA_YEARS,CHANGE_YEARS, ...
        AREA_TO_KM2,overrides);

    sourceFiles(p) = string(workbook);
    sourceSheets(p) = string(sheet);
    usedHeaders(p,:) = headers;

    fileInfo = dir(workbook);
    sourceModified(p) = string(fileInfo(1).date);

    fprintf('[%02d/%02d] %-15s | %s\n', ...
        p,nProvince,char(provinceNames(p)),workbook);
end

%% 5. 检查年度面积平衡

if any(~isfinite(A(:))) || ...
        any(~isfinite(G(:))) || any(~isfinite(L(:)))
    error('面积、Gain或Loss中存在缺失值，停止输出。');
end

if any(A(:)<0) || any(G(:)<0) || any(L(:)<0)
    error('面积、Gain和Loss必须为非负值。');
end

net = G-L;

previousArea = A(:,1:end-1);
currentArea = A(:,2:end);

balanceResidual = currentArea-previousArea-net;

persistentPrevious = previousArea-L;
persistentCurrent = currentArea-G;

denominator = previousArea+currentArea;

bad = ...
    abs(balanceResidual)>BALANCE_TOL | ...
    persistentPrevious < -BALANCE_TOL | ...
    persistentCurrent < -BALANCE_TOL | ...
    (G+L)>denominator+BALANCE_TOL;

if any(bad(:))

    [pIndex,tIndex] = find(bad);
    idx = sub2ind(size(G),pIndex,tIndex);

    badYears = reshape(CHANGE_YEARS(tIndex),[],1);

    badTable = table( ...
        codes(pIndex),badYears, ...
        previousArea(idx),currentArea(idx), ...
        G(idx),L(idx),balanceResidual(idx), ...
        'VariableNames',{ ...
        'Province','EndYear','PreviousArea_km2', ...
        'CurrentArea_km2','Gain_km2','Loss_km2', ...
        'BalanceResidual_km2'});

    disp(badTable);

    error([ ...
        '部分统计值未通过一致性检查。\n' ...
        '应满足A(t)-A(t-1)=Gain-Loss，且持续面积不能为负。\n' ...
        '请检查是否混用了新疆更新前后的年度面积、Gain和Loss。']);
end

turnover = nan(size(G));
valid = denominator>0;

turnover(valid) = (G(valid)+L(valid))./denominator(valid);

% 原始统计值保留；
% 仅将舍入误差造成的极小超界限制在绘图范围内。
turnoverForPlot = turnover;
valid = isfinite(turnoverForPlot);
turnoverForPlot(valid) = min(1,max(0,turnoverForPlot(valid)));

%% 6. 输出目录

stamp = datestr(now,'yyyymmdd_HHMMSS');

baseOutDir = fullfile(ROOT_DIR, ...
    ['Result2_Heatmap_Final_' stamp]);

OUT_DIR = baseOutDir;
suffix = 1;

while isfolder(OUT_DIR)
    OUT_DIR = sprintf('%s_%02d',baseOutDir,suffix);
    suffix = suffix+1;
end

mkdir(OUT_DIR);

%% 7. 生成统计表，先保存数据

provinceIndex = repelem((1:nProvince)',nAreaYear);
yearColumn = repmat(AREA_YEARS(:),nProvince,1);

gainFull = [nan(nProvince,1),G];
lossFull = [nan(nProvince,1),L];
netFull = [nan(nProvince,1),net];
turnoverFull = [nan(nProvince,1),100*turnover];
persistentFull = [nan(nProvince,1),persistentPrevious];
residualFull = [nan(nProvince,1),balanceResidual];

annualTable = table( ...
    codes(provinceIndex), ...
    provinceNames(provinceIndex), ...
    yearColumn, ...
    reshape(A.',[],1), ...
    reshape(gainFull.',[],1), ...
    reshape(lossFull.',[],1), ...
    reshape(netFull.',[],1), ...
    reshape(persistentFull.',[],1), ...
    reshape(turnoverFull.',[],1), ...
    reshape(residualFull.',[],1), ...
    'VariableNames',{ ...
    'ProvinceCode','Province','Year', ...
    'Area_km2','Gain_km2','Loss_km2','NetChange_km2', ...
    'PersistentArea_km2','Turnover_pct', ...
    'BalanceResidual_km2'});

nationalA = sum(A,1);
nationalG = sum(G,1);
nationalL = sum(L,1);
nationalNet = nationalG-nationalL;

nationalDen = nationalA(1:end-1)+nationalA(2:end);
nationalTurnover = nan(size(nationalG));

valid = nationalDen>0;
nationalTurnover(valid) = ...
    (nationalG(valid)+nationalL(valid))./nationalDen(valid);

nationalTable = table( ...
    AREA_YEARS(:),nationalA(:), ...
    [NaN;nationalG(:)], ...
    [NaN;nationalL(:)], ...
    [NaN;nationalNet(:)], ...
    [NaN;100*nationalTurnover(:)], ...
    'VariableNames',{ ...
    'Year','Area_km2','Gain_km2','Loss_km2', ...
    'NetChange_km2','Turnover_pct'});

cumulativeGain = sum(G,2);
cumulativeLoss = sum(L,2);
cumulativeNet = cumulativeGain-cumulativeLoss;

gainShare = nan(nProvince,1);
lossShare = nan(nProvince,1);

if sum(cumulativeGain)>0
    gainShare = 100*cumulativeGain/sum(cumulativeGain);
end

if sum(cumulativeLoss)>0
    lossShare = 100*cumulativeLoss/sum(cumulativeLoss);
end

[~,gainOrder] = sort(cumulativeGain,'descend');
[~,lossOrder] = sort(cumulativeLoss,'descend');

gainRank = zeros(nProvince,1);
lossRank = zeros(nProvince,1);

gainRank(gainOrder) = (1:nProvince)';
lossRank(lossOrder) = (1:nProvince)';

contributionTable = table( ...
    codes,provinceNames, ...
    cumulativeGain,cumulativeLoss,cumulativeNet, ...
    gainShare,lossShare,gainRank,lossRank, ...
    'VariableNames',{ ...
    'ProvinceCode','Province', ...
    'CumulativeGain_km2','CumulativeLoss_km2', ...
    'CumulativeNetChange_km2', ...
    'GainShare_pct','LossShare_pct','GainRank','LossRank'});

sourceTable = table( ...
    codes,provinceNames,sourceFiles,sourceSheets,sourceModified, ...
    usedHeaders(:,1),usedHeaders(:,2), ...
    usedHeaders(:,3),usedHeaders(:,4), ...
    'VariableNames',{ ...
    'ProvinceCode','Province','Workbook','Sheet','Modified', ...
    'YearHeader','AreaHeader','GainHeader','LossHeader'});

xjTable = annualTable(annualTable.ProvinceCode=="XJ",:);

writetable(annualTable, ...
    fullfile(OUT_DIR,'Province_Annual_Panel.csv'));

writetable(nationalTable, ...
    fullfile(OUT_DIR,'National_Annual_Summary.csv'));

writetable(contributionTable, ...
    fullfile(OUT_DIR,'Province_Cumulative_Contributions.csv'));

writetable(sourceTable, ...
    fullfile(OUT_DIR,'Input_Source_Audit.csv'));

writetable(xjTable, ...
    fullfile(OUT_DIR,'Xinjiang_Annual_Check.csv'));

excelFile = fullfile(OUT_DIR,'Result2_Heatmap_Statistics.xlsx');

writetable(annualTable,excelFile,'Sheet','Province_Annual');
writetable(nationalTable,excelFile,'Sheet','National_Annual');
writetable(contributionTable,excelFile,'Sheet','Contribution');
writetable(sourceTable,excelFile,'Sheet','Input_Sources');
writetable(xjTable,excelFile,'Sheet','Xinjiang_Check');

writetable(contributionTable(gainOrder(1:5),:), ...
    excelFile,'Sheet','Top5_Gain');

writetable(contributionTable(lossOrder(1:5),:), ...
    excelFile,'Sheet','Top5_Loss');

fprintf('\n新疆年度结果：\n');
disp(xjTable);

sharedTop = intersect(gainOrder(1:5),lossOrder(1:5),'stable');

fprintf('Gain前五省合计贡献：%.2f%%\n', ...
    sum(gainShare(gainOrder(1:5))));

fprintf('Loss前五省合计贡献：%.2f%%\n', ...
    sum(lossShare(lossOrder(1:5))));

fprintf('两组前五省重合数量：%d/5\n',numel(sharedTop));

fprintf('重合省份：%s\n', ...
    char(strjoin(provinceNames(sharedTop),', ')));

%% 8. 配色

netMap = makeColorMap([
    0.70 0.10 0.15
    0.86 0.40 0.43
    0.96 0.75 0.76
    1.00 1.00 1.00
    0.77 0.88 0.94
    0.40 0.65 0.81
    0.12 0.40 0.65],257);

gainMap = makeColorMap([
    1.00 1.00 1.00
    0.89 0.95 0.97
    0.67 0.83 0.90
    0.36 0.65 0.79
    0.08 0.39 0.61],256);

lossMap = makeColorMap([
    1.00 1.00 1.00
    0.99 0.90 0.88
    0.95 0.74 0.71
    0.85 0.49 0.46
    0.68 0.22 0.23],256);

turnoverMap = makeColorMap([
    1.00 1.00 1.00
    0.93 0.90 0.96
    0.79 0.72 0.88
    0.61 0.48 0.76
    0.38 0.23 0.56],256);

netMax = max(abs(net(:)));
flowMax = max([G(:);L(:)]);

if netMax<=0
    netMax = AREA_SCALE_KM2;
end

if flowMax<=0
    flowMax = AREA_SCALE_KM2;
end

netLimit = asinh(netMax/AREA_SCALE_KM2);
flowLimit = asinh(flowMax/AREA_SCALE_KM2);

plotData = {
    asinh(net/AREA_SCALE_KM2)
    asinh(G/AREA_SCALE_KM2)
    asinh(L/AREA_SCALE_KM2)
    100*turnoverForPlot
};

colorMaps = {netMap,gainMap,lossMap,turnoverMap};

colorLimits = {
    [-netLimit netLimit]
    [0 flowLimit]
    [0 flowLimit]
    [0 100]
};

netTicks = linspace(-netLimit,netLimit,5);
flowTicks = linspace(0,flowLimit,5);

netTickValues = AREA_SCALE_KM2*sinh(netTicks);
flowTickValues = AREA_SCALE_KM2*sinh(flowTicks);

netTickValues(3) = 0;
flowTickValues(1) = 0;

netLabels = arrayfun(@(v)sprintf('%.3g',v), ...
    netTickValues,'UniformOutput',false);

flowLabels = arrayfun(@(v)sprintf('%.3g',v), ...
    flowTickValues,'UniformOutput',false);

%% 9. 保存MAT数据

save(fullfile(OUT_DIR,'Result2_Heatmap_Data.mat'), ...
    'A','G','L','net','turnover','turnoverForPlot', ...
    'balanceResidual','codes','provinceNames', ...
    'AREA_YEARS','CHANGE_YEARS','AREA_SCALE_KM2', ...
    'AREA_TO_KM2','sourceTable', ...
    'annualTable','nationalTable','contributionTable', ...
    'colorLimits');

%% 10. 创建图窗
% 导出前保持图窗不可见，避免操作过程中误关闭图窗。
% 图窗句柄只保存在本函数内部，不会被工作区变量覆盖。

fig = figure( ...
    'Visible','off', ...
    'Color','w', ...
    'Units','centimeters', ...
    'Position',[2 2 FIG_WIDTH_CM FIG_HEIGHT_CM], ...
    'Name','Result 2: Provincial PV Changes', ...
    'NumberTitle','off', ...
    'MenuBar','none', ...
    'ToolBar','none', ...
    'InvertHardcopy','off');

set(fig, ...
    'PaperUnits','centimeters', ...
    'PaperSize',[FIG_WIDTH_CM FIG_HEIGHT_CM], ...
    'PaperPosition',[0 0 FIG_WIDTH_CM FIG_HEIGHT_CM], ...
    'PaperPositionMode','manual');

% 上方一个宽面板，下方三个窄面板。
axesPositions = [
    0.090 0.555 0.800 0.385
    0.090 0.105 0.190 0.350
    0.395 0.105 0.190 0.350
    0.700 0.105 0.190 0.350
];

colorbarPositions = [
    0.902 0.555 0.014 0.385
    0.292 0.105 0.014 0.350
    0.597 0.105 0.014 0.350
    0.902 0.105 0.014 0.350
];

titles = {
    '(a) Net PV Area Change'
    '(b) PV Gain'
    '(c) PV Loss'
    '(d) Pixel-State Turnover'
};

for panel = 1:4

    ax = axes( ...
        'Parent',fig, ...
        'Units','normalized', ...
        'Position',axesPositions(panel,:));

    img = imagesc(ax, ...
        1:nChangeYear,1:nProvince,plotData{panel});

    img.AlphaData = double(isfinite(plotData{panel}));

    set(ax, ...
        'YDir','reverse', ...
        'XLim',[0.5 nChangeYear+0.5], ...
        'YLim',[0.5 nProvince+0.5], ...
        'XTick',1:nChangeYear, ...
        'XTickLabel',cellstr(string(CHANGE_YEARS)), ...
        'YTick',1:nProvince, ...
        'YTickLabel',cellstr(codes), ...
        'FontName',FONT_NAME, ...
        'FontSize',7, ...
        'TickLabelInterpreter','none', ...
        'TickLength',[0 0], ...
        'LineWidth',0.7, ...
        'XColor',[0.15 0.15 0.15], ...
        'YColor',[0.15 0.15 0.15], ...
        'Color',[0.83 0.83 0.83], ...
        'Box','on', ...
        'Layer','top');

    if panel>1
        ax.FontSize = 6;
    end

    xtickangle(ax,0);

    colormap(ax,colorMaps{panel});
    caxis(ax,colorLimits{panel});

    title(ax,titles{panel}, ...
        'FontName',FONT_NAME, ...
        'FontSize',10, ...
        'FontWeight','bold', ...
        'Interpreter','none');

    xlabel(ax,'Year', ...
        'FontName',FONT_NAME, ...
        'FontSize',8);

    hold(ax,'on');

    for x = 0.5:1:(nChangeYear+0.5)
        line(ax,[x x],[0.5 nProvince+0.5], ...
            'Color','w','LineWidth',0.15, ...
            'HandleVisibility','off');
    end

    for y = 0.5:1:(nProvince+0.5)
        line(ax,[0.5 nChangeYear+0.5],[y y], ...
            'Color','w','LineWidth',0.15, ...
            'HandleVisibility','off');
    end

    hold(ax,'off');

    cb = colorbar(ax,'eastoutside');

    cb.Units = 'normalized';
    cb.Position = colorbarPositions(panel,:);
    cb.FontName = FONT_NAME;
    cb.FontSize = 6.5;
    cb.LineWidth = 0.6;
    cb.TickDirection = 'out';
    cb.TickLabelInterpreter = 'none';

    switch panel
        case 1
            cb.Ticks = netTicks;
            cb.TickLabels = netLabels;
            cb.Label.String = 'km^{2}';

        case {2,3}
            cb.Ticks = flowTicks;
            cb.TickLabels = flowLabels;
            cb.Label.String = 'km^{2}';

        case 4
            cb.Ticks = [0 25 50 75 100];
            cb.TickLabels = {'0','25','50','75','100'};
            cb.Label.String = '%';
    end

    cb.Label.Interpreter = 'tex';
    cb.Label.FontName = FONT_NAME;
    cb.Label.FontSize = 8;

    % 恢复固定面板位置，避免colorbar挤压坐标轴。
    ax.Position = axesPositions(panel,:);

    if isprop(ax,'Toolbar') && ~isempty(ax.Toolbar)
        ax.Toolbar.Visible = 'off';
    end
end

drawnow;

%% 11. 导出图件

if ~isgraphics(fig,'figure')
    error(['图窗句柄无效，停止导出。\n' ...
        '统计表已保存在：%s'],OUT_DIR);
end

figureBase = fullfile(OUT_DIR,'Fig3_Result2_Provincial_Heatmap');

% 先保存可编辑图窗，以便后续随时重新导出。
savefig(fig,[figureBase '.fig']);

% PNG/TIFF使用固定物理尺寸和600 DPI。
print(fig,[figureBase '.png'], ...
    '-dpng',sprintf('-r%d',DPI));

print(fig,[figureBase '.tif'], ...
    '-dtiff',sprintf('-r%d',DPI));

% PDF单独处理。即使PDF导出失败，已保存的图和统计表仍可使用。
pdfSaved = false;

try
    exportgraphics(fig,[figureBase '.pdf'], ...
        'ContentType','vector', ...
        'BackgroundColor','white');
    pdfSaved = true;

catch firstError

    warning('exportgraphics导出PDF失败，尝试print：%s', ...
        firstError.message);

    if isgraphics(fig,'figure')
        try
            print(fig,[figureBase '.pdf'],'-dpdf','-painters');
            pdfSaved = true;
        catch secondError
            warning('PDF导出失败：%s',secondError.message);
        end
    end
end

% 导出完成后显示图窗。
if isgraphics(fig,'figure')
    fig.Visible = 'on';
end

fprintf('\n========================================\n');
fprintf('输出目录：\n%s\n',OUT_DIR);
fprintf('PNG/TIFF：%d DPI\n',DPI);
fprintf('FIG及统计表：已保存\n');

if pdfSaved
    fprintf('PDF：已保存\n');
else
    fprintf('PDF：未成功导出；PNG/TIFF/FIG仍可使用。\n');
end

fprintf('最大面积平衡残差：%.8f km^2\n', ...
    max(abs(balanceResidual(:))));

fprintf('\n请先核对Xinjiang_Annual_Check.csv中的新疆数值。\n');

end

%% ==================== 以下为全部局部函数 ====================

function key = normalizeName(value)

key = lower(strtrim(string(value)));
key = regexprep(key,'[\s_\-（）()]','');

end

function workbook = findFormalWorkbook(provinceDir,folderName)
% 只搜索当前省份目录，不递归进入备份目录。

expected = fullfile(provinceDir, ...
    [folderName '_时空统计面板.xlsx']);

if isfile(expected)
    workbook = expected;
    return;
end

files = dir(provinceDir);
files = files(~[files.isdir]);

keep = false(numel(files),1);

for k = 1:numel(files)

    name = string(files(k).name);
    lowerName = lower(name);

    [~,~,ext] = fileparts(char(name));

    validExtension = ismember(lower(string(ext)), ...
        [".xlsx",".xls",".xlsm"]);

    excluded = startsWith(name,"~$") || ...
        any(contains(lowerName, ...
        ["working","backup","before","temp","draft","copy"])) || ...
        any(contains(name,["备份","副本","临时","旧版"]));

    keep(k) = validExtension && ...
        contains(name,"时空统计面板") && ~excluded;
end

candidates = files(keep);

if isempty(candidates)
    error('未找到正式时空统计面板：%s',provinceDir);
end

if numel(candidates)==1
    workbook = fullfile(provinceDir,candidates(1).name);
    return;
end

[index,ok] = listdlg( ...
    'PromptString',{'选择当前正式统计面板：',provinceDir}, ...
    'SelectionMode','single', ...
    'ListString',{candidates.name}, ...
    'ListSize',[650 220]);

if ~ok
    error('未选择正式工作簿：%s',provinceDir);
end

workbook = fullfile(provinceDir,candidates(index).name);

end

function sheet = findAnnualSheet(workbook,target)

sheets = string(sheetnames(workbook));

hit = find(strtrim(sheets)==string(target));

if isempty(hit)
    hit = find(contains(strtrim(sheets),string(target)));
end

if numel(hit)~=1
    error('无法唯一定位"%s"工作表：%s\n工作表：%s', ...
        target,workbook,char(strjoin(sheets,', ')));
end

sheet = char(sheets(hit));

end

function [area,gain,loss,selectedHeaders] = readAnnualPanel( ...
    workbook,sheet,areaYears,changeYears,factor,overrides)

raw = readcell(workbook,'Sheet',sheet);

if isempty(raw)
    error('工作表为空：%s',workbook);
end

nRows = size(raw,1);
nCols = size(raw,2);

headerRow = [];
bestScore = -Inf;

% 自动寻找前40行中的表头。
for r = 1:min(40,nRows)

    headers = strings(1,nCols);

    for c = 1:nCols
        headers(c) = cellText(raw{r,c});
    end

    masks = classifyHeaders(headers);

    for j = 1:4
        if strlength(overrides(j))>0
            masks(j,:) = strtrim(headers)==strtrim(overrides(j));
        end
    end

    if any(masks(1,:))
        score = 10+sum(any(masks(2:4,:),2));

        if score>bestScore
            bestScore = score;
            headerRow = r;
        end
    end
end

if isempty(headerRow)
    error(['无法识别年份表头：%s\n' ...
        '请在配置区填写YEAR_HEADER的实际名称。'],workbook);
end

headers = strings(1,nCols);

for c = 1:nCols
    headers(c) = cellText(raw{headerRow,c});
end

masks = classifyHeaders(headers);

descriptions = {
    '年份/年度'
    '当年光伏总面积'
    '新增面积Gain'
    '消失面积Loss'
};

columns = zeros(1,4);

for j = 1:4
    columns(j) = chooseColumn( ...
        headers,masks(j,:),overrides(j), ...
        descriptions{j},workbook);
end

if numel(unique(columns))~=4
    error('年份、面积、Gain和Loss必须选择不同的列：%s',workbook);
end

selectedHeaders = headers(columns);

area = nan(1,numel(areaYears));
gain = nan(1,numel(changeYears));
loss = nan(1,numel(changeYears));

found = false(1,numel(areaYears));

for r = (headerRow+1):nRows

    yearValue = parseYear(raw{r,columns(1)});

    if ~isfinite(yearValue)
        continue;
    end

    ai = find(areaYears==yearValue,1);

    if isempty(ai)
        continue;
    end

    if found(ai)
        error('同一年份出现多行：%s | %d',workbook,yearValue);
    end

    found(ai) = true;

    area(ai) = numericValue(raw{r,columns(2)})*factor;

    if ~isfinite(area(ai)) || area(ai)<0
        error('年度面积无效：%s | %d',workbook,yearValue);
    end

    ti = find(changeYears==yearValue,1);

    if ~isempty(ti)

        gain(ti) = numericValue(raw{r,columns(3)})*factor;
        loss(ti) = numericValue(raw{r,columns(4)})*factor;

        if ~isfinite(gain(ti)) || ~isfinite(loss(ti)) || ...
                gain(ti)<0 || loss(ti)<0
            error(['Gain或Loss无效：%s | %d\n' ...
                '两者应为非负面积，缺失值不能按0处理。'], ...
                workbook,yearValue);
        end
    end
end

if any(~found)
    error('缺少年份：%s | %s', ...
        workbook,char(strjoin(string(areaYears(~found)),', ')));
end

end

function masks = classifyHeaders(headers)

keys = lower(strtrim(string(headers)));
keys = regexprep(keys,'[\s_\-（）()\[\]{}]','');

masks = false(4,numel(keys));

for k = 1:numel(keys)

    key = keys(k);

    masks(1,k) = ismember(key,[ ...
        "year","years","endyear","年份","年度","年", ...
        "结束年份","年度间隔","统计年份","统计年度", ...
        "年份year","年度year"]);

    excluded = any(contains(key,[ ...
        "率","占比","比例","百分","rate","ratio", ...
        "percent","pct","%","％","像元数","像素数", ...
        "pixelcount","数量","累计","cumulative"]));

    gainWord = any(contains(key,[ ...
        "gain","新增","扩张","增加面积"]));

    lossWord = any(contains(key,[ ...
        "loss","消失","收缩","退役","减少面积"]));

    masks(3,k) = gainWord && ~lossWord && ~excluded;
    masks(4,k) = lossWord && ~gainWord && ~excluded;

    areaWord = any(contains(key,[ ...
        "总面积","覆盖面积","识别面积","光伏面积", ...
        "总量面积","当年面积","现有面积", ...
        "totalarea","mappedarea","pvarea","areakm"]));

    exactArea = ismember(key,[ ...
        "area","面积","面积平方公里","面积km²", ...
        "面积km2","面积km^2"]);

    forbidden = gainWord || lossWord || excluded || ...
        any(contains(key,[ ...
        "净","net","持续","存续","保留","稳定", ...
        "persistent","stable","retained"]));

    masks(2,k) = (areaWord || exactArea) && ~forbidden;
end

end

function column = chooseColumn( ...
    headers,mask,override,description,workbook)

if strlength(override)>0

    hit = find(strtrim(headers)==strtrim(override));

    if numel(hit)~=1
        error('指定表头不存在或不唯一：%s | %s', ...
            char(override),workbook);
    end

    column = hit;
    return;
end

hit = find(mask);

if numel(hit)==1
    column = hit;
    return;
end

available = find(strlength(headers)>0);

if isempty(available)
    error('表头为空：%s',workbook);
end

labels = cell(numel(available),1);

for k = 1:numel(available)
    labels{k} = sprintf('第%d列：%s', ...
        available(k),char(headers(available(k))));
end

[index,ok] = listdlg( ...
    'PromptString',{ ...
    ['请选择：' description], ...
    workbook, ...
    '请选面积列，不要选择比例、变化率或像元数量。'}, ...
    'SelectionMode','single', ...
    'ListString',labels, ...
    'ListSize',[700 280]);

if ~ok
    error('未选择%s列：%s',description,workbook);
end

column = available(index);

end

function yearValue = parseYear(value)

yearValue = NaN;

if isnumeric(value) && isscalar(value)
    if isfinite(value) && value==fix(value) && ...
            value>=1900 && value<=2100
        yearValue = double(value);
    end
    return;
end

if isdatetime(value) && isscalar(value)
    if ~isnat(value)
        yearValue = year(value);
    end
    return;
end

s = char(cellText(value));

token = regexp(s,'^(20\d{2})\s*年?$','tokens','once');

if ~isempty(token)
    yearValue = str2double(token{1});
    return;
end

token = regexp(s, ...
    '^(20\d{2})\s*年?\s*(?:->|-|–|—|~|～|至|/|→)\s*(20\d{2})\s*年?$', ...
    'tokens','once');

if ~isempty(token)

    firstYear = str2double(token{1});
    lastYear = str2double(token{2});

    if lastYear==firstYear+1
        yearValue = lastYear;
    end
end

end

function textValue = cellText(value)

textValue = "";

if isempty(value)
    return;
end

if ischar(value)
    textValue = string(value);

elseif isstring(value) && isscalar(value)
    if ~ismissing(value)
        textValue = value;
    end

elseif isnumeric(value) && isscalar(value)
    if isfinite(value)
        textValue = string(value);
    end
end

textValue = strtrim(textValue);

end

function number = numericValue(value)

number = NaN;

if isnumeric(value) && isscalar(value)
    number = double(value);
    return;
end

s = cellText(value);

if strlength(s)==0
    return;
end

s = replace(s,[",","，"],"");
s = regexprep(s,'\s','');

number = str2double(s);

end

function map = makeColorMap(anchors,nColors)
% 本函数已经包含在当前文件中，无需任何外部文件。

x = linspace(0,1,size(anchors,1));
xi = linspace(0,1,nColors);

map = interp1(x,anchors,xi,'linear');
map = min(1,max(0,map));

end