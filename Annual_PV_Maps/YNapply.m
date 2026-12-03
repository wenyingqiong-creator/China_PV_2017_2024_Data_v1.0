% =========================================================================
% 光伏长时序后处理：形态学开闭运算 + 局部空间密度联合滤波 (云南单省份补漏版)
% =========================================================================
clear; clc;
% 1. 基础路径设置
base_dir = 'F:\minexperiment\output\';
process_dir = fullfile(base_dir, '时序偏移处理'); % 所有 _8 文件夹所在的主目录
noise_dir = fullfile(base_dir, '噪点处理');       % 输出的主目录
years = 2017:2024;

% 2. 滤波核心参数配置 (与全国大循环保持完全一致)
% --- A. 形态学参数 ---
se_open = strel('square', 5);    
se_close = strel('square', 3);   
% --- B. 空间密度滤波参数 ---
window_size = 101;               
min_density = 0.02;              
kernel = ones(window_size) / (window_size^2); 
% --- C. 核心分块与缓冲参数 ---
pad = 55;            
block_size = 10000; 

% 3. 锁定云南省专属目标
prov_name = 'YN';
folder_name = 'YN_8';

fprintf('=======================================================\n');
fprintf('>>> 正在执行查漏补缺：专属处理省份 %s <<<\n', prov_name);
fprintf('=======================================================\n');

% 动态设置输入和输出路径
input_folder = fullfile(process_dir, folder_name);
output_tiles_folder = fullfile(noise_dir, [prov_name, '_final_tiles']);

if ~exist(output_tiles_folder, 'dir')
    mkdir(output_tiles_folder);
end

% 4. 循环处理云南省的各个年份
for i = 1:length(years)
    year = years(i);
    input_file = fullfile(input_folder, sprintf('%s_%d.tif', prov_name, year));
    
    if ~exist(input_file, 'file')
        fprintf('  ⚠️ 未找到文件: %s，已跳过。\n', input_file);
        continue;
    end
    
    fprintf('  [%d 年] 正在加载空间参考并执行联合流式去噪...\n', year);
    info = geotiffinfo(input_file);
    R = info.SpatialRef;
    total_rows = info.Height;
    total_cols = info.Width;
    
    % 提取像元分辨率及原点坐标
    if isprop(R, 'CellExtentInWorldX')
        dx = R.CellExtentInWorldX; dy = -R.CellExtentInWorldY;
        x0 = R.XWorldLimits(1) + dx/2; y0 = R.YWorldLimits(2) + dy/2;
    else
        dx = R.CellExtentInLongitude; dy = -R.CellExtentInLatitude;
        x0 = R.LongitudeLimits(1) + dx/2; y0 = R.LatitudeLimits(2) + dy/2;
    end
    
    num_blocks_r = ceil(total_rows / block_size);
    num_blocks_c = ceil(total_cols / block_size);
    
    % 5. 逐块读取与处理
    for r = 1:num_blocks_r
        for c = 1:num_blocks_c
            % 计算当前块的核心物理边界
            r_start = (r-1)*block_size + 1; r_end = min(r*block_size, total_rows);
            c_start = (c-1)*block_size + 1; c_end = min(c*block_size, total_cols);
            
            % 计算【带安全缓冲】的实际读取边界
            read_r_start = max(1, r_start - pad); read_r_end = min(total_rows, r_end + pad);
            read_c_start = max(1, c_start - pad); read_c_end = min(total_cols, c_end + pad);
            
            % 定向读取特定区域并二值化
            block = imread(input_file, 'PixelRegion', {[read_r_start, read_r_end], [read_c_start, read_c_end]});
            bw = block > 0;
            clear block; 
            
            % =====================================================
            % 核心净化波次
            % =====================================================
            % 流程一：空间形态学滤波
            bw_morph = imopen(bw, se_open);
            bw_morph = imclose(bw_morph, se_close);
            clear bw;
            
            % 流程二：局部空间密度滤波
            density_map = imfilter(double(bw_morph), kernel, 'replicate');
            bw_dense = bw_morph & (density_map >= min_density);
            clear bw_morph density_map;
            
            % =====================================================
            
            % 裁剪还原：剥离外围缓冲圈
            valid_r_start = 1 + (r_start - read_r_start);
            valid_r_end = valid_r_start + (r_end - r_start);
            valid_c_start = 1 + (c_start - read_c_start);
            valid_c_end = valid_c_start + (c_end - c_start);
            
            final_bw = bw_dense(valid_r_start:valid_r_end, valid_c_start:valid_c_end);
            clear bw_dense;
            
            % 只保存有数据的区块
            if any(final_bw(:))
                block_x0 = x0 + (c_start - 1) * dx;
                block_y0 = y0 + (r_start - 1) * dy;
                
                % 按年份创建子文件夹
                year_dir = fullfile(output_tiles_folder, num2str(year));
                if ~exist(year_dir, 'dir'), mkdir(year_dir); end
                
                % 动态生成输出分块文件名
                out_name = sprintf('%s_%d_clean_r%d_c%d', prov_name, year, r, c);
                imwrite(uint8(final_bw), fullfile(year_dir, [out_name, '.tif']));
                
                % 输出空间参考坐标文件
                fid = fopen(fullfile(year_dir, [out_name, '.tfw']), 'w');
                fprintf(fid, '%f\n%f\n%f\n%f\n%f\n%f\n', dx, 0, 0, dy, block_x0, block_y0);
                fclose(fid);
            end
        end
    end
    fprintf('  ✅ %d 年分块处理完成！(形态打散 + 密度剔除完毕)\n', year);
end
disp('🎉 云南省专属联合清洗波次圆满结束！');