% =========================================================================
% 全国光伏面积异常趋势：省级贡献排查
% MATLAB R2020a及以上
%
% 直接读取各省现有Excel，不读取TIF，不修改原统计。
%
% 输入：
% F:\minexperiment\output\扩张和收缩分析\省份代码\
%                              省份代码_时空统计面板.xlsx
%
% 读取工作表：
% 逐年演变趋势
%
% 输出：
% Province_Trend_Diagnosis.xlsx
% 01_Provincial_Net_Change_600dpi.png
% 02_Decline_Contributors_600dpi.png（存在全国下降年份时）
%
% 注意：
% 异常标记用于确定排查优先级，不等于证明分类错误。
% =========================================================================
clear; clc; close all;

%% 1. 路径与参数
inputDir = 'F:\minexperiment\output\扩张和收缩分析';
outDir = fullfile(inputDir,'省级异常趋势排查');

if ~exist(inputDir,'dir')
    error('输入目录不存在：%s',inputDir);
end

if ~exist(outDir,'dir')
    mkdir(outDir);
end

years = 2017:2024;
changeYears = years(2:end);
expectedProvinceCount = 34;

% ---------- 可调整的排查阈值 ----------
% 同时满足绝对变化和相对变化，标为大幅变化。
absoluteThreshold = 20;       % km²
relativeThreshold = 30;       % %

% 或：一个省贡献了当年全国总减少量的至少10%，且减少至少20 km²。
declineShareThreshold = 10;   % %

% 当年下降省份累计贡献达到80%的省份，列为主要下降贡献省份。
cumulativeTarget = 80;        % %

dpi = 600;
fontName = 'Times New Roman';

set(groot,'defaultAxesFontName',fontName);
set(groot,'defaultTextFontName',fontName);
set(groot,'defaultAxesFontSize',11);
set(groot,'defaultAxesFontWeight','bold');
set(groot,'defaultTextFontWeight','bold');
set(groot,'defaultAxesLineWidth',0.9);
set(groot,'defaultAxesTickLabelInterpreter','none');
set(groot,'defaultLegendInterpreter','none');

%% 2. 自动查找省级Excel
folders = dir(inputDir);
folders = folders([folders.isdir]);
folders = folders(~ismember({folders.name},{'.','..'}));

suffix = '_时空统计面板.xlsx';

files = {};
provinceCodes = {};

for i = 1:numel(folders)
    folderPath = fullfile(inputDir,folders(i).name);

    candidates = dir(fullfile(folderPath,['*',suffix]));

    if ~isempty(candidates)
        candidates = candidates( ...
            ~startsWith({candidates.name},'~$'));
    end

    if numel(candidates)>1
        error('该目录存在多份统计表，请先明确输入：%s',folderPath);
    end

    if numel(candidates)==1
        name = candidates(1).name;

        files{end+1,1} = fullfile(folderPath,name); %#ok<SAGROW>
        provinceCodes{end+1,1} = ...
            name(1:end-numel(suffix)); %#ok<SAGROW>
    end
end

nProvince = numel(files);

if nProvince~=expectedProvinceCount
    error('找到%d份省级表，预期34份，请先检查输入完整性。',nProvince);
end

if numel(unique(upper(string(provinceCodes))))~=nProvince
    error('存在重复省份代码，请检查输入。');
end

[provinceCodes,order] = sort(provinceCodes);
files = files(order);
provinceNames = string(provinceCodes(:));

fprintf('读取%d份省级统计表。\n',nProvince);
fprintf('省份代码：%s\n\n',strjoin(provinceCodes,', '));

%% 3. 读取年度面积
nYear = numel(years);
A = nan(nProvince,nYear);

