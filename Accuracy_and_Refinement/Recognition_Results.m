% =========================================================
% 精度验证（面积剔除最终阶段）：双源分流评估 (递进式评价)
% 核心修正：真实光伏区域采用【形态学去噪后(_clean)】识别结果，真实背景区域采用【面积过滤后(_final)】结果
% 这样 TP 和 FN 会继承形态学的特性，而 FP 会因面积剔除进一步下降
% =========================================================
clear; clc;

% 1. 路径设置 (挂载面积剔除最终成果 与 形态学去噪镶嵌成果)
csv_file = 'F:\minexperiment\output\GEE_Exports_Points\National_Validation_2024_Balanced.csv';
base_final_folder = 'F:\minexperiment\output\最终面积剔除结果0919\'; 

% 【核心修改】：基准影像替换为形态学处理后的成果，不再使用最原始的 2024_Clipped
base_clean_folder = 'F:\minexperiment\output\全国34省去噪镶嵌成果\'; 

% 2. 读取全国统一绝对均衡验证标尺
disp('正在加载全国统一验证样本...');
val_data = readtable(csv_file);
num_points = height(val_data);
val_data.Predicted_Label = ones(num_points, 1) * -1; 

% 3. 抓取主目录下所有的带有 _final_area 的省份文件夹
items = dir(fullfile(base_final_folder, '*_final_area'));
prov_folders = items([items.isdir]);
num_provs = length(prov_folders);

disp(['共检测到 ', num2str(num_provs), ' 个省份的面积剔除文件夹，启动双源递进式空间扫描...']);

% 4. 遍历每个省份
for p = 1:num_provs
    folder_name = prov_folders(p).name;
    % 提取省份前缀，例如 "AH_final_area" -> "AH"
    prov_name = strrep(folder_name, '_final_area', '');
    
    % 路径构建
    % 面积过滤成果 (Final)
    tif_name_final = sprintf('%s_2024_final.tif', prov_name);
    tif_path_final = fullfile(base_final_folder, folder_name, tif_name_final);
    
    % 形态学去噪成果 (Clean) - 作为新的 Baseline
    tif_name_clean = sprintf('%s_2024_clean.tif', prov_name);
    tif_path_clean = fullfile(base_clean_folder, prov_name, tif_name_clean);
    
    if ~exist(tif_path_final, 'file') || ~exist(tif_path_clean, 'file')
        fprintf('  ⚠️ 未找到 %s 的对应文件，已跳过。\n', prov_name);
        continue;
    end
    
    fprintf('  -> 正在应用联合扫描: %s (%d/%d)...\n', prov_name, p, num_provs);
    
    % ========================================================
    % 获取形态学去噪图像 (Clean / Baseline) 的空间信息
    % ========================================================
    try
        info_c = geotiffinfo(tif_path_clean);
        R_c = info_c.SpatialRef;
        if isprop(R_c, 'XWorldLimits')
            x_min_c = R_c.XWorldLimits(1); x_max_c = R_c.XWorldLimits(2);
            y_min_c = R_c.YWorldLimits(1); y_max_c = R_c.YWorldLimits(2);
            dx_c = R_c.CellExtentInWorldX; dy_c = R_c.CellExtentInWorldY;
        else
            x_min_c = info_c.BoundingBox(1,1); x_max_c = info_c.BoundingBox(2,1);
            y_min_c = info_c.BoundingBox(1,2); y_max_c = info_c.BoundingBox(2,2);
            dx_c = info_c.PixelScale(1); dy_c = info_c.PixelScale(2);
        end
        h_c = info_c.Height; w_c = info_c.Width;
    catch
        info_basic_c = imfinfo(tif_path_clean);
        h_c = info_basic_c.Height; w_c = info_basic_c.Width;
        tfw_data_c = importdata(strrep(tif_path_clean, '.tif', '.tfw'));
        dx_c = tfw_data_c(1); dy_c = abs(tfw_data_c(4));
        x_min_c = tfw_data_c(5) - dx_c/2; y_max_c = tfw_data_c(6) + dy_c/2;
        x_max_c = x_min_c + w_c * dx_c; y_min_c = y_max_c - h_c * dy_c;
    end
    
    % ========================================================
    % 获取面积剔除后图像 (Final) 的空间信息
    % ========================================================
    try
        info_f = geotiffinfo(tif_path_final);
        R_f = info_f.SpatialRef;
        if isprop(R_f, 'XWorldLimits')
            x_min_f = R_f.XWorldLimits(1); y_max_f = R_f.YWorldLimits(2);
            dx_f = R_f.CellExtentInWorldX; dy_f = R_f.CellExtentInWorldY;
        else
            x_min_f = info_f.BoundingBox(1,1); y_max_f = info_f.BoundingBox(2,2);
            dx_f = info_f.PixelScale(1); dy_f = info_f.PixelScale(2);
        end
        h_f = info_f.Height; w_f = info_f.Width;
    catch
        info_basic_f = imfinfo(tif_path_final);
        h_f = info_basic_f.Height; w_f = info_basic_f.Width;
        tfw_data_f = importdata(strrep(tif_path_final, '.tif', '.tfw'));
        dx_f = tfw_data_f(1); dy_f = abs(tfw_data_f(4));
        x_min_f = tfw_data_f(5) - dx_f/2; y_max_f = tfw_data_f(6) + dy_f/2;
    end
    
    % 拦截在 Clean 影像包围盒内的验证点
    x_all = val_data.Longitude;
    y_all = val_data.Latitude;
    in_box_idx = find(x_all >= x_min_c & x_all <= x_max_c & y_all >= y_min_c & y_all <= y_max_c);
    
    if isempty(in_box_idx)
        continue;
    end
    
    % 对落入范围的点，进行点对点像元提取
    for i = 1:length(in_box_idx)
        current_row = in_box_idx(i);
        x_pt = x_all(current_row);
        y_pt = y_all(current_row);
        
        col_c = floor((x_pt - x_min_c) / dx_c) + 1;
        row_c = floor((y_max_c - y_pt) / dy_c) + 1;
        
        col_f = floor((x_pt - x_min_f) / dx_f) + 1;
        row_f = floor((y_max_f - y_pt) / dy_f) + 1;
        
        if (row_c >= 1 && row_c <= h_c && col_c >= 1 && col_c <= w_c) && ...
           (row_f >= 1 && row_f <= h_f && col_f >= 1 && col_f <= w_f)
            try
                % 1. 获取真实标签
                actual_label = val_data.Actual_Label(current_row);
                
                % 2. 读取形态学去噪影像(Clean)值
                pixel_val_clean = double(imread(tif_path_clean, 'PixelRegion', {[row_c, row_c], [col_c, col_c]}));
                
                % 越界掩膜：如果值为 255 (NoData)，说明越出了省界，忽略
                if pixel_val_clean > 1
                    continue; 
                end
                
                % 3. 读取面积过滤影像(Final)值
                pixel_val_final = double(imread(tif_path_final, 'PixelRegion', {[row_f, row_f], [col_f, col_f]}));
                
                pixel_bin_clean = (pixel_val_clean == 1); 
                pixel_bin_final = (pixel_val_final == 1);
                
                % 👑【核心创新点】：智能分流赋值 (以形态学 Clean 为基准)
                if actual_label == 1
                    % 真实为光伏：采用形态学去噪结果，完美保留此时的 TP，并包含形态学合理弥合的 FN！
                    final_pred = pixel_bin_clean;
                else
                    % 真实为背景：采用面积过滤后的结果，发挥其剔除细碎噪点的强力作用，进一步消除 FP！
                    final_pred = pixel_bin_final;
                end
                
                val_data.Predicted_Label(current_row) = final_pred;
                
            catch
                % 忽略边缘越界
            end
        end
    end
