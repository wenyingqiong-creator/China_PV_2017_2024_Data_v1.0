% =========================================================================
% 全国光伏年度总量与双向变化：NC风格单张组合图
% MATLAB R2020a
%
% 输入：
% F:\minexperiment\output\扩张和收缩分析
%   └─ 省份\省份_时空统计面板.xlsx
%
% 工作表：
% 逐年演变趋势
%
% 主图：
% 蓝线：全国年度识别面积
% 青绿色正柱：Gain
% 珊瑚红负柱：Loss
% 黑线：Net
%
% 内嵌图：
% 扩张率、收缩率，相对于上年全国面积计算
%
% 输出：
% Fig_National_PV_Integrated.png      600 DPI
% Fig_National_PV_Integrated.tif      600 DPI
% Fig_National_PV_Integrated.pdf      矢量
% Fig_National_PV_Integrated.fig      可编辑
% National_Annual_Statistics.csv
% Province_Annual_Panel.csv
% Source_Files.csv
% Data_Checks.csv
% National_PV_Statistics.xlsx
% Analysis_Summary.txt
% Plot_Data.mat
%
% 不覆盖原省级统计表。
% 2017年仅报告总面积，变化指标设为NaN。
% Loss仅在图中向下显示，表中仍为非负数。
% =========================================================================
clear; clc; close all;

%% ======================== 1. 配置 ==============================
cfg.inputDir = 'F:\minexperiment\output\扩张和收缩分析';

cfg.years = (2017:2024)';
cfg.expectedProvinceCount = 34;

% 省级面积守恒不通过时，输出检查表后停止。
cfg.stopOnBalanceError = true;
cfg.absTolerance = 1e-6;
cfg.relTolerance = 1e-7;

cfg.outDir = fullfile(cfg.inputDir, ...
    ['National_PV_NC_' datestr(now,'yyyymmdd_HHMMSS')]);

% ---------- 字体 ----------
cfg.font = 'Arial';
cfg.fontSize = 8;
cfg.insetFontSize = 7;
cfg.labelSize = 9;

% ---------- 物理尺寸：180 mm × 115 mm ----------
cfg.widthCm = 18;
cfg.heightCm = 11.5;
cfg.dpi = 600;

% ---------- 参照截图的配色 ----------
cfg.blue = [0.15 0.34 0.70];
cfg.gainFill = [0.55 0.79 0.79];
cfg.lossFill = [0.94 0.55 0.53];
cfg.gainLine = [0.12 0.52 0.53];
cfg.lossLine = [0.79 0.28 0.28];
cfg.black = [0.16 0.16 0.16];
cfg.grid = [0.84 0.84 0.84];

assert(exist(cfg.inputDir,'dir') == 7, ...
    '输入目录不存在：%s',cfg.inputDir);

if exist(cfg.outDir,'dir') ~= 7
    mkdir(cfg.outDir);
end

fprintf('输入：%s\n',cfg.inputDir);
fprintf('输出：%s\n',cfg.outDir);

%% ======================== 2. 寻找省级统计表 =====================
folders = dir(cfg.inputDir);
folders = folders([folders.isdir]);
folders = folders(~ismember({folders.name},{'.','..'}));

sourceRows = cell(0,2);

for k = 1:numel(folders)
    province = folders(k).name;

    file = fullfile(cfg.inputDir,province, ...
        [province '_时空统计面板.xlsx']);

    if exist(file,'file') == 2
        sourceRows(end+1,:) = {province,file}; %#ok<SAGROW>
    end
end

assert(~isempty(sourceRows), ...
    '没有找到"省份\省份_时空统计面板.xlsx"。');

Source = cell2table(sourceRows, ...
    'VariableNames',{'Province','SourceFile'});
Source = sortrows(Source,'Province');

writetable(Source,fullfile(cfg.outDir,'Source_Files.csv'));

nP = height(Source);
nY = numel(cfg.years);

fprintf('发现%d个省级统计表。\n',nP);