for p = 1:nProvince
    cells = readcell(files{p},'Sheet','逐年演变趋势');

    yy = getNumericColumn(cells,'年份');
    aa = getNumericColumn(cells,'总面积_平方公里');

    if numel(yy)~=nYear || numel(aa)~=nYear || ...
            numel(unique(yy))~=nYear
        error('%s：年份数量错误、重复或字段长度不一致。',...
            provinceCodes{p});
    end

    [tf,loc] = ismember(years,yy);

    if ~all(tf)
        error('%s：缺少2017—2024中的某些年份。',provinceCodes{p});
    end

    A(p,:) = aa(loc)';

    if any(~isfinite(A(p,:))) || any(A(p,:)<0)
        error('%s：面积存在缺失、非法数值或负数。',provinceCodes{p});
    end

    fprintf('[%02d/%02d] %s 读取成功。\n',...
        p,nProvince,provinceCodes{p});
end

%% 4. 计算省级与全国年度变化
% 使用年度面积差，独立于Excel中原有Net字段。
delta = diff(A,1,2);

previousArea = A(:,1:end-1);
currentArea = A(:,2:end);

rate = 100*safeDivide(delta,previousArea);

% 上一年为0、当年大于0：百分比未定义，单独标记。
zeroBaseIncrease = previousArea==0 & currentArea>0;

% 每省年度增加/减少量，均用正数表达。
increase = max(delta,0);
decrease = max(-delta,0);

nationalArea = sum(A,1);
nationalNet = sum(delta,1);

% 注意：
% 这里是"省级净增加量/净减少量之和"，
% 不是逐像元Gain/Loss。
totalProvIncrease = sum(increase,1);
totalProvDecrease = sum(decrease,1);

% 下降省份对全国省级总减少量的贡献。
declineShare = 100*safeDivide(decrease,totalProvDecrease);

% 增长省份对全国省级总增加量的贡献。
increaseShare = 100*safeDivide(increase,totalProvIncrease);

% 移除某一个省份变化后，其余33省的净变化。
% 仅用于贡献诊断，不能据此删除省份或修正全国结果。
netExcludingProvince = nationalNet-delta;

% 全国本来下降，排除该省变化后其余省份不再下降。
canReverseDecline = repmat(nationalNet<0,nProvince,1) & ...
    delta<0 & netExcludingProvince>=0;

%% 5. 标记需要优先排查的记录
largeDecline = delta<=-absoluteThreshold & ...
    rate<=-relativeThreshold;

largeIncrease = delta>=absoluteThreshold & ...
    rate>=relativeThreshold;

largeContributor = decrease>=absoluteThreshold & ...
    declineShare>=declineShareThreshold;

flag = largeDecline | largeIncrease | ...
    largeContributor | canReverseDecline | ...
    (zeroBaseIncrease & delta>=absoluteThreshold);

reason = strings(size(delta));

for p = 1:nProvince
    for t = 1:numel(changeYears)
        parts = strings(0,1);

        if largeDecline(p,t)
            parts(end+1) = "大幅下降";
        end

        if largeIncrease(p,t)
            parts(end+1) = "大幅增加";
        end

        if largeContributor(p,t)
            parts(end+1) = "全国总减少量的主要贡献者";
        end

        if canReverseDecline(p,t)
            parts(end+1) = "其余33省合计不下降";
        end

        if zeroBaseIncrease(p,t)
            parts(end+1) = "上一年面积为0，增长率未定义";
        end

        if ~isempty(parts)
            reason(p,t) = strjoin(parts,'；');
        end
    end
end

%% 6. 构建省份—年份长表
[provinceIndex,timeIndex] = ndgrid(1:nProvince,1:numel(changeYears));

provinceColumn = provinceNames(provinceIndex(:));
yearColumn = reshape(changeYears(timeIndex(:)),[],1);

nationalNetMatrix = repmat(nationalNet,nProvince,1);

