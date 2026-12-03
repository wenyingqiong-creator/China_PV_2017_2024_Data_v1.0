function PV_Centroid_Joint_Analysis_Top4
% 全国光伏：重心迁移 + 典型省份联合分析
% MATLAB R2020a
%
% 输入：各省 *_时空统计面板.xlsx
%   Sheet：逐年演变趋势
%   Sheet：重心偏移轨迹
%
% 输出：
%   Fig06：全国中心轨迹、年度移动距离、全国面积
%   Fig07：按最低年度保留率排序的前四省联合图，4行×4列。
%   Supplement：所有省份的四联图
%   CSV：年度面板、迁移指标、全省指标、候选排名、入选结果及来源清单。
% 当前新版输入预期顺序：XJ、ZJ、AH、HeB。每次从实际输入重算排名。
%
% 默认全国中心：
%   省级中心经统一等积投影后，按省级面积汇总。
%   属于近似值，不自动升级为严格像元面积加权重心。
%
% 不依赖 Mapping Toolbox。
% 距离采用半径6371.0088 km球面的大圆距离。

clc;

%% ================= 1. 用户配置 =================
cfg.root = 'F:\minexperiment\output\扩张和收缩分析';
cfg.years = (2017:2024)';
cfg.expectedProvinceCount = 34;

cfg.trendSheet = '逐年演变趋势';
cfg.centerSheet = '重心偏移轨迹';

% 默认读取各省子目录中的同名统计面板。只有新疆新版另存时才填写。
% 填写后，新疆的两个工作表都从该文件读取，并记录于 Source_Files.csv。
cfg.xinjiangWorkbook = '';

% 自动识别失败时，在此指定列号。
% 0表示自动识别。列号按Excel中的真实列顺序填写。
cfg.trendCols = [0 0 0 0]; % [年份 总面积 Gain Loss]
cfg.centerCols = [1 2 3];  % [年份 经度 纬度]

% 默认中心表中的X/Y必须确实表示经度/纬度。
% 若X/Y为米制投影坐标，应先转换成经纬度，不能直接使用。
cfg.coordinateType = 'lonlat';

% 可选：使用已有的全国年度中心文件替代省级汇总近似值。
% CSV须有：Year,Lon,Lat；必须覆盖2017—2024。
% 该文件本身的计算口径由使用者保证。
cfg.nationalCenterCSV = '';

% 沿用补充材料的固定门槛。面积单位为 km²。
cfg.selectionAreaCutoff_km2 = 16.9589;
cfg.selectedProvinceCount = 4;

cfg.exportAllProvinces = true;
cfg.font = 'Arial';
cfg.fontSize = 7;
cfg.dpi = 600;

% Lambert方位等积投影的中心。
% 统一用于全国与省级轨迹展示。
cfg.lon0 = 105;
cfg.lat0 = 35;
cfg.R = 6371.0088; % km

% 面积守恒容差：绝对容差+相对容差。
cfg.absTol = 1e-6;
cfg.relTol = 1e-7;

% 配色
C.gain = [0 114 178]/255;
C.loss = [213 94 0]/255;
C.area = [55 60 67]/255;
C.year = [ ...
    198 219 239
    158 202 225
    107 174 214
     66 146 198
     33 113 181
      8  81 156
      8  64 129
      8  48 107]/255;

assert(isfolder(cfg.root),'输入目录不存在：%s',cfg.root);
assert(strcmpi(cfg.coordinateType,'lonlat'), ...
    '本版中心输入须为经纬度；请先转换投影坐标。');

stamp = datestr(now,'yyyymmdd_HHMMSS');
out = fullfile(cfg.root,['Analysis06_07_Top4_' stamp]);
if isfolder(out)
    error('输出目录已存在，请稍后重新运行。');
end
mkdir(out);
mkdir(fullfile(out,'Supplement'));

fprintf('输出目录：%s\n',out);

%% ================= 2. 查找省级文件 =================
folders = dir(cfg.root);
files = strings(0,1);
provinces = strings(0,1);

for i = 1:numel(folders)
    if ~folders(i).isdir || startsWith(folders(i).name,'.')
        continue;
    end

    p = string(folders(i).name);
    fn = fullfile(cfg.root,char(p), ...
        [char(p) '_时空统计面板.xlsx']);

    if strcmpi(p,'XJ') && ~isempty(cfg.xinjiangWorkbook)
        fn = cfg.xinjiangWorkbook;
        assert(isfile(fn),'找不到指定的新疆新版统计面板：%s',fn);
    end

    if isfile(fn)
        files(end+1,1) = string(fn); %#ok<AGROW>
        provinces(end+1,1) = p; %#ok<AGROW>
    end
end

[provinces,ix] = sort(provinces);
files = files(ix);

assert(~isempty(files), ...
    '未找到省级统计文件，请检查cfg.root及目录结构。');

