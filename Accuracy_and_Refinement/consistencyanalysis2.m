0% =========================================================================
% 全国光伏提取结果空间一致性交叉验证 (2018年: 本文 vs Kruitwagen)
% 【修正版】：基于包含率动态过滤 + 消除面积偏倚的宏观统计 (Macro & Median)
% =========================================================================
clear; clc;

%% 1. 基础路径配置
base_dir_mine  = 'F:\minexperiment\output\最终面积剔除结果0925\';
base_dir_kruit = 'F:\minexperiment\对比实验验证\验证数据集\1-3tif\kruitwagen34_aligned\';
nodata_val = 255; 
block_size = 5000; % 分块大小，控制内存

%% 2. 自定义容差缓冲区大小 & 异常省份过滤阈值
buffer_radius = 10; % 10像元容差 (约100-300米)
se_size = buffer_radius * 2 + 1; 
se = strel('square', se_size); 

% 【核心修改】弃用 IoU 过滤，改用单向包含率过滤极端噪声省份 (如港澳台)
valid_inc_threshold = 0.05; 

%% 3. 自动检索所有待处理的省份文件夹
folder_info = dir(fullfile(base_dir_mine, '*_final_area'));
folder_info = folder_info([folder_info.isdir]); 
num_prov = length(folder_info);
fprintf('成功识别到 %d 个省份，启动 2018 年交叉验证 (10 像元容差)...\n', num_prov);
fprintf('启用异常图幅过滤: 单向包含率 >= %.2f\n\n', valid_inc_threshold);

%% 4. 初始化全局统计变量
% {Province, Kruitwagen_IoU, Kruitwagen_Kappa, Kruitwagen_IncRate, TP_Kruit_Pixels, Valid_Status_Kruit}
results_list = cell(num_prov, 6); 
prov_TP_k = zeros(num_prov, 1); prov_FP_k = zeros(num_prov, 1);
prov_FN_k = zeros(num_prov, 1); prov_TN_k = zeros(num_prov, 1); 
prov_IoU_k = zeros(num_prov, 1); prov_Inc_k = zeros(num_prov, 1); % 新增

%% 5. 逐省份分块处理
for i = 1:num_prov
    cur_folder = folder_info(i).name;
    prov_code = regexprep(cur_folder, '_final_area$', '');
    
    % 注意：读取的是 2018 年的本文结果
    file_mine  = fullfile(base_dir_mine, cur_folder, [prov_code, '_2018_final.tif']);
    file_kruit = fullfile(base_dir_kruit, [prov_code, '.tif']);
    
    if ~exist(file_mine, 'file') || ~exist(file_kruit, 'file')
        results_list(i, :) = {prov_code, NaN, NaN, NaN, NaN, 'Missing'};
        continue;
    end
    
    fprintf('[%02d/%02d] 正在处理省份: %s ...\n', i, num_prov, prov_code);
    t_start = tic;
    
    info_m = imfinfo(file_mine);
    info_k = imfinfo(file_kruit);
    
    min_r = min(info_m(1).Height, info_k(1).Height);
    min_c = min(info_m(1).Width,  info_k(1).Width);
    
    tp_k_prov = 0; fp_k_prov = 0; fn_k_prov = 0; tn_k_prov = 0;
    
    for r = 1:block_size:min_r
        r_end = min(r + block_size - 1, min_r);
        for c = 1:block_size:min_c
            c_end = min(c + block_size - 1, min_c);
            
            rr = [r, r_end]; cc = [c, c_end];
            
            b_mine  = imread(file_mine,  'PixelRegion', {rr, cc});
            b_kruit = imread(file_kruit, 'PixelRegion', {rr, cc});
            
            if isnan(nodata_val)
                valid = ~isnan(b_mine) & ~isnan(b_kruit);
            else
                valid = (b_mine ~= nodata_val) & (b_kruit ~= nodata_val);
            end
            
            pv_m = (b_mine == 1) & valid;
            pv_k = (b_kruit == 1) & valid;
            
            % 提取容差缓冲
            pv_m_buf = imdilate(pv_m, se) & valid;
            pv_k_buf = imdilate(pv_k, se) & valid;
            
            total_valid = double(sum(valid, 'all'));
            
            % Kruitwagen 空间指标计算
            cur_tp_k = double(sum(pv_m & pv_k_buf, 'all'));
            cur_fp_k = double(sum(pv_m & ~pv_k_buf, 'all'));
            cur_fn_k = double(sum(~pv_m_buf & pv_k, 'all'));
            cur_tn_k = total_valid - cur_tp_k - cur_fp_k - cur_fn_k;
            
            tp_k_prov = tp_k_prov + cur_tp_k; fp_k_prov = fp_k_prov + cur_fp_k;
            fn_k_prov = fn_k_prov + cur_fn_k; tn_k_prov = tn_k_prov + cur_tn_k;
        end
    end
    
    % --- 计算 Kruit 指标 ---
    n_k = tp_k_prov + fp_k_prov + fn_k_prov + tn_k_prov;
    iou_k = tp_k_prov / max((tp_k_prov + fp_k_prov + fn_k_prov), 1);
    inc_k = tp_k_prov / max((tp_k_prov + fp_k_prov), 1); % 单向包含率
    
    po_k  = (tp_k_prov + tn_k_prov) / max(n_k, 1);
    pe_k  = ((tp_k_prov + fp_k_prov)*(tp_k_prov + fn_k_prov) + (fn_k_prov + tn_k_prov)*(fp_k_prov + tn_k_prov)) / max((n_k^2), 1);
    kappa_k = (po_k - pe_k) / max((1 - pe_k), eps);
    
    % 【核心修改】判定是否为有效省份 (由 IoU 改为 包含率过滤)
    flag_k = 'Valid'; if inc_k < valid_inc_threshold, flag_k = 'Excluded'; end
    
    results_list(i, :) = {prov_code, iou_k, kappa_k, inc_k, tp_k_prov, flag_k};
    
    % 保存至数组
    prov_TP_k(i) = tp_k_prov; prov_FP_k(i) = fp_k_prov; 
    prov_FN_k(i) = fn_k_prov; prov_TN_k(i) = tn_k_prov; 
    prov_IoU_k(i) = iou_k; prov_Inc_k(i) = inc_k;
    
    fprintf('   -> 用时: %.2f 秒 | Kruit IoU: %.4f (包含率: %.2f%%) [%s]\n', ...
        toc(t_start), iou_k, inc_k*100, flag_k);
