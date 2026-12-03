% =========================================================================
% 全国光伏正负样本学术分布图 (终极完美对齐排版版)
% 核心更新:
%   1. 严格过滤市级边界，大图仅保留 34 个省级行政区划边界
%   2. 恢复图例白色背景与黑色文字的经典学术样式
%   3. 南海附图采用双图层技术，实现与右下角真正的"零缝隙硬对齐"
%   4. 南海附图采用双重掩膜算法，确保海南/台湾等地底图保留，海洋纯白
%   5. 自动直出 600 DPI 印刷级高分辨率图片
% =========================================================================

clear; clc; close all;

%% 1. 数据读取与 GeoJSON 坐标解析
disp('1/6 正在读取并解析样本数据...');
pv_file    = 'PV_Sample_Class1.csv';
nonpv_file = 'NonPV_Sample_Class0.csv';

if ~isfile(pv_file) || ~isfile(nonpv_file)
    error('未找到样本 CSV 文件，请确保文件位于当前目录下！');
end

pv_data    = readtable(pv_file, 'VariableNamingRule', 'preserve');
nonpv_data = readtable(nonpv_file, 'VariableNamingRule', 'preserve');

[pv_lat, pv_lon]       = parseCoords(pv_data);
[nonpv_lat, nonpv_lon] = parseCoords(nonpv_data);

valid_pv    = ~isnan(pv_lat) & ~isnan(pv_lon);
pv_lat      = pv_lat(valid_pv); pv_lon = pv_lon(valid_pv);

valid_nonpv = ~isnan(nonpv_lat) & ~isnan(nonpv_lon);
nonpv_lat   = nonpv_lat(valid_nonpv); nonpv_lon = nonpv_lon(valid_nonpv);

%% 2. 读取中国总轮廓与严格的省级行政边界
disp('2/6 正在加载矢量边界 (启动严格省级过滤器)...');
nat_shp_path = 'F:\minexperiment\行政边界\中华人民共和国\中华人民共和国.shp';
if ~isfile(nat_shp_path)
    error(['未找到全国外边界文件，请核对路径: ', nat_shp_path]);
end
china_bnd = loadShapeCoords(nat_shp_path);

% ★ 严格扫描 F:\minexperiment\行政边界\SHP 下的省级界，过滤所有市级文件
prov_base_dir = 'F:\minexperiment\行政边界\SHP';
prov_shp_files = dir(fullfile(prov_base_dir, '**', '*.shp'));
prov_bnd_list = {};

for pf = 1:length(prov_shp_files)
    fname = prov_shp_files(pf).name;
    % 正则表达式：只允许以 省、自治区、北京市、上海市、天津市、重庆市、特别行政区 结尾的 shapefile
    if ~isempty(regexp(fname, '(省|自治区|北京市|上海市|天津市|重庆市|特别行政区)\.shp$', 'once'))
        if ~contains(fname, '中华人民共和国')
            curr_shp = fullfile(prov_shp_files(pf).folder, fname);
            try
                prov_bnd_list{end+1} = loadShapeCoords(curr_shp);
            catch
            end
        end
    end
end
disp(['>> 成功加载 ', num2str(length(prov_bnd_list)), ' 个标准省级行政边界。']);

%% 3. 智能选择微观局部放大区
disp('3/6 正在锁定最优微观视窗示范区...');
best_score = -1e9;
best_c_lat = mean(pv_lat); best_c_lon = mean(pv_lon);
span_search = 0.015; 

for i = 1:length(nonpv_lat)
    c_lat = nonpv_lat(i); c_lon = nonpv_lon(i);
    in_pv = (abs(pv_lat - c_lat) <= span_search) & (abs(pv_lon - c_lon) <= span_search);
    in_nonpv = (abs(nonpv_lat - c_lat) <= span_search) & (abs(nonpv_lon - c_lon) <= span_search);
    
    n_p = sum(in_pv); n_np = sum(in_nonpv);
    if n_p >= 6 && n_p <= 25 && n_np >= 3 && n_np <= 15
        d_cross = hypot(pv_lat(in_pv) - c_lat, pv_lon(in_pv) - c_lon);
        min_d = min(d_cross);
        score = 100 - abs(n_p - 12)*3 - abs(n_np - 6)*4 - min_d*300;
        if score > best_score
            best_score = score; best_c_lat = c_lat; best_c_lon = c_lon;
        end
    end
