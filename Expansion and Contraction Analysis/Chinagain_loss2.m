% =========================================================================
% 光伏全生命周期动态面积测算与净增长特征 - 顶刊级高定排版
% =========================================================================
clear; clc; close all;

%% 1. 路径设置 (保持与你之前一致)
base_output_dir = 'F:\minexperiment\output\扩张和收缩分析';
years = (2017:2024)';
lifespans = (1:8)';
num_years = length(years);

agg_total_area = zeros(num_years, 1);
agg_gain_area  = zeros(num_years, 1);
agg_loss_area  = zeros(num_years, 1);
agg_net_area   = zeros(num_years, 1);
agg_lifespan_area = zeros(8, 1);

%% 2. 遍历读取数据 (略过警告)
warning('off', 'all');
folders = dir(base_output_dir);
prov_folders = folders([folders.isdir] & ~ismember({folders.name}, {'.', '..'}));

for p = 1:length(prov_folders)
    prov_name = prov_folders(p).name;
    excel_file = fullfile(base_output_dir, prov_name, sprintf('%s_时空统计面板.xlsx', prov_name));
    if exist(excel_file, 'file')
        try
            T1 = readtable(excel_file, 'Sheet', '逐年演变趋势');
            agg_total_area = agg_total_area + T1{:, 2};
            agg_gain_area  = agg_gain_area  + T1{:, 3};
            agg_loss_area  = agg_loss_area  + T1{:, 4};
            agg_net_area   = agg_net_area   + T1{:, 5};
            
            T3 = readtable(excel_file, 'Sheet', '存续寿命分布');
            agg_lifespan_area = agg_lifespan_area + T3{:, 2};
        catch
        end
    end
end
warning('on', 'all');

%% 3. 顶刊级美化渲染 (Figure Y)
% 设定 Nature/Science 常用调色盘
color_gain  = [0.20, 0.63, 0.38]; % 雅致绿
color_loss  = [0.84, 0.33, 0.35]; % 砖红色
color_total = [0.17, 0.35, 0.58]; % 海军蓝
color_net   = [0.93, 0.59, 0.23]; % 土橘色

fig = figure('Name', '全国光伏全生命周期动态', 'Position', [100, 100, 1400, 600], 'Color', 'w');

% ---------------------------------------------------------
% (a) 图 Y(a): 面积演变 (双Y轴高级版)
% ---------------------------------------------------------
ax1 = subplot(1, 2, 1);
hold(ax1, 'on'); 

% 仅保留水平网格线，且设为极浅的灰色
ygrid = yline(ax1, 0, 'Color', 'none'); 
grid(ax1, 'on');
set(ax1, 'XGrid', 'off', 'YGrid', 'on', 'GridLineStyle', '-', 'GridColor', [0.9 0.9 0.9], 'GridAlpha', 1);

yyaxis(ax1, 'left');
b1 = bar(years, agg_gain_area, 0.6, 'FaceColor', color_gain, 'EdgeColor', 'none'); 
b2 = bar(years, -agg_loss_area, 0.6, 'FaceColor', color_loss, 'EdgeColor', 'none'); 
ylabel(ax1, '年度变化面积 (km^2)', 'FontSize', 13, 'FontWeight', 'bold', 'Color', 'k');
ax1.YAxis(1).Color = 'k'; 
ax1.YAxis(1).Exponent = 0; % 【核心】强制关闭左侧科学计数法

yline(ax1, 0, 'k-', 'LineWidth', 1.5); % 粗基准线

% 如果你修复了数据，这里的极值就不会是 10^-4 了
y_left_max = max(abs(agg_gain_area)) * 1.3 + 1e-9; 
y_left_min = -max(abs(agg_loss_area)) * 1.5 - 1e-9; 
ylim(ax1, [y_left_min, y_left_max]);

yyaxis(ax1, 'right');
l1 = plot(years, agg_total_area, '-o', 'LineWidth', 2.5, 'MarkerSize', 7, ...
    'Color', color_total, 'MarkerFaceColor', color_total, 'MarkerEdgeColor', 'w');
