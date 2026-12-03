%% =========================================================================
%  全国34省"光伏存续寿命.tif"拼接 + 热力图绘制
%  功能：
%  1) 自动读取各省"光伏存续寿命.tif"
%  2) 拼接为全国范围栅格
%  3) 输出全国累计识别年数热力图
%  4) 输出全国拼接结果 GeoTIFF 与统计表
%
%  适用于 MATLAB R2020a
%  注意：
%  - 建议统一使用"累计识别年数 / cumulative detection years"表述
%  - 该值表示2017–2024年中每个像元被识别为光伏的累计年份数（1–8）
%    并不等同于真实物理服役寿命
%% =========================================================================
clear; clc;

%% 1. 路径设置
root_dir = 'F:\minexperiment\output\扩张和收缩分析';   % 这里改成你的总目录
out_dir  = fullfile(root_dir, 'National_Cumulative_Detection_Years');
if ~exist(out_dir, 'dir')
    mkdir(out_dir);
end

% 可选：省级边界shp，用于叠加边界线
% 如果没有，可以留空 ''
prov_shp = '';  
% 例如：
% prov_shp = 'F:\minexperiment\boundary\China_Province.shp';

%% 2. 自动搜索各省"光伏存续寿命.tif"
prov_folders = dir(root_dir);
prov_folders = prov_folders([prov_folders.isdir]);

file_list = {};

for i = 1:numel(prov_folders)
    fname = prov_folders(i).name;
    if strcmp(fname, '.') || strcmp(fname, '..')
        continue;
    end
    
    this_folder = fullfile(root_dir, fname);
    
    % 按常见命名方式搜索
    c1 = dir(fullfile(this_folder, '*光伏存续寿命*.tif'));
    c2 = dir(fullfile(this_folder, '*存续寿命*.tif'));
    c3 = dir(fullfile(this_folder, '*Lifetime*.tif'));
    c4 = dir(fullfile(this_folder, '*lifetime*.tif'));
    cand = [c1; c2; c3; c4];
    
    if ~isempty(cand)
        file_list{end+1,1} = fullfile(this_folder, cand(1).name); %#ok<SAGROW>
    end
end

assert(~isempty(file_list), '未找到任何省级"光伏存续寿命.tif"文件，请检查路径和命名。');
fprintf('共找到 %d 个省级存续寿命栅格。\n', numel(file_list));

%% 3. 读取第一个文件，判断参考系类型和分辨率
[A0, R0] = readgeoraster(file_list{1});
A0 = squeeze(A0);
if ~ismatrix(A0)
    error('首个栅格不是单波段二维栅格，请检查文件：%s', file_list{1});
end

isGeo = contains(class(R0), 'Geographic');

if isGeo
    dx = abs(R0.CellExtentInLongitude);
    dy = abs(R0.CellExtentInLatitude);
    
    xmin_all = inf; xmax_all = -inf;
    ymin_all = inf; ymax_all = -inf;
else
    dx = abs(R0.CellExtentInWorldX);
    dy = abs(R0.CellExtentInWorldY);
    
    xmin_all = inf; xmax_all = -inf;
    ymin_all = inf; ymax_all = -inf;
end

%% 4. 扫描所有省级图的范围，计算全国总范围
for i = 1:numel(file_list)
    [Ai, Ri] = readgeoraster(file_list{i});
    Ai = squeeze(Ai);
    if ~ismatrix(Ai)
        error('文件不是单波段二维栅格：%s', file_list{i});
    end
    
    if isGeo
        % 检查分辨率一致
        assert(abs(abs(Ri.CellExtentInLongitude) - dx) < 1e-12, '经度分辨率不一致：%s', file_list{i});
        assert(abs(abs(Ri.CellExtentInLatitude)  - dy) < 1e-12, '纬度分辨率不一致：%s', file_list{i});
        
        xmin_all = min(xmin_all, Ri.LongitudeLimits(1));
        xmax_all = max(xmax_all, Ri.LongitudeLimits(2));
        ymin_all = min(ymin_all, Ri.LatitudeLimits(1));
        ymax_all = max(ymax_all, Ri.LatitudeLimits(2));
    else
        assert(abs(abs(Ri.CellExtentInWorldX) - dx) < 1e-8, 'X分辨率不一致：%s', file_list{i});
        assert(abs(abs(Ri.CellExtentInWorldY) - dy) < 1e-8, 'Y分辨率不一致：%s', file_list{i});
        
        xmin_all = min(xmin_all, Ri.XWorldLimits(1));
        xmax_all = max(xmax_all, Ri.XWorldLimits(2));
        ymin_all = min(ymin_all, Ri.YWorldLimits(1));
        ymax_all = max(ymax_all, Ri.YWorldLimits(2));
    end
end

%% 5. 创建全国拼接栅格
ncols = round((xmax_all - xmin_all) / dx);
nrows = round((ymax_all - ymin_all) / dy);

if isGeo
    R_nat = georefcells([ymin_all ymax_all], [xmin_all xmax_all], [nrows ncols], ...
        'ColumnsStartFrom', 'west', 'RowsStartFrom', 'north');
else
    R_nat = maprefcells([xmin_all xmax_all], [ymin_all ymax_all], [nrows ncols], ...
        'ColumnsStartFrom', 'west', 'RowsStartFrom', 'north');