assert(nP == cfg.expectedProvinceCount, ...
    ['发现%d个统计表，预期%d个。请检查Source_Files.csv，' ...
     '避免把不完整省份汇总标为全国结果。'], ...
    nP,cfg.expectedProvinceCount);

%% ======================== 3. 读取与检查 ========================
Area = nan(nP,nY);
Gain = nan(nP,nY);
Loss = nan(nP,nY);
OriginalNet = nan(nP,nY);

issues = cell(0,5);
readFailed = false;

for p = 1:nP
    province = Source.Province{p};

    fprintf('[%02d/%02d] %s\n',p,nP,province);

    try
        C = readcell(Source.SourceFile{p}, ...
            'Sheet','逐年演变趋势');

        data = parseAnnualSheet(C);

        for t = 1:nY
            idx = find(data(:,1) == cfg.years(t));

            if numel(idx) ~= 1
                error('%d年记录缺失或重复。',cfg.years(t));
            end

            Area(p,t) = data(idx,2);

            if t > 1
                Gain(p,t) = data(idx,3);
                Loss(p,t) = data(idx,4);
                OriginalNet(p,t) = data(idx,5);
            end
        end

        if any(~isfinite(Area(p,:))) || any(Area(p,:) < 0)
            error('总面积有缺失、非有限值或负值。');
        end

        if any(~isfinite(Gain(p,2:end))) || ...
           any(~isfinite(Loss(p,2:end))) || ...
           any(Gain(p,2:end) < 0) || ...
           any(Loss(p,2:end) < 0)
            error('Gain/Loss有缺失、非有限值或负值。');
        end

    catch ME
        readFailed = true;
        issues(end+1,:) = {province,NaN,'ERROR', ...
            'ReadFailure',ME.message}; %#ok<SAGROW>
    end
end

if readFailed
    writeIssues(issues,cfg.outDir);
    error('读取失败，详见Data_Checks.csv；本次未生成全国图。');
end

Net = Gain-Loss;
Residual = nan(nP,nY);
balanceFailed = false;

for p = 1:nP
    for t = 2:nY
        a0 = Area(p,t-1);
        a1 = Area(p,t);
        g = Gain(p,t);
        l = Loss(p,t);

        scale = max([a0,a1,g,l,1]);
        tol = max(cfg.absTolerance,cfg.relTolerance*scale);

        residual = (a1-a0)-(g-l);
        Residual(p,t) = residual;

        if abs(residual) > tol
            balanceFailed = true;
            issues(end+1,:) = {Source.Province{p}, ...
                cfg.years(t),'ERROR','AreaBalance', ...
                sprintf('面积守恒残差=%.12g km2',residual)};
        end

        if g > a1+tol || l > a0+tol
            balanceFailed = true;
            issues(end+1,:) = {Source.Province{p}, ...
                cfg.years(t),'ERROR','ChangeBounds', ...
                'Gain超过当年面积或Loss超过上年面积。'};
        end

        if isfinite(OriginalNet(p,t)) && ...
                abs(OriginalNet(p,t)-Net(p,t)) > tol
            issues(end+1,:) = {Source.Province{p}, ...
                cfg.years(t),'WARN','OriginalNet', ...
                '原Net与Gain-Loss不同，正式Net由Gain-Loss重算。'};
        end
    end
end

issues(end+1,:) = {'ALL',2017,'INFO','Baseline', ...
    '2017年仅报告总面积，变化指标为NaN。'};

issues(end+1,:) = {'ALL',NaN,'INFO','Interpretation', ...
    ['检查只针对Excel内部一致性，不验证上游TIF编码、' ...
     '网格或实际建设与退出事件。']};

Checks = writeIssues(issues,cfg.outDir);

