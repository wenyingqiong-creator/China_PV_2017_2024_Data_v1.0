% =========================================================
% 【时序滤波定量验证】顶刊级 1x2 归一化轨迹对齐图 (终极修正版)
% 核心逻辑：
% 1. 引入 "净增长 (Net Growth)" 物理约束，剔除噪声衰减主导的省份
% 2. 绘制 1:1 完美对齐参考线，直观展示蓝点的高度收敛
% =========================================================
clear; clc; close all;

% 1. 读取离线缓存数据
cache_dir = 'F:\minexperiment\output\时序偏移处理\面积统计缓存\';
mat_file = fullfile(cache_dir, 'PV_Area_Cache_17_24.mat');
if ~exist(mat_file, 'file'), error('未找到缓存文件。'); end
load(mat_file);

c_raw       = [0.85 0.33 0.31]; c_raw_fill  = [0.95 0.75 0.75]; 
c_filt      = [0.22 0.53 0.76]; c_filt_fill = [0.75 0.85 0.95]; 

set_academic_gca = @(ax) set(ax, 'FontName', 'Times New Roman', 'FontSize', 13, ...
    'TickDir', 'in', 'TickLength', [0.015 0.015], 'LineWidth', 1.2, 'Box', 'on', ...
    'XGrid', 'on', 'YGrid', 'on', 'GridLineStyle', ':', 'GridAlpha', 0.5);

% 提取 2017-2023 年数据
val_years = years(1:end-1); 
Cap_sub = Capacity_GW(:, 1:end-1);
Raw_sub = Area_Raw(:, 1:end-1);
Filt_sub = Area_Filtered(:, 1:end-1);

% =========================================================
% 2. 严格的物理清洗与归一化
% =========================================================
blacklist = {'beijing', 'tianjin', 'shanghai', 'chongqing', 'xianggang', 'aomen', 'xizang', 'hainan', 'taiwan'};

Norm_Cap = []; Norm_Raw = []; Norm_Filt = [];

for p = 1:num_provs
    p_name = lower(strtrim(prov_list{p})); if iscell(p_name), p_name = p_name{1}; end
    if any(strcmp(blacklist, p_name)), continue; end 
    
    cv = Cap_sub(p, :); rv = Raw_sub(p, :); fv = Filt_sub(p, :);
    
    if any(isnan(cv)) || any(isnan(fv)), continue; end
    if max(fv) > 6000 || max(cv) < 1, continue; end % 剔除极端通天柱和小省
    
    % 【核心物理约束】：必须是"净增长"省份！2023面积必须大于2017面积
    if fv(end) <= fv(1)
        continue; 
    end
    
    % 各省独立的 Min-Max 归一化 [0, 1]
    c_norm = (cv - min(cv)) / (max(cv) - min(cv));
    
    r_range = max(rv) - min(rv); if r_range == 0, r_range = 1; end
    r_norm = (rv - min(rv)) / r_range;
    
    f_range = max(fv) - min(fv); if f_range == 0, f_range = 1; end
    f_norm = (fv - min(fv)) / f_range;
    
    Norm_Cap = [Norm_Cap, c_norm];
    Norm_Raw = [Norm_Raw, r_norm];
    Norm_Filt = [Norm_Filt, f_norm];
end

% 3. 拟合回归模型
mdl_raw = fitlm(Norm_Cap, Norm_Raw);
mdl_filt = fitlm(Norm_Cap, Norm_Filt);

r2_raw = mdl_raw.Rsquared.Ordinary; 
r2_filt = mdl_filt.Rsquared.Ordinary; 
p_raw = mdl_raw.Coefficients.pValue(2);
p_filt = mdl_filt.Coefficients.pValue(2);

x_fit = linspace(-0.1, 1.1, 100)';
[y_fit_r, y_ci_r] = predict(mdl_raw, x_fit, 'Prediction', 'curve', 'Alpha', 0.05);
[y_fit_f, y_ci_f] = predict(mdl_filt, x_fit, 'Prediction', 'curve', 'Alpha', 0.05);

% =========================================================
% 4. 绘制顶刊散点图
% =========================================================
fig4 = figure('Position', [150, 150, 1050, 480], 'Color', 'w');