assert(numel(files)==cfg.expectedProvinceCount, ...
    ['找到%d个省级文件，预期%d个。为避免全国统计范围变化，' ...
     '本次停止。若研究范围不同，请显式修改expectedProvinceCount。'], ...
    numel(files),cfg.expectedProvinceCount);

xj = find(strcmpi(provinces,'XJ'));
assert(isscalar(xj),'需要且只应存在一个新疆（XJ）统计面板。');
xjInfo = dir(char(files(xj)));
fprintf('新疆统计面板：%s\n文件修改时间：%s\n', ...
    char(files(xj)),xjInfo.date);

np = numel(files);
nt = numel(cfg.years);

A = nan(np,nt);
G = nan(np,nt);
L = nan(np,nt);
Lon = nan(np,nt);
Lat = nan(np,nt);

%% ================= 3. 读取与核验 =================
for p = 1:np
    fprintf('[%d/%d] %s\n',p,np,char(provinces(p)));

    [~,sheets] = xlsfinfo(char(files(p)));
    assert(any(strcmp(sheets,cfg.trendSheet)), ...
        '%s缺少工作表：%s',char(files(p)),cfg.trendSheet);
    assert(any(strcmp(sheets,cfg.centerSheet)), ...
        '%s缺少工作表：%s',char(files(p)),cfg.centerSheet);

    trend = readNumericSheet(char(files(p)),cfg.trendSheet, ...
        cfg.trendCols, ...
        {{'年份','year'}, ...
         {'总面积','光伏面积','totalarea','area_km2','area'}, ...
         {'新增面积','扩张面积','gain'}, ...
         {'消失面积','收缩面积','loss'}},cfg.years);

    center = readNumericSheet(char(files(p)),cfg.centerSheet, ...
        cfg.centerCols, ...
        {{'年份','year'}, ...
         {'重心经度','中心经度','经度','longitude','centroidlon', ...
          'centerlon','lon','重心x','中心x','x'}, ...
         {'重心纬度','中心纬度','纬度','latitude','centroidlat', ...
          'centerlat','lat','重心y','中心y','y'}},cfg.years);

    A(p,:) = trend(:,2)';
    G(p,:) = trend(:,3)';
    L(p,:) = trend(:,4)';
    Lon(p,:) = center(:,2)';
    Lat(p,:) = center(:,3)';

    assert(all(isfinite(A(p,:))) && all(A(p,:)>=0), ...
        '%s总面积存在缺失、无穷值或负值。',char(provinces(p)));

    assert(all(isfinite(G(p,2:end))) && all(G(p,2:end)>=0), ...
        '%s的2018—2024 Gain存在缺失或负值。',char(provinces(p)));
    assert(all(isfinite(L(p,2:end))) && all(L(p,2:end)>=0), ...
        '%s的2018—2024 Loss存在缺失或负值。',char(provinces(p)));

    % 2017没有前一个年度，转换指标统一设为NaN。
    G(p,1) = NaN;
    L(p,1) = NaN;

    tol = cfg.absTol + cfg.relTol*max(1,max(A(p,:)));

    balance = diff(A(p,:)) - (G(p,2:end)-L(p,2:end));
    assert(all(abs(balance)<=tol), ...
        '%s面积守恒失败，请检查统计范围、单位和年份对应。', ...
        char(provinces(p)));

    P1 = A(p,1:end-1)-L(p,2:end);
    P2 = A(p,2:end)-G(p,2:end);

    assert(all(abs(P1-P2)<=tol) && all(P1>=-tol) && all(P2>=-tol), ...
        '%s持续面积核验失败。',char(provinces(p)));

    % 面积为0时中心未定义；非零面积必须有有效经纬度。
    positive = A(p,:)>0;
    validXY = isfinite(Lon(p,:)) & isfinite(Lat(p,:)) & ...
        Lon(p,:)>=-180 & Lon(p,:)<=180 & ...
        Lat(p,:)>=-90 & Lat(p,:)<=90;

    assert(all(validXY(positive)), ...
        '%s非零面积年份缺少有效经纬度；请检查坐标列和坐标系。', ...
        char(provinces(p)));

    Lon(p,~positive) = NaN;
    Lat(p,~positive) = NaN;
end

% 全国统计必须保持同一组省份。
sourceTable = table(provinces,files, ...
    'VariableNames',{'Province','SourceFile'});
writetable(sourceTable,fullfile(out,'Source_Files.csv'));

%% ================= 4. 面积与转换指标 =================
P = nan(np,nt);
P(:,2:end) = max(0,A(:,1:end-1)-L(:,2:end));

retain = nan(np,nt);
turnover = nan(np,nt);

retain(:,2:end) = safeDivide(P(:,2:end),A(:,1:end-1));
turnover(:,2:end) = safeDivide( ...
    G(:,2:end)+L(:,2:end),A(:,1:end-1)+A(:,2:end));

assert(all(retain(isfinite(retain))<=1+1e-6), ...
    '保留率超过1，请检查输入。');