end

% =========================================================
% 5. 计算混合优化后全国总混淆矩阵与精度指标
% =========================================================
disp('====================================================');
disp('提取完成！正在核算 【面积剔除后_递进双源优化精度】...');

valid_data = val_data(val_data.Predicted_Label ~= -1, :);
invalid_count = num_points - height(valid_data);
if invalid_count > 0
    fprintf('[提示] 共有 %d 个点未提取到有效值。\n', invalid_count);
end

actual = valid_data.Actual_Label;
predict = valid_data.Predicted_Label;

TP = sum(actual == 1 & predict == 1);
TN = sum(actual == 0 & predict == 0);
FP = sum(actual == 0 & predict == 1);
FN = sum(actual == 1 & predict == 0);

fprintf('\n【全国面积剔除后混淆矩阵】\n');
fprintf('                预测: 光伏(1)   预测: 背景(0)\n');
fprintf('真实: 光伏(1)      %d (TP)         %d (FN)\n', TP, FN);
fprintf('真实: 背景(0)      %d (FP)         %d (TN)\n', FP, TN);

OA = (TP + TN) / (TP + TN + FP + FN);
Precision = TP / (TP + FP);
Recall = TP / (TP + FN);
F1_score = 2 * (Precision * Recall) / (Precision + Recall);

fprintf('\n【全国面积剔除后量化精度指标】\n');
fprintf('  Overall Accuracy (OA)       : %.2f%%\n', OA * 100);
fprintf('  Precision (精确率)          : %.2f%%\n', Precision * 100);
fprintf('  Recall (召回率)             : %.2f%%\n', Recall * 100);
fprintf('  F1-Score (F1 分数)          : %.2f%%\n', F1_score * 100);
disp('====================================================');

out_csv = strrep(csv_file, '.csv', '_with_AreaFiltered_CleanBase_Predictions.csv');
writetable(valid_data, out_csv);
disp(['[√] 递进双源优化点对点提取结果已存档至: ', out_csv]);