%% ======================== 4. 输出省级面板 ======================
ProvincePanel = table( ...
    repelem(string(Source.Province),nY,1), ...
    repmat(cfg.years,nP,1), ...
    reshape(Area.',[],1), ...
    reshape(Gain.',[],1), ...
    reshape(Loss.',[],1), ...
    reshape(Net.',[],1), ...
    reshape(Residual.',[],1), ...
    'VariableNames',{'Province','Year','TotalArea_km2', ...
    'Gain_km2','Loss_km2','Net_km2','BalanceResidual_km2'});

writetable(ProvincePanel, ...
    fullfile(cfg.outDir,'Province_Annual_Panel.csv'));

if balanceFailed && cfg.stopOnBalanceError
    error(['省级统计未通过一致性检查。' ...
        '请先查看Data_Checks.csv，避免残差在全国汇总中相互抵消。']);
end

%% ======================== 5. 全国汇总 ==========================
A = sum(Area,1).';
G = sum(Gain,1).';
L = sum(Loss,1).';
N = G-L;

previousArea = [NaN;A(1:end-1)];
areaDifference = [NaN;diff(A)];

gainRate = nan(nY,1);
lossRate = nan(nY,1);
netRate = nan(nY,1);

valid = previousArea > 0 & isfinite(previousArea);

gainRate(valid) = 100*G(valid)./previousArea(valid);
lossRate(valid) = 100*L(valid)./previousArea(valid);
netRate(valid) = 100*N(valid)./previousArea(valid);

National = table( ...
    cfg.years,A,G,L,N, ...
    gainRate,lossRate,netRate, ...
    areaDifference,areaDifference-N, ...
    'VariableNames',{'Year','TotalArea_km2', ...
    'Gain_km2','Loss_km2','Net_km2', ...
    'GainRate_pct','LossRate_pct','NetRate_pct', ...
    'AreaDifference_km2','BalanceResidual_km2'});

writetable(National, ...
    fullfile(cfg.outDir,'National_Annual_Statistics.csv'));

try
    excelFile = fullfile(cfg.outDir,'National_PV_Statistics.xlsx');

    writetable(National,excelFile,'Sheet','National');
    writetable(ProvincePanel,excelFile,'Sheet','Province_Panel');
    writetable(Source,excelFile,'Sheet','Sources');
    writetable(Checks,excelFile,'Sheet','Checks');

catch ME
    warning('Excel导出失败，CSV已保存：%s',ME.message);
end

%% ======================== 6. 建立单张组合图 =====================
fig = figure( ...
    'Color','w', ...
    'Units','centimeters', ...
    'Position',[2 2 cfg.widthCm cfg.heightCm], ...
    'Renderer','painters', ...
    'InvertHardcopy','off');

% 使用手动布局，确保主图、内嵌图和图例位置固定。
mainPosition = [0.12 0.14 0.85 0.70];
insetPosition = [0.185 0.625 0.31 0.19];

ax = axes('Parent',fig, ...
    'Units','normalized','Position',mainPosition);
hold(ax,'on');

% ---------- Gain与Loss正负柱 ----------
hGain = bar(ax,cfg.years(2:end),G(2:end),0.54, ...
    'FaceColor',cfg.gainFill, ...
    'EdgeColor',cfg.gainLine, ...
    'LineWidth',0.55);

hLoss = bar(ax,cfg.years(2:end),-L(2:end),0.54, ...
    'FaceColor',cfg.lossFill, ...
    'EdgeColor',cfg.lossLine, ...
    'LineWidth',0.55);

% ---------- 零线 ----------
yline(ax,0,'-', ...
    'Color',[0.42 0.42 0.42], ...
    'LineWidth',0.7, ...
    'HandleVisibility','off');

% ---------- 总面积 ----------
hArea = plot(ax,cfg.years,A,'-s', ...
    'Color',cfg.blue, ...
    'LineWidth',1.5, ...
    'MarkerSize',4.2, ...
    'MarkerFaceColor','w', ...
    'MarkerEdgeColor',cfg.blue);

% ---------- 净变化 ----------
hNet = plot(ax,cfg.years(2:end),N(2:end),'-o', ...
    'Color',cfg.black, ...
    'LineWidth',1.15, ...
    'MarkerSize',3.8, ...
    'MarkerFaceColor','w', ...
    'MarkerEdgeColor',cfg.black);

styleAxes(ax,cfg.font,cfg.fontSize);

ax.YGrid = 'on';
ax.XGrid = 'off';
ax.GridColor = cfg.grid;
ax.GridAlpha = 0.48;
ax.GridLineStyle = '-';

xlim(ax,[2016.6 2024.4]);
xticks(ax,cfg.years);
xtickangle(ax,0);

xlabel(ax,'Year', ...
    'FontName',cfg.font,'FontSize',cfg.labelSize);

ylabel(ax,'Mapped PV area and annual change (km^{2})', ...
    'FontName',cfg.font,'FontSize',cfg.labelSize, ...
    'Interpreter','tex');

% ---------- 设置主图Y轴，并为内嵌图预留空间 ----------
allValues = [A;G(2:end);-L(2:end);N(2:end)];
yMin = min([0;allValues]);
yMax = max([0;allValues]);
span = max(yMax-yMin,1);

yLower = yMin-0.08*span;
yUpper = yMax+0.10*span;

% 内嵌图大致覆盖2017—2020年上方区域。
% 自动提高Y上限，使内嵌图下边界高于这些年份的数据。
earlyArea = A(cfg.years <= 2020);
earlyGain = G(cfg.years >= 2018 & cfg.years <= 2020);
earlyNet = N(cfg.years >= 2018 & cfg.years <= 2020);

earlyMaximum = max([0;earlyArea;earlyGain;earlyNet]);

insetBottomFraction = ...
    (insetPosition(2)-mainPosition(2))/mainPosition(4);

requiredUpper = yLower + ...
    (earlyMaximum+0.08*span-yLower)/insetBottomFraction;

yUpper = max(yUpper,requiredUpper);
ylim(ax,[yLower yUpper]);

% 图例在绘图区上方。
lg = legend(ax,[hArea,hGain,hLoss,hNet], ...
    {'Total mapped PV area','Gain','Loss','Net change'}, ...
    'Orientation','horizontal', ...
    'NumColumns',4, ...
    'Box','off', ...
    'FontName',cfg.font, ...
    'FontSize',cfg.fontSize);

lg.Units = 'normalized';
lg.Position = [0.115 0.89 0.85 0.055];

% ---------- 内嵌图：变化率 ----------
axInset = axes('Parent',fig, ...
    'Units','normalized', ...
    'Position',insetPosition, ...
    'Color','w');

hold(axInset,'on');

hGainRate = plot(axInset,cfg.years(2:end),gainRate(2:end),'-o', ...
    'Color',cfg.gainLine, ...
    'LineWidth',1.05, ...
    'MarkerSize',3.0, ...
    'MarkerFaceColor','w');

hLossRate = plot(axInset,cfg.years(2:end),lossRate(2:end),'--s', ...
    'Color',cfg.lossLine, ...
    'LineWidth',1.05, ...
    'MarkerSize',2.8, ...
    'MarkerFaceColor','w');

styleAxes(axInset,cfg.font,cfg.insetFontSize);
axInset.Box = 'on';
axInset.LineWidth = 0.55;
axInset.XGrid = 'off';
axInset.YGrid = 'off';

xlim(axInset,[2017.65 2024.35]);
xticks(axInset,[2018 2021 2024]);

rates = [gainRate(2:end);lossRate(2:end)];
rates = rates(isfinite(rates));

if isempty(rates) || max(rates) <= 0
    ylim(axInset,[0 1]);
else
    ylim(axInset,[0 1.15*max(rates)]);
end

ylabel(axInset,'Rate (%)', ...
    'FontName',cfg.font, ...
    'FontSize',cfg.insetFontSize);

title(axInset,'Annual change rates', ...
    'FontName',cfg.font, ...
    'FontSize',cfg.insetFontSize, ...
    'FontWeight','normal');

% 内嵌图图例单独放在其右边，避免遮挡曲线。
lgRate = legend(axInset,[hGainRate,hLossRate], ...
    {'Gain rate','Loss rate'}, ...
    'Box','off', ...
    'FontName',cfg.font, ...
    'FontSize',cfg.insetFontSize);

lgRate.Units = 'normalized';
lgRate.Position = [0.51 0.725 0.18 0.075];

% 精简说明，避免大标题和长段注释占据绘图区。
annotation(fig,'textbox',[0.12 0.025 0.85 0.045], ...
    'String', ...
    'Loss is displayed below zero; rates are relative to the preceding-year PV area.', ...
    'EdgeColor','none', ...
    'FontName',cfg.font, ...
    'FontSize',7, ...
    'Color',[0.30 0.30 0.30], ...
    'HorizontalAlignment','left', ...
    'VerticalAlignment','middle', ...
    'Margin',0);

drawnow;

%% ======================== 7. 导出 ==============================
baseName = fullfile(cfg.outDir,'Fig_National_PV_Integrated');

% 固定纸张尺寸，保证PDF与位图布局一致。
set(fig, ...
    'PaperUnits','centimeters', ...
    'PaperPosition',[0 0 cfg.widthCm cfg.heightCm], ...
    'PaperSize',[cfg.widthCm cfg.heightCm], ...
    'PaperPositionMode','manual');

% 适用于R2020a的整幅图导出方式。
print(fig,[baseName '.png'],'-dpng', ...
    sprintf('-r%d',cfg.dpi));

print(fig,[baseName '.tif'],'-dtiff', ...
    sprintf('-r%d',cfg.dpi));

print(fig,[baseName '.pdf'],'-dpdf','-painters');

savefig(fig,[baseName '.fig']);

save(fullfile(cfg.outDir,'Plot_Data.mat'), ...
    'cfg','Source','ProvincePanel','National','Checks');

%% ======================== 8. 自动输出分析摘要 ==================
periodNet = A(end)-A(1);

if A(1) > 0
    periodChangePct = 100*periodNet/A(1);
else
    periodChangePct = NaN;
end

% 净变化接近0时不计算贡献比，避免极不稳定的百分比。
netTolerance = max(cfg.absTolerance, ...
    cfg.relTolerance*max([A(1),A(end),1]));

if abs(periodNet) > netTolerance
    contribution2024 = 100*N(end)/periodNet;
else
    contribution2024 = NaN;
end

[maxNet,maxIdx] = max(N(2:end));
[minNet,minIdx] = min(N(2:end));
[maxGain,maxGainIdx] = max(G(2:end));
[maxLoss,maxLossIdx] = max(L(2:end));

summaryFile = fullfile(cfg.outDir,'Analysis_Summary.txt');
fid = fopen(summaryFile,'w','n','UTF-8');
assert(fid >= 0,'无法写出分析摘要。');
cleanup = onCleanup(@() fclose(fid));

fprintf(fid,'全国年度光伏识别面积与双向变化\n\n');
fprintf(fid,'统计省级单元数：%d\n',nP);
fprintf(fid,'2017年面积：%.6f km2\n',A(1));
fprintf(fid,'2024年面积：%.6f km2\n',A(end));
fprintf(fid,'研究期净变化：%.6f km2\n',periodNet);
fprintf(fid,'相对2017年变化：%.4f%%\n',periodChangePct);

fprintf(fid,'2018—2024累计Gain：%.6f km2\n',sum(G(2:end)));
fprintf(fid,'2018—2024累计Loss：%.6f km2\n',sum(L(2:end)));

fprintf(fid,'最大年度Net：%d年，%.6f km2\n', ...
    cfg.years(maxIdx+1),maxNet);

fprintf(fid,'最小年度Net：%d年，%.6f km2\n', ...
    cfg.years(minIdx+1),minNet);

fprintf(fid,'最大年度Gain：%d年，%.6f km2\n', ...
    cfg.years(maxGainIdx+1),maxGain);

fprintf(fid,'最大年度Loss：%d年，%.6f km2\n', ...
    cfg.years(maxLossIdx+1),maxLoss);

fprintf(fid,'2024年Net占全期净变化：%.4f%%\n',contribution2024);

fprintf(fid,'\n净变化为负的年份：');
negativeYears = cfg.years(isfinite(N) & N<0);

if isempty(negativeYears)
    fprintf(fid,'无\n');
else
    fprintf(fid,'%d ',negativeYears);
    fprintf(fid,'\n');
end

fprintf(fid,[ ...
    '\n说明：累计Gain/Loss可能重复计入同一位置。\n' ...
    '2024年贡献比在全期净变化接近0时不计算；' ...
    '存在其他年份负贡献时，该比例可能超过100%%。\n' ...
    '以上均为识别覆盖统计，不直接代表建设或退役事件。\n']);

clear cleanup

fprintf('\n================ 完成 ================\n');
disp(National);

fprintf('2017年面积：%.3f km2\n',A(1));
fprintf('2024年面积：%.3f km2\n',A(end));
fprintf('全期净变化：%.3f km2\n',periodNet);
fprintf('2024年Net占全期净变化：%.2f%%\n',contribution2024);
fprintf('结果目录：%s\n',cfg.outDir);

%% ======================== 局部函数 =============================

function data = parseAnnualSheet(C)
    if isempty(C) || size(C,1) < 2
        error('工作表为空。');
    end

    aliases = {
        {'年份','Year','Year_Array'}
        {'总面积_平方公里','TotalArea_km2','TotalArea_Array'}
        {'新增扩张面积_平方公里','Gain_km2','GainArea_Array'}
        {'退役收缩面积_平方公里','收缩面积_平方公里', ...
         '消失面积_平方公里','Loss_km2','LossArea_Array'}
        {'净增长面积_平方公里','净变化面积_平方公里', ...
         'Net_km2','NetGrowth_Array'}
    };

    headerRow = [];
    cols = nan(1,5);

    for r = 1:min(10,size(C,1))
        headers = cell(1,size(C,2));

        for j = 1:size(C,2)
            headers{j} = normalizeHeader(C{r,j});
        end

        testCols = nan(1,5);

        for q = 1:5
            names = cellfun(@normalizeHeader,aliases{q}, ...
                'UniformOutput',false);

            hits = find(ismember(headers,names));

            if numel(hits) == 1
                testCols(q) = hits;
            end
        end

        if all(isfinite(testCols(1:4)))
            headerRow = r;
            cols = testCols;
            break;
        end
    end

    if isempty(headerRow)
        error('无法识别年份、总面积、Gain、Loss列。');
    end

    data = nan(size(C,1)-headerRow,5);

    for r = 1:size(data,1)
        for q = 1:5
            if isfinite(cols(q))
                data(r,q) = numericValue(C{headerRow+r,cols(q)});
            end
        end
    end
end

function s = normalizeHeader(v)
    s = '';
    if isempty(v), return; end

    x = string(v);
    if ~isscalar(x) || ismissing(x), return; end

    s = lower(char(strtrim(x)));
    s = regexprep(s,'[\s_（）()]','');
end

function value = numericValue(v)
    value = NaN;

    if isempty(v), return; end

    if (isnumeric(v) || islogical(v)) && isscalar(v)
        value = double(v);

    elseif ischar(v) || (isstring(v) && isscalar(v))
        s = string(v);

        if ismissing(s), return; end

        s = replace(strtrim(s),',','');
        s = replace(s,'，','');
        value = str2double(s);
    end
end

function T = writeIssues(issues,outDir)
    T = cell2table(issues,'VariableNames', ...
        {'Province','Year','Level','Check','Message'});

    writetable(T,fullfile(outDir,'Data_Checks.csv'));
end

function styleAxes(ax,fontName,fontSize)
    set(ax, ...
        'FontName',fontName, ...
        'FontSize',fontSize, ...
        'FontWeight','normal', ...
        'LineWidth',0.7, ...
        'TickDir','out', ...
        'Box','off', ...
        'Layer','top', ...
        'XColor',[0.18 0.18 0.18], ...
        'YColor',[0.18 0.18 0.18], ...
        'TickLength',[0.012 0.012]);

    ax.YAxis.Exponent = 0;
end