end

span_lat = 0.013; span_lon = 0.016;
roi_lat = [best_c_lat - span_lat, best_c_lat + span_lat];
roi_lon = [best_c_lon - span_lon, best_c_lon + span_lon];

%% 4. 获取与预处理卫星遥感底图 (含南海精准双重掩膜)
disp('4/6 正在处理卫星遥感底图...');
latlim_main = [15 55]; lonlim_main = [73 136];
sat_img_main = loadRobustBasemap('china_sat_main_cache.jpg', latlim_main, lonlim_main, [1400, 950]);
sat_main_masked = maskOutsideChina(sat_img_main, latlim_main, lonlim_main, china_bnd);
R_main = georefcells(latlim_main, lonlim_main, size(sat_main_masked, 1:2), 'ColumnsStartFrom', 'north');

sat_img_zoom = loadRobustBasemap('zoom_sat_balanced_cache.jpg', roi_lat, roi_lon, [850, 850]);

% ★ 南海底图处理：确保陆地保留影像，海洋变纯白
latlim_south = [3 24]; lonlim_south = [106 124];
sat_south_raw = loadRobustBasemap('south_sea_sat_cache.jpg', latlim_south, lonlim_south, [400, 600]);
sat_south_masked = maskSouthChinaSea(sat_south_raw, latlim_south, lonlim_south, china_bnd);
R_south = georefcells(latlim_south, lonlim_south, size(sat_south_masked, 1:2), 'ColumnsStartFrom', 'north');

%% 5. 绘制主地图窗口 (Albers 投影)
disp('5/6 正在绘制主图层与核心要素...');
fig = figure('Name', 'China PV Sample Distribution', 'Color', 'w', 'Position', [60, 40, 1200, 900]);

ax_main_pos = [0.08, 0.08, 0.84, 0.84];
ax_main = axes('Position', ax_main_pos);

axesm('MapProjection', 'eqaconic', 'MapLatLimit', latlim_main, 'MapLonLimit', lonlim_main, ...
      'MapParallels', [25 47], 'Origin', [0 105 0], 'Frame', 'off', 'Grid', 'off');
hold on;
mstruct = getm(ax_main);

xlim_proj = [-0.56, 0.54]; ylim_proj = [0.26, 0.98];
xlim(ax_main, xlim_proj); ylim(ax_main, ylim_proj);
box(ax_main, 'on');
set(ax_main, 'LineWidth', 1.3, 'XColor', 'k', 'YColor', 'k', 'XTick', [], 'YTick', []);

% 底图与各级边界
geoshow(sat_main_masked, R_main);
if ~isempty(prov_bnd_list)
    for c = 1:length(prov_bnd_list)
        p_sub = prov_bnd_list{c};
        for k = 1:length(p_sub)
            plotm(p_sub(k).Lat, p_sub(k).Lon, 'Color', [1 1 1 0.75], 'LineWidth', 0.8);
        end
    end
end
for k = 1:length(china_bnd)
    plotm(china_bnd(k).Lat, china_bnd(k).Lon, 'Color', [0.35 0.35 0.35], 'LineWidth', 2.8);
end

% 经纬外框标签
for p = [25, 40]
    lons_dense = linspace(70, 140, 200); plotm(p*ones(size(lons_dense)), lons_dense, 'Color', [0.85 0.85 0.85], 'LineWidth', 0.5);
end
for m = [75, 90, 105, 120, 135]
    lats_dense = linspace(15, 55, 200); plotm(lats_dense, m*ones(size(lats_dense)), 'Color', [0.85 0.85 0.85], 'LineWidth', 0.5);
end
addGraticuleLabels(mstruct, xlim_proj, ylim_proj);