l2 = plot(years, agg_net_area, '-s', 'LineWidth', 2.5, 'MarkerSize', 7, ...
    'Color', color_net, 'MarkerFaceColor', color_net, 'MarkerEdgeColor', 'w');
ylabel(ax1, '累计 / 净增长面积 (km^2)', 'FontSize', 13, 'FontWeight', 'bold', 'Color', 'k');
ax1.YAxis(2).Color = 'k';
ax1.YAxis(2).Exponent = 0; % 【核心】强制关闭右侧科学计数法

ylim(ax1, [0, max(agg_total_area) * 1.15 + 1e-9]);

title(ax1, '(a) 2017–2024年全国光伏面积双向对冲与演变趋势', 'FontSize', 15, 'FontWeight', 'bold');
xlabel(ax1, '观测年份', 'FontSize', 13, 'FontWeight', 'bold');
xlim(ax1, [2016.4, 2024.6]);
set(ax1, 'XTick', years, 'LineWidth', 1.2, 'TickDir', 'out', 'Box', 'off');

% 图例高级化：无边框，紧凑
legend([b1, b2, l1, l2], {'新增扩张面积', '退役收缩面积', '总覆盖面积', '净增长面积'}, ...
    'Location', 'northwest', 'FontSize', 11, 'Box', 'off');

% ---------------------------------------------------------
% (b) 图 Y(b): 寿命结构直方图 (渐变色高级版)
% ---------------------------------------------------------
ax2 = subplot(1, 2, 2);
hold(ax2, 'on'); 

grid(ax2, 'on');
set(ax2, 'XGrid', 'off', 'YGrid', 'on', 'GridLineStyle', '-', 'GridColor', [0.9 0.9 0.9], 'GridAlpha', 1);

c_start = [0.17, 0.35, 0.58]; % 深海蓝
c_end   = [0.65, 0.81, 0.89]; % 浅天蓝

for i = 1:8
    c_ratio = (i-1)/7;
    curr_color = c_start * (1 - c_ratio) + c_end * c_ratio;
    bar(ax2, lifespans(i), agg_lifespan_area(i), 0.65, 'FaceColor', curr_color, 'EdgeColor', 'none');
    
    % 如果面积接近于0，则不显示标签，避免图表上全是 "0.0" 的乱象
    if agg_lifespan_area(i) > max(agg_lifespan_area)*0.01
        text(lifespans(i), agg_lifespan_area(i) + max(agg_lifespan_area)*0.02, ...
            sprintf('%.1f', agg_lifespan_area(i)), ...
            'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom', ...
            'FontSize', 11, 'FontWeight', 'bold', 'Color', [0.2 0.2 0.2]);
    end
end

ylabel(ax2, '现存覆盖面积 (km^2)', 'FontSize', 13, 'FontWeight', 'bold', 'Color', 'k');
xlabel(ax2, '光伏阵列存续时长 (年)', 'FontSize', 13, 'FontWeight', 'bold');
title(ax2, '(b) 2024年全国存量光伏电站役龄结构', 'FontSize', 15, 'FontWeight', 'bold');

xlim(ax2, [0.4, 8.6]);
ylim(ax2, [0, max(agg_lifespan_area) * 1.15 + 1e-9]);
set(ax2, 'XTick', 1:8, 'XTickLabel', {'1年','2年','3年','4年','5年','6年','7年','≥8年'}, ...
    'LineWidth', 1.2, 'TickDir', 'out', 'Box', 'off');
ax2.YAxis.Exponent = 0; % 关闭科学计数法

% ---------------------------------------------------------
% 全局设定与导出
% ---------------------------------------------------------
% 英文用 Arial，中文用等线/黑体 (若无Arial则默认)
set(findall(fig, '-property', 'FontName'), 'FontName', 'Arial');

out_pic = fullfile(base_output_dir, 'FigY_全国光伏面积演变与存续寿命结构图_顶刊版.png');
% 使用内边距紧凑模式导出
exportgraphics(fig, out_pic, 'Resolution', 600, 'BackgroundColor', 'w');
fprintf('✅ 顶刊级组合图表已成功导出至: %s\n', out_pic);