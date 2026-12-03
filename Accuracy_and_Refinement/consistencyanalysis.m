% =========================================================================
% 全国光伏提取结果空间一致性交叉验证 (含单向包含率 Directional Inclusion Rate)
% =========================================================================
clear; clc;
%% 1. 基础路径配置
base_dir_mine  = 'F:\minexperiment\output\最终面积剔除结果0925\';
base_dir_zhang = 'F:\minexperiment\对比实验验证\验证数据集\1-3tif\zhang34_aligned\';
base_dir_chen  = 'F:\minexperiment\对比实验验证\验证数据集\1-3tif\chen34_aligned\';
nodata_val = 255; 
block_size = 5000; % 分块大小，控制内存

%% 2. 自定义容差缓冲区大小 & 异常省份过滤阈值
buffer_radius = 10; % 10像元容差 (约100-300米)
se_size = buffer_radius * 2 + 1; 
se = strel('square', se_size); 
valid_iou_threshold = 0.10; 

%% 3. 自动检索所有待处理的省份文件夹
folder_info = dir(fullfile(base_dir_mine, '*_final_area'));
folder_info = folder_info([folder_info.isdir]); 
num_prov = length(folder_info);
fprintf('成功识别到 %d 个省份，启用【%d 像元容差】与【异常图幅过滤(IoU>=%.2f)】...\n\n', ...
    num_prov, buffer_radius, valid_iou_threshold);

%% 4. 初始化全局统计变量 (增加了单向包含率 IncRate)
% 共 11 列
results_list = cell(num_prov, 11); 
prov_TP_z = zeros(num_prov, 1); prov_FP_z = zeros(num_prov, 1);
prov_FN_z = zeros(num_prov, 1); prov_TN_z = zeros(num_prov, 1); prov_IoU_z = zeros(num_prov, 1);
prov_TP_c = zeros(num_prov, 1); prov_FP_c = zeros(num_prov, 1);
prov_FN_c = zeros(num_prov, 1); prov_TN_c = zeros(num_prov, 1); prov_IoU_c = zeros(num_prov, 1);