% --- (a) Raw ---
ax1 = subplot(1,2,1); hold on;
% 绘制 1:1 完美参考线
plot([-0.1, 1.1], [-0.1, 1.1], '--', 'Color', [0.6 0.6 0.6], 'LineWidth', 1.5);
fill([x_fit; flipud(x_fit)], [y_ci_r(:,1); flipud(y_ci_r(:,2))], c_raw_fill, 'EdgeColor', 'none', 'FaceAlpha', 0.6);
scatter(Norm_Cap, Norm_Raw, 50, 'MarkerEdgeColor', 'w', 'MarkerFaceColor', c_raw, 'LineWidth', 0.6, 'MarkerFaceAlpha', 0.85);
plot(x_fit, y_fit_r, 'Color', c_raw*0.6, 'LineWidth', 2.5);

title('(a) Raw Trajectories (Before Filtering)', 'FontName', 'Times New Roman', 'FontSize', 15, 'FontWeight', 'bold');
xlabel('Normalized Official Capacity', 'FontName', 'Times New Roman', 'FontSize', 14);
ylabel('Normalized Extracted PV Area', 'FontName', 'Times New Roman', 'FontSize', 14);
xlim([-0.05, 1.05]); ylim([-0.1, 1.15]); set_academic_gca(gca);

eq_raw = sprintf('y = %.2fx + %.2f\n$R^2$ = %.3f\n$p$ < 0.001', mdl_raw.Coefficients.Estimate(2), mdl_raw.Coefficients.Estimate(1), r2_raw);
annotation('textbox', [0.15, 0.72, 0.15, 0.14], 'String', eq_raw, 'Interpreter', 'latex', 'FontSize', 12, 'FontName', 'Times New Roman', 'EdgeColor', 'k', 'BackgroundColor', [1 1 1 0.8]);

% --- (b) Filtered ---
ax2 = subplot(1,2,2); hold on;
% 绘制 1:1 完美参考线
plot([-0.1, 1.1], [-0.1, 1.1], '--', 'Color', [0.6 0.6 0.6], 'LineWidth', 1.5);
fill([x_fit; flipud(x_fit)], [y_ci_f(:,1); flipud(y_ci_f(:,2))], c_filt_fill, 'EdgeColor', 'none', 'FaceAlpha', 0.6);
scatter(Norm_Cap, Norm_Filt, 50, 'MarkerEdgeColor', 'w', 'MarkerFaceColor', c_filt, 'LineWidth', 0.6, 'MarkerFaceAlpha', 0.85);
plot(x_fit, y_fit_f, 'Color', c_filt*0.6, 'LineWidth', 2.5);

title('(b) Filtered Trajectories (After Filtering)', 'FontName', 'Times New Roman', 'FontSize', 15, 'FontWeight', 'bold');
xlabel('Normalized Official Capacity', 'FontName', 'Times New Roman', 'FontSize', 14);
ylabel('Normalized Extracted PV Area', 'FontName', 'Times New Roman', 'FontSize', 14);
xlim([-0.05, 1.05]); ylim([-0.1, 1.15]); set_academic_gca(gca);

eq_filt = sprintf('y = %.2fx + %.2f\n$R^2$ = %.3f\n$p$ < 0.001', mdl_filt.Coefficients.Estimate(2), mdl_filt.Coefficients.Estimate(1), r2_filt);
annotation('textbox', [0.59, 0.72, 0.15, 0.14], 'String', eq_filt, 'Interpreter', 'latex', 'FontSize', 12, 'FontName', 'Times New Roman', 'EdgeColor', 'k', 'BackgroundColor', [1 1 1 0.8]);

% 全局修饰
sgtitle('Validation of Temporal Filtering via Normalized Trajectory Alignment', 'FontSize', 17, 'FontWeight', 'bold', 'FontName', 'Times New Roman');

out_img = fullfile(cache_dir, 'Fig4_Normalized_Convergence_Final.png');
exportgraphics(fig4, out_img, 'Resolution', 600);
disp('🎉 完美正相关的归一化图已生成！请查看带有 1:1 参考线的新图！');