end

%% 6. 全国综合统计指标
% 【核心修改】基于包含率提取有效省份
valid_idx_k = (prov_Inc_k >= valid_inc_threshold);
num_valid_k = sum(valid_idx_k);

if num_valid_k > 0
    % A. 传统面积加权总计 (Micro-average) - 仅作表格输出记录
    K_sum_TP = sum(prov_TP_k(valid_idx_k)); K_sum_FP = sum(prov_FP_k(valid_idx_k));
    K_sum_FN = sum(prov_FN_k(valid_idx_k)); K_sum_TN = sum(prov_TN_k(valid_idx_k));
    
    N_K_total = K_sum_TP + K_sum_FP + K_sum_FN + K_sum_TN;
    Overall_IoU_K = K_sum_TP / max((K_sum_TP + K_sum_FP + K_sum_FN), 1);
    Overall_Inc_K = K_sum_TP / max((K_sum_TP + K_sum_FP), 1); 
    
    Po_K_total = (K_sum_TP + K_sum_TN) / max(N_K_total, 1);
    Pe_K_total = ((K_sum_TP + K_sum_FP)*(K_sum_TP + K_sum_FN) + (K_sum_FN + K_sum_TN)*(K_sum_FP + K_sum_TN)) / max((N_K_total^2), 1);
    Overall_Kappa_K = (Po_K_total - Pe_K_total) / max((1 - Pe_K_total), eps);
    
    % B. 【新增】消除偏倚的宏观统计 (Macro-average & Median)
    valid_inc_vals = prov_Inc_k(valid_idx_k);
    Macro_Inc_K = mean(valid_inc_vals);
    Median_Inc_K = median(valid_inc_vals);
else
    Overall_IoU_K = 0; Overall_Kappa_K = 0; Overall_Inc_K = 0; K_sum_TP = 0;
    Macro_Inc_K = 0; Median_Inc_K = 0;
end

%% 7. 控制台汇总与输出
fprintf('\n====== 破解面积权重偏倚：全国宏观统计指标 (2018年) ======\n');
fprintf('实际保留有效省份: %d 个\n', num_valid_k);
fprintf('【对比 Kruitwagen (2018)】:\n');
fprintf('   -> 省级宏观平均包含率 (Macro-average) = %.2f%%\n', Macro_Inc_K * 100);
fprintf('   -> 全国省份中位数包含率 (Median)      = %.2f%%\n', Median_Inc_K * 100);

% 生成表格 (为兼容图C散点图代码，确保列名一致)
var_names = {'Province', 'Kruitwagen_IoU', 'Kruitwagen_Kappa', 'Kruitwagen_IncRate', ...
             'TP_Kruit_Pixels', 'Valid_Status_Kruit'};
T_all = cell2table(results_list, 'VariableNames', var_names);
T_all = rmmissing(T_all, 'DataVariables', 'Kruitwagen_IoU'); 

T_summary_row = table({'OVERALL_VALID_CHINA'}, Overall_IoU_K, Overall_Kappa_K, Overall_Inc_K, ...
    K_sum_TP, {'National_Average'}, 'VariableNames', var_names);
T_final = [T_all; T_summary_row];

% 导出为之前指定的 2018 年 CSV 文件名
csv_out_path = fullfile(pwd, 'Table_C_Spatial_Consistency_Filtered_Kruitwagen2018.csv');
writetable(T_final, csv_out_path);
fprintf('\n分析报告已自动导出至: %s\n', csv_out_path);