% 主图样本点
h_nonpv = plotm(nonpv_lat, nonpv_lon, 'o', 'MarkerFaceColor', [0.15 0.9 0.15], 'MarkerEdgeColor', 'w', 'MarkerSize', 4.5, 'LineWidth', 0.4);
h_pv = plotm(pv_lat, pv_lon, 'o', 'MarkerFaceColor', [0.95 0.1 0.1], 'MarkerEdgeColor', 'w', 'MarkerSize', 4.5, 'LineWidth', 0.4);

% 醒目选区指示框
ind_lat_span = 0.65; ind_lon_span = 0.75;
ind_lat = [best_c_lat-ind_lat_span, best_c_lat-ind_lat_span, best_c_lat+ind_lat_span, best_c_lat+ind_lat_span, best_c_lat-ind_lat_span];
ind_lon = [best_c_lon-ind_lon_span, best_c_lon+ind_lon_span, best_c_lon+ind_lon_span, best_c_lon-ind_lon_span, best_c_lon-ind_lon_span];
patchm(ind_lat, ind_lon, 'r', 'FaceAlpha', 0.18, 'EdgeColor', [0.85 0 0], 'LineWidth', 2.0);

%% 6. 右上角微观放大视窗
w_zoom = 0.23; h_zoom = 0.23;
x_zoom = ax_main_pos(1) + ax_main_pos(3) - w_zoom;
y_zoom = ax_main_pos(2) + ax_main_pos(4) - h_zoom;
ax_zoom = axes('Position', [x_zoom, y_zoom, w_zoom, h_zoom]);

imshow(sat_img_zoom, 'XData', [roi_lon(1), roi_lon(2)], 'YData', [roi_lat(2), roi_lat(1)]);
axis on; set(ax_zoom, 'YDir', 'normal');
xlim(ax_zoom, roi_lon); ylim(ax_zoom, roi_lat);
hold(ax_zoom, 'on');

in_roi_pv    = (pv_lat >= roi_lat(1) & pv_lat <= roi_lat(2) & pv_lon >= roi_lon(1) & pv_lon <= roi_lon(2));
in_roi_nonpv = (nonpv_lat >= roi_lat(1) & nonpv_lat <= roi_lat(2) & nonpv_lon >= roi_lon(1) & nonpv_lon <= roi_lon(2));

plot(ax_zoom, nonpv_lon(in_roi_nonpv), nonpv_lat(in_roi_nonpv), 'o', 'MarkerFaceColor', [0.15 0.9 0.15], 'MarkerEdgeColor', 'k', 'MarkerSize', 7.5, 'LineWidth', 1.2);
plot(ax_zoom, pv_lon(in_roi_pv), pv_lat(in_roi_pv), 'o', 'MarkerFaceColor', [0.95 0.1 0.1], 'MarkerEdgeColor', 'k', 'MarkerSize', 7.5, 'LineWidth', 1.2);

box(ax_zoom, 'on');
set(ax_zoom, 'LineWidth', 1.6, 'XColor', [0.85 0 0], 'YColor', [0.85 0 0], 'FontName', 'Times New Roman', 'FontSize', 9);
title(ax_zoom, 'Zoom-in (Sample Details)', 'FontName', 'Times New Roman', 'FontSize', 10, 'FontWeight', 'bold', 'Color', [0.85 0 0]);

[roi_cx, roi_cy] = mfwdtran(mstruct, best_c_lat, best_c_lon);
[arrow_x1, arrow_y1] = normCoord(ax_main, roi_cx, roi_cy);
annotation('arrow', [arrow_x1, x_zoom], [arrow_y1, y_zoom + h_zoom * 0.35], 'Color', [0.85 0 0], 'LineWidth', 2.0, 'HeadLength', 10, 'HeadWidth', 9);

%% 7. 南海诸岛附图 (双层贴边法，实现绝对零缝隙与海洋纯白掩膜)
disp('正在组装南海诸岛附图 (绝对贴底对齐)...');
w_south = 0.16; h_south = 0.24;
x_south = ax_main_pos(1) + ax_main_pos(3) - w_south;
y_south = ax_main_pos(2);

% ★ 底层图轴：负责绘制死死贴在右下角的白色底板与黑色边框 ★
ax_south_bg = axes('Position', [x_south, y_south, w_south, h_south]);
set(ax_south_bg, 'Color', 'w', 'XTick', [], 'YTick', [], 'Box', 'on', 'LineWidth', 1.3);
hold(ax_south_bg, 'on');