assert(all(turnover(isfinite(turnover))<=1+1e-6), ...
    '周转率超过1，请检查输入。');

%% ================= 5. 坐标投影与距离 =================
[X,Y] = laeaForward(Lon,Lat,cfg);

step = nan(np,nt);
step(:,2:end) = greatCircle( ...
    Lon(:,1:end-1),Lat(:,1:end-1), ...
    Lon(:,2:end),Lat(:,2:end),cfg.R);

endpoint = greatCircle( ...
    Lon(:,1),Lat(:,1),Lon(:,end),Lat(:,end),cfg.R);

pathLength = nan(np,1);
completeTrajectory = all(isfinite(Lon) & isfinite(Lat),2);
pathLength(completeTrajectory) = ...
    sum(step(completeTrajectory,2:end),2);

%% ================= 6. 全国中心 =================
nationalA = sum(A,1);
nationalG = sum(G(:,2:end),1);
nationalL = sum(L(:,2:end),1);

assert(all(nationalA>0),'存在全国总面积为0的年份。');
if ~isempty(cfg.nationalCenterCSV)
    warning('当前使用外部全国中心 CSV，请确认该 CSV 已基于新版新疆数据重算。');
end

if isempty(cfg.nationalCenterCSV)
    nx = nan(1,nt);
    ny = nan(1,nt);

    for t = 1:nt
        use = A(:,t)>0;

        % 非零面积省份中心此前已经强制核验。
        nx(t) = sum(A(use,t).*X(use,t))/nationalA(t);
        ny(t) = sum(A(use,t).*Y(use,t))/nationalA(t);
    end

    [nlon,nlat] = laeaInverse(nx,ny,cfg);
    nationalMethod = ...
        "Approximate aggregation of provincial centers";

    warning(['全国中心为省级中心汇总近似值；' ...
        '不能视为重新计算的像元面积加权重心。']);
else
    Tn = readtable(cfg.nationalCenterCSV);
    required = {'Year','Lon','Lat'};
    assert(all(ismember(required,Tn.Properties.VariableNames)), ...
        '全国中心CSV必须包含Year、Lon、Lat。');

    assert(numel(unique(Tn.Year))==height(Tn), ...
        '全国中心CSV含重复年份。');

    [tf,loc] = ismember(cfg.years,Tn.Year);
    assert(all(tf),'全国中心CSV未覆盖全部研究年份。');

    nlon = Tn.Lon(loc)';
    nlat = Tn.Lat(loc)';

    assert(all(isfinite(nlon)) && all(isfinite(nlat)) && ...
        all(abs(nlon)<=180) && all(abs(nlat)<=90), ...
        '全国中心CSV存在无效经纬度。');

    [nx,ny] = laeaForward(nlon,nlat,cfg);
    nationalMethod = "User-supplied national centers";
end

nationalStep = [NaN greatCircle( ...
    nlon(1:end-1),nlat(1:end-1), ...
    nlon(2:end),nlat(2:end),cfg.R)];

nationalEndpoint = greatCircle( ...
    nlon(1),nlat(1),nlon(end),nlat(end),cfg.R);
nationalPath = sum(nationalStep(2:end));

%% ================= 7. 导出年度面板 =================
provinceColumn = repelem(provinces,nt);
yearColumn = repmat(cfg.years,np,1);