end

A_nat = zeros(nrows, ncols, 'uint8');

%% 6. 将各省栅格写入全国画布
for i = 1:numel(file_list)
    f = file_list{i};
    [Ai, Ri] = readgeoraster(f);
    Ai = squeeze(Ai);
    Ai = uint8(Ai);
    
    % 将无效值统一设为0
    Ai(~isfinite(double(Ai))) = 0;
    
    if isGeo
        x1 = Ri.LongitudeLimits(1);
        x2 = Ri.LongitudeLimits(2);
        y1 = Ri.LatitudeLimits(1);
        y2 = Ri.LatitudeLimits(2);
        
        col_start = round((x1 - xmin_all) / dx) + 1;
        row_start = round((ymax_all - y2) / dy) + 1;
    else
        x1 = Ri.XWorldLimits(1);
        x2 = Ri.XWorldLimits(2);
        y1 = Ri.YWorldLimits(1);
        y2 = Ri.YWorldLimits(2);
        
        col_start = round((x1 - xmin_all) / dx) + 1;
        row_start = round((ymax_all - y2) / dy) + 1;
    end
    
    row_end = row_start + size(Ai,1) - 1;
    col_end = col_start + size(Ai,2) - 1;
    
    % 防御性检查
    assert(row_start >= 1 && col_start >= 1, '索引越界：%s', f);
    assert(row_end <= nrows && col_end <= ncols, '索引超出全国画布：%s', f);
    
    % 若有重叠，用较大值覆盖（理论上省级不应重叠，但这样更稳妥）
    tmp = A_nat(row_start:row_end, col_start:col_end);
    mask = Ai > 0;
    tmp(mask) = max(tmp(mask), Ai(mask));
    A_nat(row_start:row_end, col_start:col_end) = tmp;
    
    fprintf('已拼接：%s\n', f);
end

%% 7. 输出全国拼接结果 GeoTIFF
out_tif = fullfile(out_dir, 'National_PV_CumulativeDetectionYears_2017_2024.tif');

try
    geotiffwrite(out_tif, A_nat, R_nat);
catch
    % 某些环境下 geotiffwrite 可能对参考对象更严格
    warning('geotiffwrite 直接输出失败，尝试无地理标签保存普通TIFF。');
    imwrite(A_nat, strrep(out_tif, '.tif', '.png'));
end

%% 8. 输出简单统计表
years_detected = (1:8)';
pixel_count = zeros(8,1);

for k = 1:8
    pixel_count(k) = nnz(A_nat == k);
end

T = table(years_detected, pixel_count, ...
    'VariableNames', {'CumulativeDetectionYears', 'PixelCount'});

writetable(T, fullfile(out_dir, 'National_PV_CumulativeDetectionYears_PixelCount.csv'));

%% 9. 绘图
A_show = double(A_nat);
A_show(A_show == 0) = NaN;

fig = figure('Color', 'w', 'Position', [100 80 1400 950]);

% 为了保证北在上，这里 flipud 一下
imagesc([xmin_all xmax_all], [ymin_all ymax_all], flipud(A_show));
set(gca, 'YDir', 'normal');
axis equal tight;
box on;

% 8级离散色带
cmap = parula(8);
colormap(cmap);
caxis([1 8]);

cb = colorbar;
cb.Ticks = 1:8;
cb.TickLabels = string(1:8);
cb.Label.String = 'Cumulative detection years';
cb.FontSize = 11;

xlabel('Longitude / X');
ylabel('Latitude / Y');
title('National cumulative detection years of mapped PV coverage (2017–2024)', ...
    'FontWeight', 'bold');

% 可选：叠加省级边界
if ~isempty(prov_shp) && exist(prov_shp, 'file') == 2
    hold on;
    try
        if isGeo
            S = shaperead(prov_shp, 'UseGeoCoords', true);
            for k = 1:numel(S)
                plot(S(k).Lon, S(k).Lat, 'k-', 'LineWidth', 0.4);
            end
        else
            S = shaperead(prov_shp);
            for k = 1:numel(S)
                plot(S(k).X, S(k).Y, 'k-', 'LineWidth', 0.4);
            end
        end
    catch ME
        warning('省界叠加失败：%s', ME.message);
    end
end

% 说明文字
text(0.01, 0.02, ...
    ['Note: values indicate the number of years in which each pixel was mapped as PV ', ...
     'during 2017–2024, rather than verified physical operating lifetime.'], ...
    'Units', 'normalized', 'FontSize', 10, 'BackgroundColor', 'w', 'Margin', 5);

%% 10. 导出图片
out_png = fullfile(out_dir, 'National_PV_CumulativeDetectionYears_Heatmap_600dpi.png');
print(fig, out_png, '-dpng', '-r600');

fprintf('\n=============================================\n');
fprintf('✅ 全国光伏累计识别年数热力图已完成！\n');
fprintf('GeoTIFF: %s\n', out_tif);
fprintf('PNG图  : %s\n', out_png);
fprintf('统计表 : %s\n', fullfile(out_dir, 'National_PV_CumulativeDetectionYears_PixelCount.csv'));
fprintf('=============================================\n');