% ★ 顶层地图坐标轴：完全透明，专职绘制地理要素，不画边框 ★
ax_south = axes('Position', [x_south, y_south, w_south, h_south]);
axesm('MapProjection', 'eqaconic', 'MapLatLimit', latlim_south, 'MapLonLimit', lonlim_south, ...
      'MapParallels', [5 20], 'Origin', [0 115 0], ...
      'Frame', 'off', 'FEdgeColor', 'none', 'FFaceColor', 'none', 'Grid', 'off');
hold on;

geoshow(sat_south_masked, R_south); % 掩膜后只剩下陆地，海洋透明
for k = 1:length(china_bnd)
    plotm(china_bnd(k).Lat, china_bnd(k).Lon, 'Color', [0.3 0.3 0.3], 'LineWidth', 0.8);
end
plotm(nonpv_lat, nonpv_lon, 'o', 'MarkerFaceColor', [0.15 0.9 0.15], 'MarkerEdgeColor', 'w', 'MarkerSize', 2.5);
plotm(pv_lat, pv_lon, 'o', 'MarkerFaceColor', [0.95 0.1 0.1], 'MarkerEdgeColor', 'w', 'MarkerSize', 2.5);

set(ax_south, 'Color', 'none'); % 保证顶层透明，透出底层的边框
axis(ax_south, 'off');

%% 8. 绘制黑白比例尺与经典白底图例
ref_lat = 44.0; ref_lon = 97.0;
[x0, y0]       = mfwdtran(mstruct, ref_lat, ref_lon);
[lat1, lon1]   = reckon(ref_lat, ref_lon, km2deg(500), 90);
[x500, y500]   = mfwdtran(mstruct, lat1, lon1);
[lat2, lon2]   = reckon(ref_lat, ref_lon, km2deg(1000), 90);
[x1000, y1000] = mfwdtran(mstruct, lat2, lon2);

bar_h = (x1000 - x0) * 0.032;
patch(ax_main, [x0 x500 x500 x0], [y0 y0 y0+bar_h y0+bar_h], 'k', 'EdgeColor', 'k');
patch(ax_main, [x500 x1000 x1000 x500], [y0 y0 y0+bar_h y0+bar_h], 'w', 'EdgeColor', 'k');

text(ax_main, x0, y0+bar_h*2.2, '0', 'HorizontalAlignment', 'center', 'FontName', 'Times New Roman', 'FontSize', 11);
text(ax_main, x500, y0+bar_h*2.2, '500', 'HorizontalAlignment', 'center', 'FontName', 'Times New Roman', 'FontSize', 11);
text(ax_main, x1000, y0+bar_h*2.2, '1,000', 'HorizontalAlignment', 'center', 'FontName', 'Times New Roman', 'FontSize', 11);
text(ax_main, x1000 + (x1000-x0)*0.08, y0+bar_h*0.5, 'km', 'FontName', 'Times New Roman', 'FontSize', 11);

h_prov = plot(ax_main, NaN, NaN, '-', 'Color', [0.4 0.4 0.4], 'LineWidth', 1.5);
% ★ 图例恢复为标准的白色背景与黑字 ★
lgd = legend(ax_main, [h_prov, h_pv, h_nonpv], ...
    {'Province boundary', 'Positive sample (PV)', 'Negative sample (Non-PV)'}, ...
    'Location', 'southwest', 'Box', 'on', 'Color', 'w', 'TextColor', 'k', ...
    'EdgeColor', 'k', 'LineWidth', 1.0);
title(lgd, 'Legend', 'FontWeight', 'bold', 'FontSize', 12, 'FontName', 'Times New Roman', 'Color', 'k');
set(lgd, 'FontName', 'Times New Roman', 'FontSize', 11);

%% 9. 导出 600 DPI 印刷级高分辨率图像
disp('正在导出 600 DPI 出版级图件...');
out_img = 'China_PV_Sample_Distribution_Final.png';
exportgraphics(fig, out_img, 'Resolution', 600);
disp(['>> 绘图圆满完成！高清大图已保存至当前目录: ', fullfile(pwd, out_img)]);

