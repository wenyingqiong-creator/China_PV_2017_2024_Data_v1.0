function Plot_Result2_Contributions_Consistent()
% 全国省级光伏变化贡献图
%
% 输入：
%   最新的 Analysis4_Annual_Contributions.csv
%   或 Analysis4_Annual_Contributions(2).csv 等同结构文件。
%
% 必需字段：
%   ProvinceFolder
%   ProvinceLabel
%   EndYear
%   Gain_km2
%   Loss_km2
%
% 图件：
%   左上：累计 Gain 前十省，突出前五省。
%   右上：累计 Loss 前十省，突出前五省。
%   左下：累计 Gain 前五省的年度贡献率。
%   右下：累计 Loss 前五省的年度贡献率。
%
% 本次调整：
%   下排标题位置：y = 0.485，height = 0.028。
%   下排图例位置：y = 0.425，height = 0.055。
%   标题与图例更靠近下排折线图。
%
% 输出：
%   PNG、TIFF：600 DPI。
%   PDF：矢量格式。
%   FIG、排名 CSV、全国年度统计 CSV、MAT。
%
% 不添加 a、b、c、d 标注。
% 所有贡献率均由输入文件中的 Gain、Loss 面积重新计算。
%
% 保存文件名：
%   Plot_Result2_Contributions_Consistent.m

%% 1. 参数

YEARS = 2018:2024;
N_PROVINCES = 34;

TOP_N = 5;
SHOW_N = 10;

DPI = 600;
FONT_NAME = 'Arial';

FIG_WIDTH_CM = 29;
FIG_HEIGHT_CM = 24;

EXPORT_TIFF = true;
EXPORT_PDF  = true;
EXPORT_FIG  = true;

% 与 Result1 保持一致的 Gain / Loss 配色
GAIN_FACE = [0.52, 0.76, 0.75];
LOSS_FACE = [0.94, 0.54, 0.52];
OTHER_FACE = [0.78, 0.80, 0.81];

% 折线颜色：同一省份在两个下排面板中保持相同颜色
LINE_COLORS = [
    0.12, 0.32, 0.72;   % 蓝色
    0.00, 0.53, 0.55;   % 青绿色
    0.88, 0.24, 0.25;   % 红色
    0.25, 0.25, 0.25;   % 深灰色
    0.58, 0.43, 0.70;   % 紫色
    0.69, 0.46, 0.25;   % 棕色
    0.34, 0.62, 0.76;
    0.72, 0.46, 0.60;
    0.48, 0.58, 0.32;
    0.55, 0.55, 0.55
];

MARKERS = {'o','s','^','d','v','>','<','p','h','x'};

%% 2. 选择最新年度贡献文件

[fileName, fileDir] = uigetfile( ...
    {'*.csv', 'Annual contribution table (*.csv)'}, ...
    '选择修改澳门数据后最新的 Analysis4_Annual_Contributions.csv');

if isequal(fileName, 0)
    fprintf('已取消。\n');
    return;
end

inputFile = fullfile(fileDir, fileName);

T = readtable(inputFile, ...
    'PreserveVariableNames', true, ...
    'Encoding', 'UTF-8');

requiredFields = {
    'ProvinceFolder'
    'ProvinceLabel'
    'EndYear'
    'Gain_km2'
    'Loss_km2'
};

missingFields = requiredFields( ...
    ~ismember(requiredFields, T.Properties.VariableNames));

if ~isempty(missingFields)
    error('输入文件缺少字段：%s', ...
        strjoin(missingFields, ', '));
end

provinceColumn = strtrim(string(T.ProvinceFolder));
labelColumn = strtrim(string(T.ProvinceLabel));

yearColumn = toNumeric(T.EndYear);
gainColumn = toNumeric(T.Gain_km2);
lossColumn = toNumeric(T.Loss_km2);

if any(ismissing(provinceColumn)) || any(provinceColumn == "")
    error('ProvinceFolder 中存在空值。');
end

if any(~isfinite(yearColumn))
    error('EndYear 中存在无法识别的年份。');
end