%% 5. 逐省份分块处理
for i = 1:num_prov
    cur_folder = folder_info(i).name;
    prov_code = regexprep(cur_folder, '_final_area$', '');
    
    file_mine  = fullfile(base_dir_mine, cur_folder, [prov_code, '_2020_final.tif']);
    file_zhang = fullfile(base_dir_zhang, [prov_code, '.tif']);
    file_chen  = fullfile(base_dir_chen,  [prov_code, '.tif']);
    
    if ~exist(file_mine, 'file') || ~exist(file_zhang, 'file') || ~exist(file_chen, 'file')
        results_list(i, :) = {prov_code, NaN, NaN, NaN, NaN, NaN, NaN, NaN, NaN, 'Missing', 'Missing'};
        continue;
    end
    
    fprintf('[%02d/%02d] 正在处理省份: %s ...\n', i, num_prov, prov_code);
    t_start = tic;
    
    info_m = imfinfo(file_mine);
    info_z = imfinfo(file_zhang);
    info_c = imfinfo(file_chen);
    
    min_r = min([info_m(1).Height, info_z(1).Height, info_c(1).Height]);
    min_c = min([info_m(1).Width,  info_z(1).Width,  info_c(1).Width]);
    
    tp_z_prov = 0; fp_z_prov = 0; fn_z_prov = 0; tn_z_prov = 0;
    tp_c_prov = 0; fp_c_prov = 0; fn_c_prov = 0; tn_c_prov = 0;
    
    for r = 1:block_size:min_r
        r_end = min(r + block_size - 1, min_r);
        for c = 1:block_size:min_c
            c_end = min(c + block_size - 1, min_c);
            
            rr = [r, r_end]; cc = [c, c_end];
            
            b_mine  = imread(file_mine,  'PixelRegion', {rr, cc});
            b_zhang = imread(file_zhang, 'PixelRegion', {rr, cc});
            b_chen  = imread(file_chen,  'PixelRegion', {rr, cc});
            
            if isnan(nodata_val)
                valid = ~isnan(b_mine) & ~isnan(b_zhang) & ~isnan(b_chen);
            else
                valid = (b_mine ~= nodata_val) & (b_zhang ~= nodata_val) & (b_chen ~= nodata_val);
            end
            
            pv_m = (b_mine == 1) & valid;
            pv_z = (b_zhang == 1) & valid;
            pv_c = (b_chen == 1) & valid;
            
            pv_m_buf = imdilate(pv_m, se) & valid;
            pv_z_buf = imdilate(pv_z, se) & valid;
            pv_c_buf = imdilate(pv_c, se) & valid;
            
            total_valid = double(sum(valid, 'all'));
            
            % Zhang
            cur_tp_z = double(sum(pv_m & pv_z_buf, 'all'));
            cur_fp_z = double(sum(pv_m & ~pv_z_buf, 'all'));
            cur_fn_z = double(sum(~pv_m_buf & pv_z, 'all'));
            cur_tn_z = total_valid - cur_tp_z - cur_fp_z - cur_fn_z;
            
            tp_z_prov = tp_z_prov + cur_tp_z; fp_z_prov = fp_z_prov + cur_fp_z;
            fn_z_prov = fn_z_prov + cur_fn_z; tn_z_prov = tn_z_prov + cur_tn_z;
            
            % Chen
            cur_tp_c = double(sum(pv_m & pv_c_buf, 'all'));
            cur_fp_c = double(sum(pv_m & ~pv_c_buf, 'all'));
            cur_fn_c = double(sum(~pv_m_buf & pv_c, 'all'));
            cur_tn_c = total_valid - cur_tp_c - cur_fp_c - cur_fn_c;
            
            tp_c_prov = tp_c_prov + cur_tp_c; fp_c_prov = fp_c_prov + cur_fp_c;
            fn_c_prov = fn_c_prov + cur_fn_c; tn_c_prov = tn_c_prov + cur_tn_c;
        end
    end
    
    % --- 计算 Zhang 指标 ---
    n_z = tp_z_prov + fp_z_prov + fn_z_prov + tn_z_prov;
    iou_z = tp_z_prov / max((tp_z_prov + fp_z_prov + fn_z_prov), 1);
    inc_z = tp_z_prov / max((tp_z_prov + fp_z_prov), 1); % 【新增】单向包含率
    po_z  = (tp_z_prov + tn_z_prov) / max(n_z, 1);
    pe_z  = ((tp_z_prov + fp_z_prov)*(tp_z_prov + fn_z_prov) + (fn_z_prov + tn_z_prov)*(fp_z_prov + tn_z_prov)) / max((n_z^2), 1);
    kappa_z = (po_z - pe_z) / max((1 - pe_z), eps);
    
    % --- 计算 Chen 指标 ---
    n_c = tp_c_prov + fp_c_prov + fn_c_prov + tn_c_prov;
    iou_c = tp_c_prov / max((tp_c_prov + fp_c_prov + fn_c_prov), 1);
    inc_c = tp_c_prov / max((tp_c_prov + fp_c_prov), 1); % 【新增】单向包含率
    po_c  = (tp_c_prov + tn_c_prov) / max(n_c, 1);
    pe_c  = ((tp_c_prov + fp_c_prov)*(tp_c_prov + fn_c_prov) + (fn_c_prov + tn_c_prov)*(fp_c_prov + tn_c_prov)) / max((n_c^2), 1);
    kappa_c = (po_c - pe_c) / max((1 - pe_c), eps);
    
    % 判定是否为有效省份
    flag_z = 'Valid'; if iou_z < valid_iou_threshold, flag_z = 'Excluded'; end
    flag_c = 'Valid'; if iou_c < valid_iou_threshold, flag_c = 'Excluded'; end
    
    results_list(i, :) = {prov_code, iou_z, kappa_z, inc_z, iou_c, kappa_c, inc_c, tp_z_prov, tp_c_prov, flag_z, flag_c};
    
    % 保存至数组
    prov_TP_z(i) = tp_z_prov; prov_FP_z(i) = fp_z_prov; prov_FN_z(i) = fn_z_prov; prov_TN_z(i) = tn_z_prov; prov_IoU_z(i) = iou_z;
    prov_TP_c(i) = tp_c_prov; prov_FP_c(i) = fp_c_prov; prov_FN_c(i) = fn_c_prov; prov_TN_c(i) = tn_c_prov; prov_IoU_c(i) = iou_c;
    
    fprintf('   -> 用时: %.2f 秒 | Zhang IoU: %.4f (包含率: %.2f%%) | Chen IoU: %.4f (包含率: %.2f%%)\n', ...
        toc(t_start), iou_z, inc_z*100, iou_c, inc_c*100);
end