% =========================================================================
% 辅助函数
% =========================================================================

function bnd = loadShapeCoords(shp_file)
    try, bnd = shaperead(shp_file, 'UseGeoCoords', true); catch, bnd = shaperead(shp_file); end
    if ~isfield(bnd, 'Lat') && isfield(bnd, 'Y')
        for k = 1:length(bnd), bnd(k).Lat = bnd(k).Y; bnd(k).Lon = bnd(k).X; end
    end
end

function img = loadRobustBasemap(cacheName, latlim, lonlim, imgSize)
    if isfile(cacheName), img = imread(cacheName); return; end
    if contains(cacheName, 'main') && isfile('china_satellite.tif'), [img, ~] = readgeoraster('china_satellite.tif'); return; end
    try, [img_raw, ~] = readBasemapImage('satellite', latlim, lonlim); img = imresize(img_raw, [imgSize(2), imgSize(1)]); imwrite(img, cacheName); return; catch, end
    urls = { ...
        sprintf('http://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/export?bbox=%.6f,%.6f,%.6f,%.6f&bboxSR=4326&imageSR=4326&size=%d,%d&format=jpg&f=image', lonlim(1), latlim(1), lonlim(2), latlim(2), imgSize(1), imgSize(2)), ...
        sprintf('https://services.arcgisonline.com/arcgis/rest/services/World_Imagery/MapServer/export?bbox=%.6f,%.6f,%.6f,%.6f&bboxSR=4326&imageSR=4326&size=%d,%d&format=jpg&f=image', lonlim(1), latlim(1), lonlim(2), latlim(2), imgSize(1), imgSize(2)) ...
    };
    for u = 1:length(urls)
        try, options = weboptions('Timeout', 40, 'UserAgent', 'Mozilla/5.0'); img = webread(urls{u}, options); imwrite(img, cacheName); return; catch, continue; end
    end
    [X, Y] = meshgrid(linspace(0, 1, imgSize(1)), linspace(0, 1, imgSize(2)));
    base_gray = 0.45 + 0.18*sin(X*3.5) + 0.12*cos(Y*4.5); img = cat(3, uint8(base_gray*242), uint8(base_gray*229), uint8(base_gray*198));
end

function sat_masked = maskOutsideChina(sat_img, latlim, lonlim, china_bnd)
    [H, W, ~] = size(sat_img); scale = max(1, round(max(H, W)/600)); gH = round(H/scale); gW = round(W/scale);
    lats = linspace(latlim(2), latlim(1), gH); lons = linspace(lonlim(1), lonlim(2), gW);
    [LON, LAT] = meshgrid(lons, lats); in_mask_small = false(size(LON));
    for k = 1:length(china_bnd)
        if length(china_bnd(k).Lon) > 15, in_mask_small = in_mask_small | inpolygon(LON, LAT, china_bnd(k).Lon, china_bnd(k).Lat); end
    end
    row_idx = min(gH, max(1, round(linspace(1, gH, H)))); col_idx = min(gW, max(1, round(linspace(1, gW, W))));
    in_mask = in_mask_small(row_idx, col_idx); sat_masked = sat_img;
    for c = 1:3, ch = sat_masked(:,:,c); ch(~in_mask) = 255; sat_masked(:,:,c) = ch; end
end