if any(~isfinite(gainColumn)) || any(~isfinite(lossColumn))
    error('Gain_km2 或 Loss_km2 中存在缺失值或非数值。');
end

if any(gainColumn < 0) || any(lossColumn < 0)
    error('Gain_km2 和 Loss_km2 应为非负面积。');
end

if any(~ismember(yearColumn, YEARS))
    error('输入表应只包含 2018—2024 七个结束年份。');
end

%% 3. 重建省份 × 年份矩阵

provinceCodes = unique(provinceColumn, 'stable');
nProvince = numel(provinceCodes);
nYear = numel(YEARS);

if nProvince ~= N_PROVINCES
    error('应包含34个省级行政区，当前识别到%d个。', nProvince);
end

if height(T) ~= nProvince * nYear
    error('应有%d行省份—年份记录，当前为%d行。', ...
        nProvince * nYear, height(T));
end

G = nan(nProvince, nYear);
L = nan(nProvince, nYear);
provinceNames = strings(nProvince, 1);

for p = 1:nProvince

    provinceRows = provinceColumn == provinceCodes(p);
    firstRow = find(provinceRows, 1, 'first');

    provinceNames(p) = standardProvinceName( ...
        provinceCodes(p), labelColumn(firstRow));

    for j = 1:nYear

        row = find(provinceRows & yearColumn == YEARS(j));

        if isempty(row)
            error('缺少 %s 的 %d 年记录。', ...
                char(provinceCodes(p)), YEARS(j));
        end

        if numel(row) > 1
            error('%s 的 %d 年存在重复记录。', ...
                char(provinceCodes(p)), YEARS(j));
        end

        G(p,j) = gainColumn(row);
        L(p,j) = lossColumn(row);
    end
end

%% 4. 重新计算累计贡献与年度贡献

cumulativeGain = sum(G, 2);
cumulativeLoss = sum(L, 2);

nationalGain = sum(G, 1);
nationalLoss = sum(L, 1);

totalGain = sum(cumulativeGain);
totalLoss = sum(cumulativeLoss);

if totalGain <= 0 || totalLoss <= 0
    error('全国累计 Gain 或 Loss 为0，无法计算对应的累计贡献率。');
end

gainContribution = 100 * cumulativeGain / totalGain;
lossContribution = 100 * cumulativeLoss / totalLoss;

annualGainShare = nan(size(G));
annualLossShare = nan(size(L));

validGainYears = nationalGain > 0;
validLossYears = nationalLoss > 0;

annualGainShare(:,validGainYears) = ...
    100 * bsxfun(@rdivide, ...
    G(:,validGainYears), nationalGain(validGainYears));

annualLossShare(:,validLossYears) = ...
    100 * bsxfun(@rdivide, ...
    L(:,validLossYears), nationalLoss(validLossYears));