panel = table(provinceColumn,yearColumn, ...
    reshape(A',[],1),reshape(G',[],1),reshape(L',[],1), ...
    reshape(P',[],1),reshape(retain',[],1), ...
    reshape(turnover',[],1), ...
    reshape(Lon',[],1),reshape(Lat',[],1), ...
    reshape(X',[],1),reshape(Y',[],1),reshape(step',[],1), ...
    'VariableNames',{'Province','Year','Area_km2', ...
    'Gain_km2','Loss_km2','Persistent_km2', ...
    'Retention','Turnover','Lon','Lat', ...
    'LAEA_X_km','LAEA_Y_km','Step_km'});

writetable(panel,fullfile(out,'Province_Annual_Joint_Panel.csv'));

national = table(cfg.years,nationalA', ...
    [NaN nationalG]',[NaN nationalL]', ...
    nlon',nlat',nx',ny',nationalStep', ...
    repmat(nationalMethod,nt,1), ...
    'VariableNames',{'Year','Area_km2','Gain_km2','Loss_km2', ...
    'Lon','Lat','LAEA_X_km','LAEA_Y_km','Step_km','CenterMethod'});

writetable(national,fullfile(out,'National_Centroid_Annual.csv'));

summaryNational = table(nationalEndpoint,nationalPath, ...
    "Spherical great-circle distance",nationalMethod, ...
    'VariableNames',{'EndpointDistance_km','PathLength_km', ...
    'DistanceMethod','CenterMethod'});
writetable(summaryNational,fullfile(out,'National_Centroid_Summary.csv'));

%% ================= 8. 典型省份筛选指标 =================
sumG = sum(G(:,2:end),2);
sumL = sum(L(:,2:end),2);
transition = G(:,2:end)+L(:,2:end);
sumTransition = sum(transition,2);

% 跨间隔按前期面积加权的保留率。
weightedRetain = safeDivide( ...
    sum(P(:,2:end),2),sum(A(:,1:end-1),2));

% 跨间隔按两期面积和加权的周转率。
weightedTurn = safeDivide(sumTransition, ...
    sum(A(:,1:end-1)+A(:,2:end),2));

% 年度转换面积集中度：q_t = (G_t+L_t)/累计转换面积。
% 七个间隔均匀分配时为1/7，集中在一个间隔时为1。
q = safeDivide(transition,sumTransition);
concentration = sum(q.^2,2);

netChange = A(:,end)-A(:,1);
nondecreasing = all(diff(A,1,2)>= ...
    -(cfg.absTol+cfg.relTol*max(A,[],2)),2);

metrics = table(provinces,sumG,sumL,netChange, ...
    weightedRetain,weightedTurn,concentration, ...
    pathLength,endpoint,nondecreasing, ...
    'VariableNames',{'Province','CumulativeGain_km2', ...
    'CumulativeLoss_km2','EndpointNetChange_km2', ...
    'WeightedRetention','WeightedTurnover', ...
    'TemporalConcentration','PathLength_km', ...
    'EndpointDistance_km','NondecreasingArea'});

% 排名使用未舍入的数值。2017为基准年，不纳入保留率和周转率。
medianArea = median(A,2);
annualRetention = retain(:,2:end);
annualTurnover = turnover(:,2:end);
validRatios = all(isfinite(annualRetention) & isfinite(annualTurnover),2);
minRetention = nan(np,1);
maxTurnover = nan(np,1);
minRetention(validRatios) = min(annualRetention(validRatios,:),[],2);
maxTurnover(validRatios) = max(annualTurnover(validRatios,:),[],2);

completeRecords = all(isfinite(A),2) & ...
    all(isfinite(G(:,2:end)) & isfinite(L(:,2:end)),2);
eligible = completeRecords & validRatios & completeTrajectory & ...
    all(isfinite(X) & isfinite(Y),2) & isfinite(pathLength) & ...
    netChange>0 & medianArea>=cfg.selectionAreaCutoff_km2;

candidateIndex = find(eligible);
ranking = table(candidateIndex,provinces(candidateIndex), ...
    minRetention(candidateIndex),maxTurnover(candidateIndex), ...
    medianArea(candidateIndex), ...
    'VariableNames',{'OriginalIndex','Province','MinimumAnnualRetention', ...
    'MaximumAnnualTurnover','MedianAnnualArea_km2'});
ranking = sortrows(ranking, ...
    {'MinimumAnnualRetention','MaximumAnnualTurnover','MedianAnnualArea_km2','Province'}, ...
    {'descend','ascend','descend','ascend'});
ranking.SelectionRank = (1:height(ranking))';
ranking.MinimumAnnualRetention_pct = 100*ranking.MinimumAnnualRetention;
ranking.MaximumAnnualTurnover_pct = 100*ranking.MaximumAnnualTurnover;
ranking.Selected = ranking.SelectionRank<=cfg.selectedProvinceCount;
writetable(ranking,fullfile(out,'Province_Candidate_Ranking.csv'));

metrics.MedianAnnualArea_km2 = medianArea;
metrics.MinimumAnnualRetention = minRetention;
metrics.MaximumAnnualTurnover = maxTurnover;
metrics.AreaSizeCutoff_km2 = repmat(cfg.selectionAreaCutoff_km2,np,1);
metrics.EligibleForSelection = eligible;
metrics.CandidateRank = nan(np,1);
metrics.CandidateRank(ranking.OriginalIndex) = ranking.SelectionRank;
metrics.Selected = false(np,1);
metrics.Selected(ranking.OriginalIndex(ranking.Selected)) = true;
writetable(metrics,fullfile(out,'Province_Selection_Metrics.csv'));

assert(height(ranking)>=cfg.selectedProvinceCount, ...
    '符合条件的省份只有 %d 个，无法选出 %d 个。请核对输入统计表。', ...
    height(ranking),cfg.selectedProvinceCount);
chosen = ranking(ranking.Selected,:);
selected = chosen.OriginalIndex;
roles = repmat("Ranked by minimum annual retention",numel(selected),1);

selection = table(chosen.Province,roles,chosen.SelectionRank, ...
    chosen.MedianAnnualArea_km2,chosen.MinimumAnnualRetention, ...
    chosen.MaximumAnnualTurnover,chosen.MinimumAnnualRetention_pct, ...
    chosen.MaximumAnnualTurnover_pct, ...
    'VariableNames',{'Province','SelectionRule','SelectionRank', ...
    'MedianAnnualArea_km2','MinimumAnnualRetention','MaximumAnnualTurnover', ...
    'MinimumAnnualRetention_pct','MaximumAnnualTurnover_pct'});
writetable(selection,fullfile(out,'Selected_Provinces.csv'));

% panel 按省份分组、年份升序保存。按入选名次提取每省完整年度记录。
panelRows = (selected-1)*nt + (1:nt);
selectedAnnual = panel(reshape(panelRows.',[],1),:);
selectedAnnual.SelectionRank = repelem(chosen.SelectionRank,nt);
writetable(selectedAnnual,fullfile(out,'Selected_Provinces_Annual.csv'));

fprintf('\n候选省份：%d 个，面积中位数门槛：%.4f km²\n', ...
    height(ranking),cfg.selectionAreaCutoff_km2);
fprintf('排名  省份代码   面积中位数(km²)   最低保留率   最高周转率\n');
for r = 1:height(selection)
    fprintf('%2d    %-10s %10.2f       %6.2f%%      %6.2f%%\n', ...
        selection.SelectionRank(r),char(selection.Province(r)), ...
        selection.MedianAnnualArea_km2(r), ...
        selection.MinimumAnnualRetention_pct(r), ...
        selection.MaximumAnnualTurnover_pct(r));
end

%% ================= 9. 全国三联图 =================
f = newFigure(18,6.5);
% 固定三个主绘图区的位置。标签用画布坐标定位。
left = [0.095 0.405 0.715];
plotBottom = 0.32;
plotWidth = 0.24;
plotHeight = 0.53;

axA = axes('Parent',f,'Units','normalized', ...
    'Position',[left(1) plotBottom plotWidth plotHeight]);
trajectory(axA,nx,ny,cfg.years,C,cfg,true);
xlabel(axA,'LAEA x (km)');
ylabel(axA,'LAEA y (km)');
title(axA,'National center trajectory','FontWeight','normal');
% 根据画布的实际宽高设定 x/y 范围，使等比例绘图框与另外两幅图对齐。
fitMapAxes(axA,nx,ny);
drawYearKey(f,left(1),plotWidth,cfg,C);

axB = axes('Parent',f,'Units','normalized', ...
    'Position',[left(2) plotBottom plotWidth plotHeight]);
b = bar(axB,cfg.years(2:end),nationalStep(2:end),0.66, ...
    'FaceColor','flat','EdgeColor','none');
b.CData = C.year(2:end,:);
styleAxes(axB,cfg);
xlim(axB,[cfg.years(2)-0.6 cfg.years(end)+0.6]);
xticks(axB,cfg.years(2:end));
xtickangle(axB,40);
xlabel(axB,'End year of interval');
ylabel(axB,'Center displacement (km)');
title(axB,'Annual displacement','FontWeight','normal');

axC = axes('Parent',f,'Units','normalized', ...
    'Position',[left(3) plotBottom plotWidth plotHeight]);
plot(axC,cfg.years,nationalA,'-o', ...
    'Color',C.area,'MarkerFaceColor',C.area, ...
    'LineWidth',1,'MarkerSize',3.5);
styleAxes(axC,cfg);
xlim(axC,[cfg.years(1)-0.35 cfg.years(end)+0.35]);
xticks(axC,cfg.years);
xtickangle(axC,40);
xlabel(axC,'Year');
ylabel(axC,'Mapped PV area (km^2)');
title(axC,'National mapped area','FontWeight','normal');

% 两个量值图使用零基线，并为最大值和标签预留顶端空间。
setZeroBasedLimits(axB,nationalStep(2:end));
setZeroBasedLimits(axC,nationalA);

letters = 'abc';
for j = 1:numel(letters)
    annotation(f,'textbox',[left(j)-0.065 0.905 0.035 0.065], ...
        'String',letters(j),'Units','normalized','LineStyle','none', ...
        'Margin',0,'VerticalAlignment','middle', ...
        'FontName',cfg.font,'FontSize',9,'FontWeight','bold');
end

exportFigure(f,fullfile(out,'Fig06_National_Centroid'),cfg);
close(f);

%% ================= 10. 典型省份综合图 =================
if ~isempty(selected)
    nr = numel(selected);
    f = newFigure(18,4.0*nr+0.7);
    tl = tiledlayout(f,nr,4, ...
        'TileSpacing','compact','Padding','compact');

    for r = 1:nr
        p = selected(r);
        drawProvinceRow(tl,p,provinces,A,G,L, ...
            retain,turnover,X,Y,cfg,C,(r-1)*4);
    end

    exportFigure(f,fullfile(out,'Fig07_Selected_Provinces'),cfg);
    close(f);
end

%% ================= 11. 全省补充图 =================
if cfg.exportAllProvinces
    for p = 1:np
        f = newFigure(18,5.2);
        tl = tiledlayout(f,1,4, ...
            'TileSpacing','compact','Padding','compact');

        drawProvinceRow(tl,p,provinces,A,G,L, ...
            retain,turnover,X,Y,cfg,C,0);

        name = ['Supplement_' char(provinces(p))];
        exportFigure(f,fullfile(out,'Supplement',name),cfg);
        close(f);
    end
end

%% ================= 12. 保存计算结果 =================
save(fullfile(out,'Analysis06_07_Data.mat'), ...
    'cfg','C','provinces','A','G','L','P', ...
    'retain','turnover','Lon','Lat','X','Y', ...
    'step','metrics','ranking','selection','selected','roles','national');

fprintf('\n全国首尾中心距离：%.3f km\n',nationalEndpoint);
fprintf('全国累计中心路径：%.3f km\n',nationalPath);
fprintf('全国中心口径：%s\n',char(nationalMethod));
fprintf('完成。结果位于：\n%s\n',out);

end

%% ============================================================
function D = readNumericSheet(file,sheet,manualCols,aliases,years)
% 搜索前10行中的表头；未明确识别时停止，不猜测列位置。

raw = readcell(file,'Sheet',sheet);
assert(~isempty(raw),'空工作表：%s | %s',file,sheet);

nc = size(raw,2);
nf = numel(aliases);
found = false;

for row = 1:min(10,size(raw,1))
    header = strings(1,nc);

    for j = 1:nc
        header(j) = normalizeHeader(raw{row,j});
    end

    cols = zeros(1,nf);
    valid = true;

    for k = 1:nf
        if manualCols(k)>0
            cols(k) = manualCols(k);
            if cols(k)>nc
                valid=false;
                break;
            end
            continue;
        end

        aa = strings(size(aliases{k}));
        for j = 1:numel(aa)
            aa(j)=normalizeHeader(aliases{k}{j});
        end

        % 优先完全匹配。
        hit = find(ismember(header,aa));

        % 其次匹配带单位或说明的表头。
        if isempty(hit)
            matched = false(1,nc);
            for j = 1:numel(aa)
                if strlength(aa(j))>1
                    matched = matched | contains(header,aa(j));
                end
            end
            hit=find(matched);
        end

        if numel(hit)~=1
            valid=false;
            break;
        end
        cols(k)=hit;
    end

    if valid && numel(unique(cols))==nf
        % 如果列号全部手动给定，用年份是否存在识别数据起点。
        body = raw(row+1:end,:);
        yy = numericColumn(body(:,cols(1)));

        if all(ismember(years,yy))
            found=true;
            break;
        end
    end
end

if ~found
    disp(raw(1:min(5,size(raw,1)),:));
    error(['无法唯一识别表头：%s | %s。\n' ...
        '请根据上面显示的列顺序，填写trendCols或centerCols。'], ...
        file,sheet);
end

D = nan(numel(years),nf);
for t = 1:numel(years)
    loc=find(yy==years(t));
    assert(numel(loc)==1, ...
        '%s | %s：年份%d缺失或重复。',file,sheet,years(t));

    for k = 1:nf
        D(t,k)=numericValue(body{loc,cols(k)});
    end
end
end

function s = normalizeHeader(v)
if isempty(v)
    s="";
    return;
end
try
    s=lower(strtrim(string(v)));
    if ismissing(s)
        s="";
    end
catch
    s="";
end
s=regexprep(s,'[\s_\-\(\)（）\[\]【】/\\²^]','');
end

function x = numericColumn(c)
x=nan(numel(c),1);
for i=1:numel(c)
    x(i)=numericValue(c{i});
end
end

function x = numericValue(v)
if isnumeric(v) && isscalar(v)
    x=double(v);
elseif isempty(v)
    x=NaN;
else
    try
        s=strtrim(string(v));
        s=replace(s,',','');
        % 允许"2017年"；不将百分数字符串混入面积。
        s=erase(s,'年');
        x=str2double(s);
        if ~isscalar(x)
            x=NaN;
        end
    catch
        x=NaN;
    end
end
end

function z = safeDivide(a,b)
% 兼容列向量分母对多列数组的隐式扩展。
z=a./b;
z(~isfinite(z))=NaN;
end

%% ================= 球面LAEA投影 =================
function [x,y] = laeaForward(lon,lat,cfg)
lam=deg2rad(lon);
phi=deg2rad(lat);
lam0=deg2rad(cfg.lon0);
phi0=deg2rad(cfg.lat0);

dl=lam-lam0;
den=1+sin(phi0).*sin(phi)+cos(phi0).*cos(phi).*cos(dl);
k=sqrt(2./den);

x=cfg.R.*k.*cos(phi).*sin(dl);
y=cfg.R.*k.*(cos(phi0).*sin(phi)- ...
    sin(phi0).*cos(phi).*cos(dl));

x(den<=0)=NaN;
y(den<=0)=NaN;
end

function [lon,lat] = laeaInverse(x,y,cfg)
rho=hypot(x,y);
c=2*asin(min(1,rho./(2*cfg.R)));
phi0=deg2rad(cfg.lat0);
lam0=deg2rad(cfg.lon0);

rr=rho;
rr(rr==0)=1;

v=cos(c).*sin(phi0)+ ...
    y.*sin(c).*cos(phi0)./rr;
phi=asin(max(-1,min(1,v)));

lam=lam0+atan2(x.*sin(c), ...
    rho.*cos(phi0).*cos(c)-y.*sin(phi0).*sin(c));

phi(rho==0)=phi0;
lam(rho==0)=lam0;

lon=rad2deg(lam);
lat=rad2deg(phi);
end

function d = greatCircle(lon1,lat1,lon2,lat2,R)
dl=deg2rad(lon2-lon1);
dp=deg2rad(lat2-lat1);
p1=deg2rad(lat1);
p2=deg2rad(lat2);

h=sin(dp/2).^2+cos(p1).*cos(p2).*sin(dl/2).^2;
% 仅截断浮点误差，缺失坐标对应的距离仍为 NaN。
valid=isfinite(h);
d=nan(size(h));
h=max(0,min(1,h(valid)));
d(valid)=2*R.*atan2(sqrt(h),sqrt(1-h));
end

%% ================= 制图函数 =================
function fitMapAxes(ax,x,y)
f=ancestor(ax,'figure');
figPos=f.Position; % newFigure 的 Units 为 centimeters。
pos=ax.Position;  % 全国图绘图区使用归一化坐标。
widthCm=figPos(3)*pos(3);
heightCm=figPos(4)*pos(4);
xc=(min(x)+max(x))/2;
yc=(min(y)+max(y))/2;
kmPerCm=max([rangeFromEndpoints(x)/widthCm, ...
    rangeFromEndpoints(y)/heightCm,1]);
% 对称扩展，给首末年份的文字留白。
halfSpan=0.70*kmPerCm*[widthCm heightCm];
xlim(ax,xc+[-1 1]*halfSpan(1));
ylim(ax,yc+[-1 1]*halfSpan(2));
daspect(ax,[1 1 1]);
end

function extent = rangeFromEndpoints(v)
extent=max(v)-min(v);
end

function drawYearKey(f,left,width,cfg,C)
ax=axes('Parent',f,'Units','normalized', ...
    'Position',[left 0.115 width 0.048]);
yr=cfg.years(:);
image(ax,[yr(1) yr(end)],[0 1],reshape(C.year,1,[],3));
set(ax,'YDir','normal');
xlim(ax,[yr(1)-0.5 yr(end)+0.5]);
ylim(ax,[0 1]);
styleAxes(ax,cfg);
set(ax,'YTick',[],'TickLength',[0 0],'Box','on');
xticks(ax,[yr(1) yr(end)]);
xlabel(ax,'Year of center');
end

function setZeroBasedLimits(ax,values)
top=max(values);
if top<=0
    top=1;
end
ylim(ax,[0 1.12*top]);
ax.YAxis.Exponent=0;
end

function f = newFigure(w,h)
f=figure('Color','w','Units','centimeters', ...
    'Position',[2 2 w h], ...
    'Renderer','painters','Visible','off', ...
    'InvertHardcopy','off');
set(f,'PaperUnits','centimeters','PaperSize',[w h], ...
    'PaperPosition',[0 0 w h],'PaperPositionMode','manual');
end

function styleAxes(ax,cfg)
set(ax,'FontName',cfg.font,'FontSize',cfg.fontSize, ...
    'FontWeight','normal','LineWidth',0.6, ...
    'TickDir','out','TickLength',[0.018 0.018], ...
    'Box','off','XColor',[0.15 0.15 0.15], ...
    'YColor',[0.15 0.15 0.15], ...
    'XGrid','off','YGrid','off','Layer','top');
ax.TitleFontSizeMultiplier=1;
ax.LabelFontSizeMultiplier=1;
end

function panelLetter(ax,s)
text(ax,-0.16,1.12,s,'Units','normalized', ...
    'FontName','Arial','FontSize',8,'FontWeight','bold', ...
    'Color','k','Clipping','off');
end

function trajectory(ax,x,y,years,C,cfg,showAllYears)
hold(ax,'on');
x=x(:);
y=y(:);
ok=isfinite(x)&isfinite(y);

% 缺失年份保持断线，不跨越缺口连接。
plot(ax,x,y,'-','Color',[0.55 0.55 0.55], ...
    'LineWidth',0.8);

scatter(ax,x(ok),y(ok),20,C.year(ok,:), ...
    'filled','MarkerEdgeColor',[0.2 0.2 0.2], ...
    'LineWidth',0.35);

if sum(ok)>=2
    ii=find(ok);
    first=ii(1);
    last=ii(end);

    % 起点圆形、终点方形；年份颜色仍保持一致。
    plot(ax,x(first),y(first),'o','MarkerSize',5, ...
        'MarkerEdgeColor','k','MarkerFaceColor',C.year(first,:));
    plot(ax,x(last),y(last),'s','MarkerSize',5, ...
        'MarkerEdgeColor','k','MarkerFaceColor',C.year(last,:));
end

styleAxes(ax,cfg);
axis(ax,'equal');

if any(ok)
    dx=max(x(ok))-min(x(ok));
    dy=max(y(ok))-min(y(ok));
    pad=max([dx,dy,1])*0.18;

    xlim(ax,[min(x(ok))-pad,max(x(ok))+pad]);
    ylim(ax,[min(y(ok))-pad,max(y(ok))+pad]);

    if showAllYears
        % 只标起终年份，避免8个年份挤在同一小区域。
        ids=unique([find(ok,1,'first'),find(ok,1,'last')]);
        for j=ids
            text(ax,x(j)+0.25*pad,y(j)+0.25*pad, ...
                num2str(years(j)), ...
                'FontName',cfg.font,'FontSize',cfg.fontSize, ...
                'Color','k','Clipping','on');
        end
    end
else
    text(ax,0.5,0.5,'Center unavailable', ...
        'Units','normalized','HorizontalAlignment','center', ...
        'FontName',cfg.font,'FontSize',cfg.fontSize);
end

end

function drawProvinceRow(tl,p,provinces,A,G,L, ...
    retain,turnover,X,Y,cfg,C,offset)

yr=cfg.years;

% 1. 年度面积
ax=nexttile(tl);
plot(ax,yr,A(p,:),'-o', ...
    'Color',C.area,'MarkerFaceColor',C.area, ...
    'LineWidth',0.9,'MarkerSize',2.5);
styleAxes(ax,cfg);
xticks(ax,yr([1 4 8]));
xlabel(ax,'Year');
ylabel(ax,'Area (km^2)');
displayName=char(provinces(p));
switch lower(displayName)
    case 'xj'
        displayName='Xinjiang';
    case 'heb'
        displayName='Hebei';
    case 'zj'
        displayName='Zhejiang';
    case 'ah'
        displayName='Anhui';
    case 'hubei'
        displayName='Hubei';
end
title(ax,[displayName ' | Mapped area'], ...
    'Interpreter','none');
panelLetter(ax,char('a'+offset));

% 2. Gain/Loss。Loss负向仅用于展示，原始数值仍为正。
ax=nexttile(tl);
hold(ax,'on');
bar(ax,yr(2:end),G(p,2:end),0.7, ...
    'FaceColor',C.gain,'EdgeColor','none');
bar(ax,yr(2:end),-L(p,2:end),0.7, ...
    'FaceColor',C.loss,'EdgeColor','none');
yline(ax,0,'-','Color',[0.25 0.25 0.25],'LineWidth',0.5);
styleAxes(ax,cfg);
xticks(ax,yr([2 5 8]));
xlabel(ax,'End year');
ylabel(ax,'Transition area (km^2)');
title(ax,'Gain and loss');
lg=legend(ax,{'Gain','Loss'},'Location','best', ...
    'Box','off','FontSize',6);
lg.FontName=cfg.font;
panelLetter(ax,char('b'+offset));

% 3. 保留率、周转率。使用相同0—100%刻度。
ax=nexttile(tl);
hold(ax,'on');
plot(ax,yr(2:end),100*retain(p,2:end),'-o', ...
    'Color',C.gain,'LineWidth',0.9,'MarkerSize',2);
plot(ax,yr(2:end),100*turnover(p,2:end),'--s', ...
    'Color',C.loss,'LineWidth',0.9,'MarkerSize',2);
styleAxes(ax,cfg);
ylim(ax,[0 100]);
yticks(ax,[0 50 100]);
xticks(ax,yr([2 5 8]));
xlabel(ax,'End year');
ylabel(ax,'Ratio (%)');
title(ax,'Retention and turnover');
lg=legend(ax,{'Retention','Turnover'},'Location','best', ...
    'Box','off','FontSize',6);
lg.FontName=cfg.font;
panelLetter(ax,char('c'+offset));

% 4. 中心轨迹。相对2017年位置，方便观察迁移尺度。
ax=nexttile(tl);
valid=find(isfinite(X(p,:))&isfinite(Y(p,:)),1,'first');

if isempty(valid)
    xx=nan(size(X(p,:)));
    yy=xx;
    refText='undefined';
else
    xx=X(p,:)-X(p,valid);
    yy=Y(p,:)-Y(p,valid);
    refText=num2str(yr(valid));
end

trajectory(ax,xx,yy,yr,C,cfg,false);
xlabel(ax,['LAEA \Deltax from ' refText ' (km)']);
ylabel(ax,['LAEA \Deltay from ' refText ' (km)']);
title(ax,'Center trajectory');
panelLetter(ax,char('d'+offset));
end

function exportFigure(f,base,cfg)
drawnow;
savefig(f,[base '.fig']);
print(f,[base '.png'],'-dpng',['-r' num2str(cfg.dpi)]);
print(f,[base '.pdf'],'-dpdf','-painters');
end