annualTable = table( ...
    provinceColumn,yearColumn, ...
    previousArea(:),currentArea(:),delta(:),rate(:), ...
    decrease(:),declineShare(:),increaseShare(:), ...
    nationalNetMatrix(:),netExcludingProvince(:), ...
    canReverseDecline(:),flag(:),reason(:), ...
    'VariableNames',{ ...
    'Province','Year','PreviousArea_km2','CurrentArea_km2', ...
    'NetChange_km2','ChangeRate_pct','DecreaseMagnitude_km2', ...
    'ShareOfProvincialDecreases_pct', ...
    'ShareOfProvincialIncreases_pct', ...
    'NationalNetChange_km2','NetOfOther33Provinces_km2', ...
    'Other33NonDeclining','PriorityFlag','Reason'});

priorityTable = annualTable(annualTable.PriorityFlag,:);

% 优先显示全国下降年份中的减少记录，再按减少面积排序。
priorityTable.NationalDeclineRecord = ...
    priorityTable.NationalNetChange_km2<0 & ...
    priorityTable.NetChange_km2<0;

priorityTable = sortrows(priorityTable,...
    {'NationalDeclineRecord','DecreaseMagnitude_km2'},...
    {'descend','descend'});

%% 7. 全国下降年份：逐年定位累计80%的贡献省份
declineTimeIndex = find(nationalNet<0);
contributorTables = {};

for k = 1:numel(declineTimeIndex)
    t = declineTimeIndex(k);

    idx = find(decrease(:,t)>0);
    [~,s] = sort(decrease(idx,t),'descend');
    idx = idx(s);

    shares = declineShare(idx,t);
    cumulativeShare = cumsum(shares);

    % 保留跨过80%阈值的最后一个省份。
    lastMain = find(cumulativeShare>=cumulativeTarget,1,'first');
    if isempty(lastMain)
        lastMain = numel(idx);
    end

    mainFlag = false(numel(idx),1);
    mainFlag(1:lastMain)=true;

    T = table( ...
        repmat(changeYears(t),numel(idx),1), ...
        (1:numel(idx))',provinceNames(idx), ...
        previousArea(idx,t),currentArea(idx,t), ...
        delta(idx,t),rate(idx,t),shares,cumulativeShare, ...
        mainFlag,netExcludingProvince(idx,t), ...
        'VariableNames',{ ...
        'Year','Rank','Province','PreviousArea_km2', ...
        'CurrentArea_km2','NetChange_km2','ChangeRate_pct', ...
        'DeclineContribution_pct','CumulativeContribution_pct', ...
        'WithinMain80Percent','NetOfOther33Provinces_km2'});

    contributorTables{end+1,1}=T; %#ok<SAGROW>

    fprintf('\n====================================================\n');
    fprintf('%d年全国净变化：%.3f km²\n',...
        changeYears(t),nationalNet(t));
    fprintf('增长省份净增加量之和：%.3f km²\n',totalProvIncrease(t));
    fprintf('下降省份净减少量之和：%.3f km²\n',totalProvDecrease(t));
    fprintf('累计贡献达到%.0f%%的主要下降省份：\n',cumulativeTarget);

    disp(T(T.WithinMain80Percent,{ ...
        'Province','NetChange_km2','ChangeRate_pct', ...
        'DeclineContribution_pct','CumulativeContribution_pct'}));
end

%% 8. 省份总体排查优先级
% 累计省级净减少量可能重复涉及同一空间位置，
% 这里仅用于比较省份年度面积波动。
cumDecrease = sum(decrease,2);
cumIncrease = sum(increase,2);

% 只统计全国下降年份中各省的净减少量。
if isempty(declineTimeIndex)
    decreaseDuringNationalDeclines = zeros(nProvince,1);
else
    decreaseDuringNationalDeclines = ...
        sum(decrease(:,declineTimeIndex),2);
end

provinceSummary = table( ...
    provinceNames,A(:,1),A(:,end), ...
    A(:,end)-A(:,1),cumIncrease,cumDecrease, ...
    decreaseDuringNationalDeclines, ...
    sum(delta<0,2),sum(flag,2), ...
    'VariableNames',{ ...
    'Province','Area2017_km2','Area2024_km2','EndpointNet_km2', ...
    'SumPositiveAnnualNet_km2','SumNegativeAnnualNetMagnitude_km2', ...
    'DecreaseDuringNationalDeclineYears_km2', ...
    'NumberOfDecliningYears','NumberOfPriorityRecords'});