% 累计面积降序排列；相同面积按输入顺序排列
[~, gainOrder] = sortrows( ...
    [-cumulativeGain, (1:nProvince)'], [1 2]);

[~, lossOrder] = sortrows( ...
    [-cumulativeLoss, (1:nProvince)'], [1 2]);

topGain = gainOrder(1:TOP_N);
topLoss = lossOrder(1:TOP_N);

showGain = gainOrder(1:SHOW_N);
showLoss = lossOrder(1:SHOW_N);

topGainShare = sum(gainContribution(topGain));
topLossShare = sum(lossContribution(topLoss));

combinedGainShare = sum(annualGainShare(topGain,:), 1);
combinedLossShare = sum(annualLossShare(topLoss,:), 1);

sharedProvinces = intersect(topGain, topLoss, 'stable');

% 两组前五省的并集决定颜色和符号；
% 同一个省份在两个面板中保持相同颜色和符号。
leaderUnion = unique([topGain; topLoss], 'stable');

gainRank = zeros(nProvince,1);
lossRank = zeros(nProvince,1);

gainRank(gainOrder) = (1:nProvince)';
lossRank(lossOrder) = (1:nProvince)';

%% 5. 创建输出文件夹并保存核对数据

timeStamp = datestr(now, 'yyyymmdd_HHMMSS_FFF');
outDir = fullfile(fileDir, ...
    ['Provincial_Contributions_Replot_' timeStamp]);

[ok, message] = mkdir(outDir);

if ~ok
    error('无法创建输出文件夹：%s', message);
end

rankingTable = table( ...
    provinceCodes, ...
    provinceNames, ...
    cumulativeGain, ...
    gainContribution, ...
    gainRank, ...
    cumulativeLoss, ...
    lossContribution, ...
    lossRank, ...
    'VariableNames', { ...
    'ProvinceFolder', ...
    'ProvinceName', ...
    'CumulativeGain_km2', ...
    'GainContribution_pct', ...
    'GainRank', ...
    'CumulativeLoss_km2', ...
    'LossContribution_pct', ...
    'LossRank'});

rankingTable = sortrows(rankingTable, 'GainRank');

nationalTable = table( ...
    YEARS(:), ...
    nationalGain(:), ...
    nationalLoss(:), ...
    combinedGainShare(:), ...
    combinedLossShare(:), ...
    'VariableNames', { ...
    'EndYear', ...
    'NationalGain_km2', ...
    'NationalLoss_km2', ...
    'FixedGainTop5_AnnualShare_pct', ...
    'FixedLossTop5_AnnualShare_pct'});

writetable(rankingTable, ...
    fullfile(outDir, 'Ranking_Check.csv'));

writetable(nationalTable, ...
    fullfile(outDir, 'National_Annual_Check.csv'));

save(fullfile(outDir, 'Contribution_Plot_Data.mat'), ...
    'G', 'L', ...
    'provinceCodes', 'provinceNames', 'YEARS', ...
    'cumulativeGain', 'cumulativeLoss', ...
    'nationalGain', 'nationalLoss', ...
    'gainContribution', 'lossContribution', ...
    'annualGainShare', 'annualLossShare', ...
    'topGain', 'topLoss', 'sharedProvinces', ...
    'combinedGainShare', 'combinedLossShare', ...
    'inputFile');

%% 6. 创建图窗

fig = figure( ...
    'Name', 'Provincial contributions', ...
    'NumberTitle', 'off', ...
    'Color', 'w', ...
    'Units', 'centimeters', ...
    'Position', [2 2 FIG_WIDTH_CM FIG_HEIGHT_CM], ...
    'MenuBar', 'none', ...
    'ToolBar', 'none');

set(fig, ...
    'PaperUnits', 'centimeters', ...
    'PaperPosition', [0 0 FIG_WIDTH_CM FIG_HEIGHT_CM], ...
    'PaperSize', [FIG_WIDTH_CM FIG_HEIGHT_CM], ...
    'PaperPositionMode', 'manual', ...
    'InvertHardcopy', 'off');

% 上排条形图位置
upperLeftPos  = [0.135 0.575 0.325 0.350];
upperRightPos = [0.625 0.575 0.325 0.350];

% 下排折线图位置保持不变
lowerLeftPos  = [0.135 0.185 0.325 0.235];
lowerRightPos = [0.625 0.185 0.325 0.235];

% 本次修改：下排标题向下移动
lowerTitleY = 0.485;
lowerTitleH = 0.028;

% 本次修改：下排图例同步向下移动并压缩高度
lowerLegendY = 0.425;
lowerLegendH = 0.055;

% 上排两个条形图共用相同横坐标范围
xMax = 1.60 * max([cumulativeGain; cumulativeLoss]);

%% 7. 左上：累计 Gain

axGain = axes( ...
    'Parent', fig, ...
    'Units', 'normalized', ...
    'Position', upperLeftPos);

drawRankingPanel( ...
    axGain, ...
    cumulativeGain(showGain), ...
    gainContribution(showGain), ...
    provinceNames(showGain), ...
    GAIN_FACE, OTHER_FACE, TOP_N, ...
    xMax, FONT_NAME);

title(axGain, { ...
    'Cumulative PV gain', ...
    sprintf('Top five: %.2f%% of national total', topGainShare)}, ...
    'FontName', FONT_NAME, ...
    'FontSize', 10, ...
    'FontWeight', 'bold', ...
    'Color', 'k', ...
    'Interpreter', 'none');

%% 8. 右上：累计 Loss

axLoss = axes( ...
    'Parent', fig, ...
    'Units', 'normalized', ...
    'Position', upperRightPos);

drawRankingPanel( ...
    axLoss, ...
    cumulativeLoss(showLoss), ...
    lossContribution(showLoss), ...
    provinceNames(showLoss), ...
    LOSS_FACE, OTHER_FACE, TOP_N, ...
    xMax, FONT_NAME);

title(axLoss, { ...
    'Cumulative PV loss', ...
    sprintf('Top five: %.2f%% of national total', topLossShare)}, ...
    'FontName', FONT_NAME, ...
    'FontSize', 10, ...
    'FontWeight', 'bold', ...
    'Color', 'k', ...
    'Interpreter', 'none');

%% 9. 左下：Gain 前五省年度贡献

axAnnualGain = axes( ...
    'Parent', fig, ...
    'Units', 'normalized', ...
    'Position', lowerLeftPos);

gainLines = drawAnnualPanel( ...
    axAnnualGain, YEARS, annualGainShare, ...
    topGain, sharedProvinces, leaderUnion, ...
    LINE_COLORS, MARKERS, FONT_NAME);

gainLegend = legend( ...
    axAnnualGain, gainLines, ...
    cellstr(provinceNames(topGain)), ...
    'NumColumns', 3, ...
    'Orientation', 'horizontal', ...
    'Box', 'off', ...
    'FontName', FONT_NAME, ...
    'FontSize', 8, ...
    'Interpreter', 'none');

gainLegend.AutoUpdate = 'off';
gainLegend.Units = 'normalized';

gainLegend.Position = [ ...
    lowerLeftPos(1), lowerLegendY, ...
    lowerLeftPos(3), lowerLegendH];

% 图例定位后重新固定坐标轴，避免自动布局改变轴位置
axAnnualGain.Position = lowerLeftPos;

% 下排标题使用独立文本框，避免贴近上排横坐标
annotation(fig, 'textbox', [ ...
    lowerLeftPos(1), lowerTitleY, ...
    lowerLeftPos(3), lowerTitleH], ...
    'String', 'Annual shares of gain leaders', ...
    'FontName', FONT_NAME, ...
    'FontSize', 10, ...
    'FontWeight', 'bold', ...
    'HorizontalAlignment', 'center', ...
    'VerticalAlignment', 'middle', ...
    'EdgeColor', 'none', ...
    'Margin', 0, ...
    'Interpreter', 'none', ...
    'Color', 'k');

%% 10. 右下：Loss 前五省年度贡献

axAnnualLoss = axes( ...
    'Parent', fig, ...
    'Units', 'normalized', ...
    'Position', lowerRightPos);

lossLines = drawAnnualPanel( ...
    axAnnualLoss, YEARS, annualLossShare, ...
    topLoss, sharedProvinces, leaderUnion, ...
    LINE_COLORS, MARKERS, FONT_NAME);

lossLegend = legend( ...
    axAnnualLoss, lossLines, ...
    cellstr(provinceNames(topLoss)), ...
    'NumColumns', 3, ...
    'Orientation', 'horizontal', ...
    'Box', 'off', ...
    'FontName', FONT_NAME, ...
    'FontSize', 8, ...
    'Interpreter', 'none');

lossLegend.AutoUpdate = 'off';
lossLegend.Units = 'normalized';

lossLegend.Position = [ ...
    lowerRightPos(1), lowerLegendY, ...
    lowerRightPos(3), lowerLegendH];

axAnnualLoss.Position = lowerRightPos;

annotation(fig, 'textbox', [ ...
    lowerRightPos(1), lowerTitleY, ...
    lowerRightPos(3), lowerTitleH], ...
    'String', 'Annual shares of loss leaders', ...
    'FontName', FONT_NAME, ...
    'FontSize', 10, ...
    'FontWeight', 'bold', ...
    'HorizontalAlignment', 'center', ...
    'VerticalAlignment', 'middle', ...
    'EdgeColor', 'none', ...
    'Margin', 0, ...
    'Interpreter', 'none', ...
    'Color', 'k');

%% 11. 下排合计贡献说明

gainShareText = formatShareSequence(combinedGainShare);
lossShareText = formatShareSequence(combinedLossShare);

annotation(fig, 'textbox', [0.135 0.070 0.325 0.045], ...
    'String', sprintf( ...
    'Combined share (%%), 2018–2024\n%s', gainShareText), ...
    'FontName', FONT_NAME, ...
    'FontSize', 7.2, ...
    'HorizontalAlignment', 'left', ...
    'VerticalAlignment', 'top', ...
    'EdgeColor', 'none', ...
    'Margin', 0, ...
    'Interpreter', 'none', ...
    'Color', 'k');

annotation(fig, 'textbox', [0.625 0.070 0.325 0.045], ...
    'String', sprintf( ...
    'Combined share (%%), 2018–2024\n%s', lossShareText), ...
    'FontName', FONT_NAME, ...
    'FontSize', 7.2, ...
    'HorizontalAlignment', 'left', ...
    'VerticalAlignment', 'top', ...
    'EdgeColor', 'none', ...
    'Margin', 0, ...
    'Interpreter', 'none', ...
    'Color', 'k');

sharedNames = strjoin( ...
    cellstr(provinceNames(sharedProvinces)), ', ');

if isempty(sharedProvinces)
    sharedNames = 'None';
end

annotation(fig, 'textbox', [0.135 0.015 0.815 0.030], ...
    'String', sprintf( ...
    'Shared top-five provinces (%d/%d): %s', ...
    numel(sharedProvinces), TOP_N, sharedNames), ...
    'FontName', FONT_NAME, ...
    'FontSize', 9, ...
    'FontWeight', 'bold', ...
    'HorizontalAlignment', 'left', ...
    'VerticalAlignment', 'middle', ...
    'EdgeColor', 'none', ...
    'Margin', 0, ...
    'Interpreter', 'none', ...
    'Color', 'k');

%% 12. 清除坐标轴工具栏

axesHandles = [axGain, axLoss, axAnnualGain, axAnnualLoss];

for k = 1:numel(axesHandles)
    disableAxesToolbar(axesHandles(k));
end

drawnow;

if ~isgraphics(fig, 'figure')
    error('图窗已关闭，无法导出。请重新运行，并在导出完成前保持图窗打开。');
end

%% 13. 导出

figureBase = fullfile(outDir, ...
    'Result2_Provincial_Contributions');

fprintf('\n开始导出，请保持图窗打开。\n');

% PNG：600 DPI
exportgraphics(fig, ...
    [figureBase '_600dpi.png'], ...
    'Resolution', DPI, ...
    'BackgroundColor', 'white');

fprintf('PNG 已保存：%s\n', ...
    [figureBase '_600dpi.png']);

% TIFF：600 DPI
if EXPORT_TIFF

    exportgraphics(fig, ...
        [figureBase '_600dpi.tif'], ...
        'Resolution', DPI, ...
        'BackgroundColor', 'white');

    fprintf('TIFF 已保存。\n');
end

% PDF：矢量格式，DPI不适用于矢量元素
if EXPORT_PDF

    exportgraphics(fig, ...
        [figureBase '_Vector.pdf'], ...
        'ContentType', 'vector', ...
        'BackgroundColor', 'white');

    fprintf('PDF 已保存。\n');
end

% MATLAB可编辑图窗
if EXPORT_FIG
    savefig(fig, [figureBase '.fig']);
    fprintf('FIG 已保存。\n');
end

%% 14. 输出核对结果

fprintf('\n========== 计算与绘图完成 ==========\n');

fprintf('\n累计 Gain 前五省：\n');

for k = 1:TOP_N

    p = topGain(k);

    fprintf('%d. %-16s %10.2f km^2    %6.2f%%\n', ...
        k, char(provinceNames(p)), ...
        cumulativeGain(p), gainContribution(p));
end

fprintf('Gain 前五省合计贡献：%.2f%%\n', topGainShare);

fprintf('\n累计 Loss 前五省：\n');

for k = 1:TOP_N

    p = topLoss(k);

    fprintf('%d. %-16s %10.2f km^2    %6.2f%%\n', ...
        k, char(provinceNames(p)), ...
        cumulativeLoss(p), lossContribution(p));
end

fprintf('Loss 前五省合计贡献：%.2f%%\n', topLossShare);

fprintf('\n两组前五省重合：%d/%d\n', ...
    numel(sharedProvinces), TOP_N);

fprintf('重合省份：%s\n', sharedNames);

fprintf('\n输出目录：\n%s\n', outDir);

end


%% =========================================================
% 局部函数1：绘制累计面积排序条形图
%% =========================================================
function drawRankingPanel(ax, values, shares, names, ...
    highlightColor, otherColor, topN, xMax, fontName)

n = numel(values);

barColors = repmat(otherColor, n, 1);
barColors(1:min(topN,n),:) = ...
    repmat(highlightColor, min(topN,n), 1);

hold(ax, 'on');

b = barh(ax, 1:n, values, 0.64, ...
    'FaceColor', 'flat', ...
    'EdgeColor', 'none');

b.CData = barColors;

set(ax, ...
    'YDir', 'reverse', ...
    'YTick', 1:n, ...
    'YTickLabel', cellstr(names), ...
    'TickLabelInterpreter', 'none', ...
    'FontName', fontName, ...
    'FontSize', 9, ...
    'LineWidth', 0.8, ...
    'Box', 'off', ...
    'XGrid', 'off', ...
    'YGrid', 'off', ...
    'XColor', [0.15 0.15 0.15], ...
    'YColor', [0.15 0.15 0.15], ...
    'Color', 'w', ...
    'TickDir', 'out');

xlim(ax, [0 xMax]);
ylim(ax, [0.35 n+0.65]);

xlabel(ax, 'Cumulative area (km^2)', ...
    'FontName', fontName, ...
    'FontSize', 9, ...
    'Color', 'k', ...
    'Interpreter', 'tex');

labelOffset = 0.013 * xMax;

for j = 1:n

    text(ax, values(j)+labelOffset, j, ...
        sprintf('%.1f | %.1f%%', values(j), shares(j)), ...
        'FontName', fontName, ...
        'FontSize', 7.2, ...
        'Color', 'k', ...
        'HorizontalAlignment', 'left', ...
        'VerticalAlignment', 'middle', ...
        'Interpreter', 'none', ...
        'Clipping', 'on');
end

hold(ax, 'off');

end


%% =========================================================
% 局部函数2：绘制年度贡献折线图
%% =========================================================
function lineHandles = drawAnnualPanel(ax, years, shares, ...
    leaders, sharedProvinces, leaderUnion, colors, markers, fontName)

hold(ax, 'on');

lineHandles = gobjects(numel(leaders),1);

for k = 1:numel(leaders)

    p = leaders(k);

    styleIndex = find(leaderUnion == p, 1, 'first');

    thisColor = colors(styleIndex,:);
    thisMarker = markers{styleIndex};

    if ismember(p, sharedProvinces)
        lineStyle = '-';
    else
        lineStyle = '--';
    end

    lineHandles(k) = plot(ax, years, shares(p,:), ...
        'LineStyle', lineStyle, ...
        'Color', thisColor, ...
        'LineWidth', 1.55, ...
        'Marker', thisMarker, ...
        'MarkerSize', 5, ...
        'MarkerFaceColor', 'white', ...
        'MarkerEdgeColor', thisColor);
end

set(ax, ...
    'FontName', fontName, ...
    'FontSize', 9, ...
    'LineWidth', 0.8, ...
    'Box', 'off', ...
    'XTick', years, ...
    'YTick', 0:20:100, ...
    'XGrid', 'off', ...
    'YGrid', 'on', ...
    'GridColor', [0.78 0.78 0.78], ...
    'GridAlpha', 0.5, ...
    'XColor', [0.15 0.15 0.15], ...
    'YColor', [0.15 0.15 0.15], ...
    'Color', 'w', ...
    'TickDir', 'out');

xlim(ax, [years(1)-0.2 years(end)+0.2]);
ylim(ax, [0 100]);

xtickangle(ax, 45);

xlabel(ax, 'Interval ending year', ...
    'FontName', fontName, ...
    'FontSize', 9, ...
    'Color', 'k');

ylabel(ax, 'National share (%)', ...
    'FontName', fontName, ...
    'FontSize', 9, ...
    'Color', 'k');

hold(ax, 'off');

end


%% =========================================================
% 局部函数3：统一英文省份名称
%% =========================================================
function name = standardProvinceName(code, originalLabel)

key = lower(strtrim(char(code)));
key = regexprep(key, '[\s_\-]', '');

switch key

    case {'ah','anhui'}
        name = "Anhui";

    case {'bj','beijing'}
        name = "Beijing";

    case {'cq','chongqing'}
        name = "Chongqing";

    case {'fj','fujian'}
        name = "Fujian";

    case {'gd','guangdong'}
        name = "Guangdong";

    case {'gs','gansu'}
        name = "Gansu";

    case {'gx','guangxi'}
        name = "Guangxi";

    case {'gzh','gz','guizhou'}
        name = "Guizhou";

    case {'hain','hainan'}
        name = "Hainan";

    case {'heb','hebei'}
        name = "Hebei";

    case {'hen','henan'}
        name = "Henan";

    case {'hlj','heilongjiang'}
        name = "Heilongjiang";

    case {'hub','hubei'}
        name = "Hubei";

    case {'hun','hunan'}
        name = "Hunan";

    case {'jl','jilin'}
        name = "Jilin";

    case {'js','jiangsu'}
        name = "Jiangsu";

    case {'jx','jiangxi'}
        name = "Jiangxi";

    case {'ln','liaoning'}
        name = "Liaoning";

    case {'nmg','innermongolia'}
        name = "Inner Mongolia";

    case {'nx','ningxia'}
        name = "Ningxia";

    case {'qh','qinghai'}
        name = "Qinghai";

    case {'sc','sichuan'}
        name = "Sichuan";

    case {'sd','shandong'}
        name = "Shandong";

    case {'sh','shanghai'}
        name = "Shanghai";

    case {'sx','shanxi'}
        name = "Shanxi";

    case {'shaanx','shaanxi'}
        name = "Shaanxi";

    case {'tj','tianjin'}
        name = "Tianjin";

    case {'tw','taiwan'}
        name = "Taiwan";

    case {'xj','xinjiang'}
        name = "Xinjiang";

    case {'xz','xizang','tibet'}
        name = "Xizang";

    case {'yn','yunnan'}
        name = "Yunnan";

    case {'zj','zhejiang'}
        name = "Zhejiang";

    case {'hk','xg','xianggang','hongkong'}
        name = "Hong Kong";

    case {'mo','am','aomen','macao','macau'}
        name = "Macao";

    otherwise

        name = strtrim(string(originalLabel));

        if ismissing(name) || strlength(name) == 0
            name = string(code);
        end
end

end


%% =========================================================
% 局部函数4：数值列转换
%% =========================================================
function values = toNumeric(column)

if isnumeric(column)
    values = double(column(:));
else
    values = str2double(strtrim(string(column(:))));
end

end


%% =========================================================
% 局部函数5：格式化七个年份的合计贡献率
%% =========================================================
function txt = formatShareSequence(values)

parts = cell(1,numel(values));

for k = 1:numel(values)

    if isfinite(values(k))
        parts{k} = sprintf('%.1f', values(k));
    else
        parts{k} = 'NA';
    end
end

txt = strjoin(parts, ' / ');

end


%% =========================================================
% 局部函数6：隐藏坐标轴工具栏
%% =========================================================
function disableAxesToolbar(ax)

if isprop(ax, 'Toolbar')
    ax.Toolbar.Visible = 'off';
end

if exist('disableDefaultInteractivity', 'file') == 2
    disableDefaultInteractivity(ax);
end

end