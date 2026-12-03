% =========================================================================
% 光伏长时序后处理：形态学开闭运算 + 局部空间密度联合滤波
% 核心修复 1：强制输出所有分块，保证各年份分块数量绝对对齐
% 核心修复 2：引入 Try-Catch 防崩溃装甲，遇到无标签(如澳门)或损坏文件自动跳过
% =========================================================================
clear; clc;

% 1. 基础路径设置
base_dir = 'F:\minexperiment\output\';
process_dir = fullfile(base_dir, '时序偏移处理'); 
noise_dir = fullfile(base_dir, '形态学后统一分块_Tiles');       
if ~exist(noise_dir, 'dir'), mkdir(noise_dir); end

years = 2017:2024;

% 2. 滤波核心参数配置
se_open = strel('square', 2);    
se_close = strel('square', 5);   
window_size = 51;                
min_density = 0.005;             
kernel = ones(window_size) / (window_size^2); 
pad = 30;            
block_size = 10000; 

% 3. 抓取所有待处理的省份文件夹
folders = dir(fullfile(process_dir, '*_8'));
prov_folders = folders([folders.isdir]);
fprintf('共检测到 %d 个省份的文件夹。\n', length(prov_folders));

% 4. 外层循环：遍历所有省份
for p = 1:length(prov_folders)
    folder_name = prov_folders(p).name;
    prov_name = strrep(folder_name, '_8', '');
    
    fprintf('=======================================================\n');
    fprintf('>>> 正在处理省份: %s (%d/%d) <<<\n', prov_name, p, length(prov_folders));
    fprintf('=======================================================\n');
    
    input_folder = fullfile(process_dir, folder_name);
    output_tiles_folder = fullfile(noise_dir, [prov_name, '_tiles']);
    if ~exist(output_tiles_folder, 'dir'), mkdir(output_tiles_folder); end
    
    % 5. 内层循环：处理当前省份的各个年份
    for i = 1:length(years)
        year = years(i);
        input_file = fullfile(input_folder, sprintf('%s_%d.tif', prov_name, year));
        if ~exist(input_file, 'file'), continue; end
        
        % =========================================================
        % 【新增防崩溃装甲】：自动拦截无 GeoTIFF 标签或损坏的文件
        % =========================================================
        try
            info = geotiffinfo(input_file);
            R = info.SpatialRef;
            total_rows = info.Height; total_cols = info.Width;
            
            if isprop(R, 'CellExtentInWorldX')
                dx = R.CellExtentInWorldX; dy = -R.CellExtentInWorldY;
                x0 = R.XWorldLimits(1) + dx/2; y0 = R.YWorldLimits(2) + dy/2;
            else
                dx = R.CellExtentInLongitude; dy = -R.CellExtentInLatitude;
                x0 = R.LongitudeLimits(1) + dx/2; y0 = R.LatitudeLimits(2) + dy/2;
            end
        catch ME
            % 如果 geotiffinfo 报错（例如澳门文件），将进入此处，程序不会中断
            fprintf('  ⚠️ 警告: %s 缺少 GeoTIFF 标签或读取失败，已自动跳过。\n', sprintf('%s_%d.tif', prov_name, year));
            continue; 
        end
        % =========================================================
        
        num_blocks_r = ceil(total_rows / block_size);
        num_blocks_c = ceil(total_cols / block_size);
        
        % 6. 最内层循环：逐块读取与处理
        for r = 1:num_blocks_r
            for c = 1:num_blocks_c
                r_start = (r-1)*block_size + 1; r_end = min(r*block_size, total_rows);
                c_start = (c-1)*block_size + 1; c_end = min(c*block_size, total_cols);
                
                read_r_start = max(1, r_start - pad); read_r_end = min(total_rows, r_end + pad);
                read_c_start = max(1, c_start - pad); read_c_end = min(total_cols, c_end + pad);
                
                block = imread(input_file, 'PixelRegion', {[read_r_start, read_r_end], [read_c_start, read_c_end]});
                bw = block > 0;
                clear block; 
                
                % =====================================================
                % 空间形态学打散 + 局部空间密度联合滤波
                % =====================================================
                bw_morph = imopen(bw, se_open);
                bw_morph = imclose(bw_morph, se_close);
                clear bw;
                
                density_map = imfilter(double(bw_morph), kernel, 'replicate');
                bw_dense = bw_morph & (density_map >= min_density);
                clear bw_morph density_map;
                % =====================================================
                
                valid_r_start = 1 + (r_start - read_r_start);
                valid_r_end = valid_r_start + (r_end - r_start);
                valid_c_start = 1 + (c_start - read_c_start);
                valid_c_end = valid_c_start + (c_end - c_start);
                
                final_bw = bw_dense(valid_r_start:valid_r_end, valid_c_start:valid_c_end);
                clear bw_dense;
                
                % =====================================================
                % 无条件强制保存，保证时序矩阵完美对齐！
                % =====================================================
                block_x0 = x0 + (c_start - 1) * dx;
                block_y0 = y0 + (r_start - 1) * dy;
                
                year_dir = fullfile(output_tiles_folder); 
                out_name = sprintf('%s_%d_clean_r%d_c%d', prov_name, year, r, c);
                
                imwrite(uint8(final_bw), fullfile(year_dir, [out_name, '.tif']));
                
                fid = fopen(fullfile(year_dir, [out_name, '.tfw']), 'w');
                fprintf(fid, '%f\n%f\n%f\n%f\n%f\n%f\n', dx, 0, 0, dy, block_x0, block_y0);
                fclose(fid);
                % =====================================================
            end
        end
    end
    fprintf('  ✅ 省份 %s 全部年份处理完成。\n', prov_name);
end
disp('🎉 全国联合滤波已全部执行完毕！异常文件已被妥善隔离处理。');