%% 6. 全国综合统计指标 (动态双重过滤)
% -------- A. 计算 Zhang 2020 全国有效指标 --------
valid_idx_z = (prov_IoU_z >= valid_iou_threshold);
num_valid_z = sum(valid_idx_z);
if num_valid_z > 0
    Z_sum_TP = sum(prov_TP_z(valid_idx_z)); Z_sum_FP = sum(prov_FP_z(valid_idx_z));
    Z_sum_FN = sum(prov_FN_z(valid_idx_z)); Z_sum_TN = sum(prov_TN_z(valid_idx_z));
    
    N_Z_total = Z_sum_TP + Z_sum_FP + Z_sum_FN + Z_sum_TN;
    Overall_IoU_Z = Z_sum_TP / max((Z_sum_TP + Z_sum_FP + Z_sum_FN), 1);
    Overall_Inc_Z = Z_sum_TP / max((Z_sum_TP + Z_sum_FP), 1); % 【新增】全国综合单向包含率
    Po_Z_total = (Z_sum_TP + Z_sum_TN) / max(N_Z_total, 1);
    Pe_Z_total = ((Z_sum_TP + Z_sum_FP)*(Z_sum_TP + Z_sum_FN) + (Z_sum_FN + Z_sum_TN)*(Z_sum_FP + Z_sum_TN)) / max((N_Z_total^2), 1);
    Overall_Kappa_Z = (Po_Z_total - Pe_Z_total) / max((1 - Pe_Z_total), eps);
else
    Overall_IoU_Z = 0; Overall_Kappa_Z = 0; Overall_Inc_Z = 0; Z_sum_TP = 0;
end

% -------- B. 计算 Chen 2020 全国有效指标 --------
valid_idx_c = (prov_IoU_c >= valid_iou_threshold);
num_valid_c = sum(valid_idx_c);
if num_valid_c > 0
    C_sum_TP = sum(prov_TP_c(valid_idx_c)); C_sum_FP = sum(prov_FP_c(valid_idx_c));
    C_sum_FN = sum(prov_FN_c(valid_idx_c)); C_sum_TN = sum(prov_TN_c(valid_idx_c));
    
    N_C_total = C_sum_TP + C_sum_FP + C_sum_FN + C_sum_TN;
    Overall_IoU_C = C_sum_TP / max((C_sum_TP + C_sum_FP + C_sum_FN), 1);
    Overall_Inc_C = C_sum_TP / max((C_sum_TP + C_sum_FP), 1); % 【新增】全国综合单向包含率
    Po_C_total = (C_sum_TP + C_sum_TN) / max(N_C_total, 1);
    Pe_C_total = ((C_sum_TP + C_sum_FP)*(C_sum_TP + C_sum_FN) + (C_sum_FN + C_sum_TN)*(C_sum_FP + C_sum_TN)) / max((N_C_total^2), 1);
    Overall_Kappa_C = (Po_C_total - Pe_C_total) / max((1 - Pe_C_total), eps);
else
    Overall_IoU_C = 0; Overall_Kappa_C = 0; Overall_Inc_C = 0; C_sum_TP = 0;
end

%% 7. 控制台汇总与输出
fprintf('\n================== 交叉验证整体评估结果 (2020年 容差+过滤修正版) ==================\n');
fprintf('【对比 Zhang (2020)】: 全国加权 容差IoU = %.4f | 包含率 = %.2f%% | Kappa = %.4f\n', Overall_IoU_Z, Overall_Inc_Z*100, Overall_Kappa_Z);
fprintf('【对比 Chen  (2020)】: 全国加权 容差IoU = %.4f | 包含率 = %.2f%% | Kappa = %.4f\n', Overall_IoU_C, Overall_Inc_C*100, Overall_Kappa_C);

% 生成表格 (共 11 列)
var_names = {'Province', 'Zhang_IoU', 'Zhang_Kappa', 'Zhang_IncRate', ...
             'Chen_IoU', 'Chen_Kappa', 'Chen_IncRate', ...
             'TP_Zhang_Pixels', 'TP_Chen_Pixels', 'Valid_Status_Zhang', 'Valid_Status_Chen'};
T_all = cell2table(results_list, 'VariableNames', var_names);
T_all = rmmissing(T_all, 'DataVariables', 'Zhang_IoU'); 

T_summary_row = table({'OVERALL_VALID_CHINA'}, Overall_IoU_Z, Overall_Kappa_Z, Overall_Inc_Z, ...
    Overall_IoU_C, Overall_Kappa_C, Overall_Inc_C, Z_sum_TP, C_sum_TP, {'National_Average'}, {'National_Average'}, ...
    'VariableNames', var_names);
T_final = [T_all; T_summary_row];

csv_out_path = fullfile(pwd, 'Table_C_Spatial_Consistency_Filtered_2020.csv');
writetable(T_final, csv_out_path);
fprintf('分析报告已自动导出至: %s\n', csv_out_path);