provinceSummary = sortrows(provinceSummary,...
    'DecreaseDuringNationalDeclineYears_km2','descend');

%% 9. 全国汇总表
nationalTable = table( ...
    changeYears',nationalArea(1:end-1)',nationalArea(2:end)', ...
    nationalNet', ...
    100*safeDivide(nationalNet',nationalArea(1:end-1)'), ...
    totalProvIncrease',totalProvDecrease', ...
    sum(delta>0,1)',sum(delta<0,1)', ...
    'VariableNames',{ ...
    'Year','PreviousArea_km2','CurrentArea_km2', ...
    'NationalNetChange_km2','NationalChangeRate_pct', ...
    'SumPositiveProvincialNet_km2', ...
    'SumNegativeProvincialNetMagnitude_km2', ...
    'IncreasingProvinceCount','DecreasingProvinceCount'});

%% 10. 输出Excel
% 使用带时间戳的文件名，避免覆盖以前的诊断结果。
stamp = datestr(now,'yyyymmdd_HHMMSS');

excelFile = fullfile(outDir,...
    ['Province_Trend_Diagnosis_',stamp,'.xlsx']);

writetable(nationalTable,excelFile,'Sheet','National_Summary');
writetable(annualTable,excelFile,'Sheet','Province_Annual');
writetable(priorityTable,excelFile,'Sheet','Priority_Records');
writetable(provinceSummary,excelFile,'Sheet','Province_Priority');

if ~isempty(contributorTables)
    allContributors = vertcat(contributorTables{:});
    writetable(allContributors,excelFile,...
        'Sheet','National_Decline_Contributors');
end

areaTable = array2table(A,...
    'VariableNames',arrayfun(@(y)sprintf('Area%d_km2',y),...
    years,'UniformOutput',false));

areaTable = addvars(areaTable,provinceNames,...
    'Before',1,'NewVariableNames','Province');

writetable(areaTable,excelFile,'Sheet','Annual_Areas');

inputTable = table(provinceNames,string(files),...
    'VariableNames',{'Province','SourceFile'});
writetable(inputTable,excelFile,'Sheet','Input_Files');

%% 11. 图1：省级年度净变化热力图
% 按"全国下降年份的累计减少贡献"排序。
[~,plotOrder] = sort(decreaseDuringNationalDeclines,'descend');

f1 = figure('Color','w','Units','centimeters',...
    'Position',[2 2 23 25]);

ax = axes(f1,'Position',[0.13 0.10 0.72 0.82]);

imagesc(ax,1:numel(changeYears),1:nProvince,delta(plotOrder,:));
colormap(ax,blueWhiteRed(256));

colorLimit = max(abs(delta(:)));
if colorLimit==0
    colorLimit=1;
end
caxis(ax,[-colorLimit,colorLimit]);

set(ax,'XTick',1:numel(changeYears),...
    'XTickLabel',changeYears,...
    'YTick',1:nProvince,...
    'YTickLabel',provinceCodes(plotOrder),...
    'YDir','reverse','TickLength',[0 0]);

xlabel(ax,'Year');
ylabel(ax,'Province');
title(ax,'Provincial annual net area change');

cb = colorbar(ax);
cb.Label.String = 'Net area change (km^2)';

hold(ax,'on');

% 黑色小圆圈仅标记达到排查阈值的记录。
[rowFlag,colFlag] = find(flag(plotOrder,:));
plot(ax,colFlag,rowFlag,'ko',...
    'MarkerSize',5,'LineWidth',0.8);

annotation(f1,'textbox',[0.10 0.015 0.80 0.045],...
    'String','Circles indicate records flagged for inspection.',...
    'EdgeColor','none','HorizontalAlignment','center',...
    'FontName',fontName,'FontSize',10);

savePNG(f1,fullfile(outDir,...
    '01_Provincial_Net_Change_600dpi.png'),dpi);

