% =========================================================
% 光伏时序数据后处理：单省份（澳门）提取与调试版
% 修复了 NoData 膨胀导致背景全为 1 的 Bug
% =========================================================
clear; clc;

% 1. 基础路径与参数设置 (请确保路径一致)
base_dir = 'F:\minexperiment\output\';
years = 2017:2024;
num_years = length(years);
prov_name = 'aomen'; % 锁定单独处理的省份

fprintf('\n=========================================================\n');
fprintf('>>> 正在单独处理省份: %s <<<\n', prov_name);
fprintf('=========================================================\n');

% 动态设置输出路径
out_base_dir = fullfile(base_dir, '时序偏移处理', [prov_name, '_tiles']);

% 2. 解析空间参考信息 (以 2017 年为基准)
disp('正在解析空间参考信息...');
ref_file = fullfile(base_dir, sprintf('%d_Clipped', years(1)), [prov_name, '.tif']);

if ~exist(ref_file, 'file')
    error('未找到参考文件: %s\n请检查路径或文件名是否正确。', ref_file);
end

info = geotiffinfo(ref_file);
R = info.SpatialRef;
total_rows = info.Height;
total_cols = info.Width;

% 提取像元分辨率及左上角原点坐标
if isprop(R, 'CellExtentInWorldX')
    dx = R.CellExtentInWorldX; dy = -R.CellExtentInWorldY;
    x0 = R.XWorldLimits(1) + dx/2; y0 = R.YWorldLimits(2) + dy/2;
else
    dx = R.CellExtentInLongitude; dy = -R.CellExtentInLatitude;
    x0 = R.LongitudeLimits(1) + dx/2; y0 = R.LatitudeLimits(2) + dy/2;
end

% 按年份创建独立的输出文件夹
for i = 1:num_years
    year_dir = fullfile(out_base_dir, num2str(years(i)));
    if ~exist(year_dir, 'dir'), mkdir(year_dir); end
end

% 3. 定义分块策略
block_size = 5000; 
num_blocks_r = ceil(total_rows / block_size);
num_blocks_c = ceil(total_cols / block_size);
disp(['当前省份影像总尺寸: ', num2str(total_rows), ' x ', num2str(total_cols)]);
disp(['总计分为 ', num2str(num_blocks_r * num_blocks_c), ' 个区块进行计算...']);

total_pv_before = 0;
total_pv_after = 0;

% 4. 核心分块流式处理
for r = 1:num_blocks_r
    for c = 1:num_blocks_c
        r_start = (r-1)*block_size + 1; r_end = min(r*block_size, total_rows);
        c_start = (c-1)*block_size + 1; c_end = min(c*block_size, total_cols);
        
        fprintf('正在处理区块: 行 %d/%d, 列 %d/%d...\n', r, num_blocks_r, c, num_blocks_c);
        
        expected_rows = r_end - r_start + 1;
        expected_cols = c_end - c_start + 1;
        block_V = zeros(expected_rows, expected_cols, num_years, 'int8');
        
        % ---------------------------------------------------
        % 核心修复点：使用严格等于判定，规避 NoData(255) 带来的误判
        % ---------------------------------------------------
        for i = 1:num_years
            file_path = fullfile(base_dir, sprintf('%d_Clipped', years(i)), [prov_name, '.tif']);
            try
                block_img = imread(file_path, 'PixelRegion', {[r_start, r_end], [c_start, c_end]});
                [actual_r, actual_c] = size(block_img);
                
                % 【修改此处】：只有明确值为 1 的像元才认定为光伏
                block_V(1:actual_r, 1:actual_c, i) = int8(block_img == 1); 
                
            catch
                % 忽略异常，保持背景为 0
            end
        end
        
        pv_count_before = sum(block_V(:));
        total_pv_before = total_pv_before + pv_count_before;
        
        % ===================================================
        % --- 时序滤波核心逻辑 ---
        % ===================================================
        
        % (1) 滑动窗口：填补断点
        for t = 2:(num_years-1)
            fill_mask = (block_V(:,:,t-1) == 1) & (block_V(:,:,t+1) == 1) & (block_V(:,:,t) == 0);
            temp = block_V(:,:,t); temp(fill_mask) = 1; block_V(:,:,t) = temp;
        end
        
        % (2) 滑动窗口：剔除内部孤立闪烁噪点
        for t = 2:(num_years-1)
            iso_mask = (block_V(:,:,t-1) == 0) & (block_V(:,:,t+1) == 0) & (block_V(:,:,t) == 1);
            temp = block_V(:,:,t); temp(iso_mask) = 0; block_V(:,:,t) = temp;
        end
        
        % (3) 全局生命周期过滤 + 双向边界豁免
        sum_V = sum(block_V, 3);
        internal_mask = (block_V(:,:,1) == 0) & (block_V(:,:,num_years) == 0);
        remove_mask = (sum_V <= 2) & internal_mask;
        
        for t = 1:num_years
            temp = block_V(:,:,t); temp(remove_mask) = 0; block_V(:,:,t) = temp;
        end
        % ===================================================
        
        pv_count_after = sum(block_V(:));
        total_pv_after = total_pv_after + pv_count_after;
        
        % --- 导出当前区块 ---
        block_x0 = x0 + (c_start - 1) * dx;
        block_y0 = y0 + (r_start - 1) * dy;
        
        for i = 1:num_years
            year_dir = fullfile(out_base_dir, num2str(years(i)));
            out_name_base = sprintf('%s_%d_r%d_c%d', prov_name, years(i), r, c);
            
            % 将二值化矩阵写出，背景将统一为 0 (黑色)，光伏为 1 (若存在)
            imwrite(uint8(block_V(:,:,i)), fullfile(year_dir, [out_name_base, '.tif']));
            
            fid = fopen(fullfile(year_dir, [out_name_base, '.tfw']), 'w');
            fprintf(fid, '%f\n%f\n%f\n%f\n%f\n%f\n', dx, 0, 0, dy, block_x0, block_y0);
            fclose(fid);
        end
    end
end

fprintf('\n--- 诊断信息 ---\n');
fprintf('滤波前 aomen 8年总计识别到的光伏像素: %d\n', total_pv_before);
fprintf('滤波后 aomen 8年总计保留的光伏像素: %d\n', total_pv_after);
disp(['[√] 省份 ', prov_name, ' 单独处理完毕！']);