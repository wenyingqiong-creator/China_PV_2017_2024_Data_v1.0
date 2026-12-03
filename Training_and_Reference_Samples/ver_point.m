% =========================================================
% 全国统一验证标尺构建：空间抽样 + 严格类别均衡化
% =========================================================
clear; clc;

% 1. 路径设置 (请修改为您实际的文件夹路径)
folder_path = 'F:\minexperiment\output\GEE_Exports_Points\'; 
output_file = 'F:\minexperiment\output\GEE_Exports_Points\National_Validation_2024_Balanced.csv';

% 2. 检索并合并所有 CSV 文件
csv_files = dir(fullfile(folder_path, '*.csv'));
num_files = length(csv_files);
disp(['共检测到 ', num2str(num_files), ' 个 CSV 文件准备合并...']);

all_data = table();
for i = 1:num_files
    file_name = fullfile(folder_path, csv_files(i).name);
    try
        temp_table = readtable(file_name);
        all_data = [all_data; temp_table];
    catch
        fprintf('警告: 无法读取文件 %s\n', csv_files(i).name);
    end
end
disp(['合并完成！合并前的总数据量为: ', num2str(height(all_data)), ' 个点。']);

% =========================================================
% 3. 第一阶段：基于经纬度网格的空间稀疏化去重
% =========================================================
disp('正在进行基于经纬度网格的空间稀疏化去重...');
grid_size = 0.001; % 网格大小

grid_lon = round(all_data.Longitude / grid_size) * grid_size;
grid_lat = round(all_data.Latitude / grid_size) * grid_size;

all_data.Grid_Lon = grid_lon;
all_data.Grid_Lat = grid_lat;

% 联合去重
[~, unique_idx, ~] = unique(all_data(:, {'Grid_Lon', 'Grid_Lat', 'Actual_Label'}), 'rows', 'stable');
filtered_data = all_data(unique_idx, :);

filtered_data.Grid_Lon = [];
filtered_data.Grid_Lat = [];

% =========================================================
% 4. 第二阶段：严格类别均衡化 (多数类欠采样)
% =========================================================
disp('正在执行类别均衡化处理...');

% 分离正负样本
pos_data = filtered_data(filtered_data.Actual_Label == 1, :);
neg_data = filtered_data(filtered_data.Actual_Label == 0, :);

num_pos = height(pos_data);
num_neg = height(neg_data);

% 确定短板数量，作为双向对齐的基准
min_count = min(num_pos, num_neg);

% 设置随机种子，保证每次运行抽样的结果绝对一致（极其重要）
rng(42); 

% 对多数类进行随机抽样削减
if num_pos > num_neg
    idx = randperm(num_pos, min_count);
    pos_data = pos_data(idx, :);
elseif num_neg > num_pos
    idx = randperm(num_neg, min_count);
    neg_data = neg_data(idx, :);
end

% 重新合并正负样本，并彻底打乱顺序，防止后续读取产生排序偏差
final_balanced_data = [pos_data; neg_data];
final_balanced_data = final_balanced_data(randperm(height(final_balanced_data)), :);

% =========================================================
% 5. 结果统计与导出
% =========================================================
disp('================ 最终抽样与均衡结果 ================');
disp(['最终保留的全国绝对均衡样本数: ', num2str(height(final_balanced_data)), ' 个点。']);
disp(['其中，光伏正样本 (1): ', num2str(height(pos_data)), ' 个']);
disp(['其中，背景负样本 (0): ', num2str(height(neg_data)), ' 个']);
disp('====================================================');

writetable(final_balanced_data, output_file);
disp(['[√] 全国统一绝对均衡验证标尺已成功保存至: ', output_file]);