%% 12. 图2：全国下降年份的主要贡献省份
if ~isempty(declineTimeIndex)

    nPanel = numel(declineTimeIndex);
    nCol = min(2,nPanel);
    nRow = ceil(nPanel/nCol);

    f2 = figure('Color','w','Units','centimeters',...
        'Position',[2 2 28 9*nRow]);

    tiledlayout(nRow,nCol,...
        'TileSpacing','compact','Padding','compact');

    for k = 1:nPanel
        t = declineTimeIndex(k);

        idx = find(decrease(:,t)>0);
        [~,s] = sort(decrease(idx,t),'descend');
        idx = idx(s);

        nShow = min(10,numel(idx));
        selected = idx(1:nShow);

        values = decrease(selected,t);
        labels = provinceNames(selected);

        % 其余下降省份合并，确保柱状图覆盖总减少量。
        if numel(idx)>nShow
            values(end+1,1) = sum(decrease(idx(nShow+1:end),t));
            labels(end+1,1) = "Others";
        end

        ax = nexttile;
        barh(ax,values,'FaceColor',[0.80 0.30 0.28],...
            'EdgeColor','none');

        set(ax,'YTick',1:numel(values),...
            'YTickLabel',cellstr(labels),...
            'YDir','reverse');

        xlabel(ax,'Provincial net decrease (km^2)');
        title(ax,sprintf('%d: national net change = %.1f km^2',...
            changeYears(t),nationalNet(t)));

        grid(ax,'on');
        ax.GridAlpha=0.15;
        ax.Box='off';
    end

    savePNG(f2,fullfile(outDir,...
        '02_Decline_Contributors_600dpi.png'),dpi);
end

%% 13. 命令行显示优先排查结果
fprintf('\n====================================================\n');
fprintf('全国年度变化：\n');
disp(nationalTable);

fprintf('\n优先排查省份：\n');
disp(provinceSummary(1:min(10,height(provinceSummary)),:));

fprintf('\n优先排查记录：\n');
disp(priorityTable(1:min(20,height(priorityTable)),{ ...
    'Province','Year','NetChange_km2','ChangeRate_pct', ...
    'ShareOfProvincialDecreases_pct','Reason'}));

fprintf('\n输出目录：\n%s\n',outDir);
fprintf('诊断Excel：\n%s\n',excelFile);

%% ======================= 局部函数 =======================

function v = getNumericColumn(C,header)
    headers = strtrim(string(C(1,:)));
    idx = find(headers==string(header));

    if numel(idx)~=1
        error('找不到唯一字段：%s',header);
    end

    raw = C(2:end,idx);
    v = nan(numel(raw),1);
    occupied = false(numel(raw),1);

    for k=1:numel(raw)
        x=raw{k};

        if isempty(x)
            continue;
        end

        if isnumeric(x) && isscalar(x)
            if isnan(x)
                continue;
            end
            occupied(k)=true;
            v(k)=double(x);
        else
            s=strtrim(string(x));
            if isscalar(s) && ~ismissing(s) && strlength(s)>0
                occupied(k)=true;
                v(k)=str2double(s);
            end
        end
    end

    last=find(occupied,1,'last');

    if isempty(last)
        error('字段没有数值：%s',header);
    end

    v=v(1:last);

    if any(~isfinite(v))
        error('字段含缺失或非法数值：%s',header);
    end
end

function z = safeDivide(a,b)
    z=a./b;
    z(b==0 | ~isfinite(b))=NaN;
end

function map = blueWhiteRed(n)
% 负变化为蓝色，正变化为红色。
    map=interp1([0 0.5 1],...
        [0.15 0.40 0.70;1 1 1;0.80 0.22 0.20],...
        linspace(0,1,n));
end

function savePNG(fig,file,dpi)
    drawnow;
    set(fig,'PaperPositionMode','auto','InvertHardcopy','off');
    print(fig,file,'-dpng',sprintf('-r%d',dpi));
end