function sat_masked = maskSouthChinaSea(sat_img, latlim, lonlim, china_bnd)
    % 专为南海附图设计的"海洋涂白, 陆地保留"的双保险掩膜算法
    [H, W, ~] = size(sat_img);
    lats = linspace(latlim(2), latlim(1), H); lons = linspace(lonlim(1), lonlim(2), W);
    [LON, LAT] = meshgrid(lons, lats);
    
    % 第一道防线：用国界多边形进行掩膜
    in_mask = false(size(LON));
    for k = 1:length(china_bnd)
        if length(china_bnd(k).Lon) > 10, in_mask = in_mask | inpolygon(LON, LAT, china_bnd(k).Lon, china_bnd(k).Lat); end
    end
    % 第二道防线：强制白名单，防止精度不佳的 shapefile 丢失海岛 (强制保留广东沿海、海南岛与台湾岛)
    in_mainland = (LAT > 21.3) & (LON < 118);
    in_hainan   = (LAT > 18.0) & (LAT < 20.2) & (LON > 108.5) & (LON < 111.1);
    in_taiwan   = (LAT > 21.8) & (LAT < 25.5) & (LON > 119.8) & (LON < 122.2);
    in_leizhou  = (LAT > 20.0) & (LAT < 21.5) & (LON > 109.5) & (LON < 110.8);
    
    final_land_mask = in_mask | in_mainland | in_hainan | in_taiwan | in_leizhou;
    
    sat_masked = sat_img;
    for c = 1:3, ch = sat_masked(:,:,c); ch(~final_land_mask) = 255; sat_masked(:,:,c) = ch; end
end

function [lat, lon] = parseCoords(tbl)
    vars = tbl.Properties.VariableNames;
    if ismember('longitude_latitude', vars), raw = tbl.longitude_latitude;
    elseif ismember('.geo', vars), raw = tbl.('.geo');
    elseif ismember('Lat', vars) && ismember('Lon', vars), lat = tbl.Lat; lon = tbl.Lon; return;
    else, raw = tbl{:, end}; end
    n = height(tbl); lat = NaN(n, 1); lon = NaN(n, 1);
    for i = 1:n
        s = char(string(raw(i)));
        tk = regexp(s, '\[\s*([-\d\.]+)\s*,\s*([-\d\.]+)\s*\]', 'tokens');
        if ~isempty(tk), lon(i) = str2double(tk{1}{1}); lat(i) = str2double(tk{1}{2}); end
    end
end

function addGraticuleLabels(mstruct, xlim_proj, ylim_proj)
    t_len = (ylim_proj(2) - ylim_proj(1)) * 0.012;
    for lon = [75, 90, 105, 120, 135]
        [x, ~] = mfwdtran(mstruct, 54, lon);
        if x >= xlim_proj(1) && x <= xlim_proj(2)
            plot([x, x], [ylim_proj(2)-t_len, ylim_proj(2)], 'k-', 'LineWidth', 1);
            text(x, ylim_proj(2) + t_len*1.6, sprintf('%d° E', lon), 'HorizontalAlignment', 'center', 'FontName', 'Times New Roman', 'FontSize', 11);
        end
    end
    for lon = [90, 105, 120]
        [x, ~] = mfwdtran(mstruct, 16, lon);
        if x >= xlim_proj(1) && x <= xlim_proj(2)
            plot([x, x], [ylim_proj(1), ylim_proj(1)+t_len], 'k-', 'LineWidth', 1);
            text(x, ylim_proj(1) - t_len*1.6, sprintf('%d° E', lon), 'HorizontalAlignment', 'center', 'FontName', 'Times New Roman', 'FontSize', 11);
        end
    end
    for lat = [25, 40]
        [~, y_l] = mfwdtran(mstruct, lat, 74);
        plot([xlim_proj(1), xlim_proj(1)+t_len], [y_l, y_l], 'k-', 'LineWidth', 1);
        text(xlim_proj(1) - t_len*1.2, y_l, sprintf('%d° N', lat), 'HorizontalAlignment', 'right', 'FontName', 'Times New Roman', 'FontSize', 11);
        [~, y_r] = mfwdtran(mstruct, lat, 134);
        plot([xlim_proj(2)-t_len, xlim_proj(2)], [y_r, y_r], 'k-', 'LineWidth', 1);
        text(xlim_proj(2) + t_len*1.2, y_r, sprintf('%d° N', lat), 'HorizontalAlignment', 'left', 'FontName', 'Times New Roman', 'FontSize', 11);
    end
end

function [fx, fy] = normCoord(ax, x_data, y_data)
    pos = get(ax, 'Position'); xl = get(ax, 'XLim'); yl = get(ax, 'YLim');
    fx = pos(1) + (x_data - xl(1)) / (xl(2) - xl(1)) * pos(3);
    fy = pos(2) + (y_data - yl(1)) / (yl(2) - yl(1)) * pos(4);
end