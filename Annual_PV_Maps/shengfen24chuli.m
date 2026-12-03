% =========================================================================
% 【剩余省份 2024 单年提纯版】形态学 + 密度滤波 + 连通域面积剔除
% 目标：排除西北 7 省，仅对剩余所有省份的 2024 年数据进行统一标准的除噪
% =========================================================================
clear; clc;

% =========================================================================
% 1. 基础路径设置与排除名单
input_base_dir = 'F:\minexperiment\output\最终面积剔除结果0922\'; 
% 为剩余省份的 2024 年数据新建一个专属输出文件夹
output_base_dir = 'F:\minexperiment\output\剩余省份2024_单年滤波结果\';        
if ~exist(output_base_dir, 'dir'), mkdir(output_base_dir); end

% 【黑名单】：已经单独处理过的西北复杂省份，直接跳过 (加入SNX防缩写歧义)
exclude_provinces = {'GS', 'XJ', 'QH', 'NMG', 'NX', 'XZ', 'ShaanX'}; 

% 锁定目标年份
target_year = '2024';
% =========================================================================

% =========================================================================
% 2. 🔥 核心调参区 (使用 2024 年基准参数)
% =========================================================================
r_open = 5;          % 2024年的开运算半径基准
r_close = 2;         % 2024年的闭运算半径基准
se_open = strel('disk', r_open);
se_close = strel('disk', r_close);

% 连通域面积剔除：抹除面积小于 50 像素(5000平方米)的块状碎屑
min_area = 50; 

% 密度滤波参数：要求 51x51 的窗口内，光伏纯度必须大于 2%
window_size = 51;                
min_density = 0.02;  
kernel = ones(window_size) / (window_size^2); 
% =========================================================================

pad = 30;                        
block_size = 10000;              

folders = dir(fullfile(input_base_dir, '*_final_area'));
prov_folders = folders([folders.isdir]);

fprintf('=======================================================\n');
fprintf('🚀 启动剩余省份 2024 年单年提纯模式\n');
fprintf('🛡️ 将自动跳过已处理的西北省份\n');
fprintf('=======================================================\n');

% 遍历所有省份文件夹
for p = 1:length(prov_folders)
    folder_name = prov_folders(p).name;
    parts = strsplit(folder_name, '_');
    prov_abbr = upper(parts{1});
    
    % 【核心分流逻辑】：如果在排除名单内，直接跳过
    if ismember(prov_abbr, exclude_provinces)
        continue; 
    end
    
    input_prov_dir = fullfile(input_base_dir, folder_name);
    
    % 【核心年份过滤】：只抓取名字里带 2024 的 tif 文件
    tif_files = dir(fullfile(input_prov_dir, sprintf('*_%s_*.tif', target_year)));
    
    if isempty(tif_files)
        fprintf('  [-] 跳过 [%s]: 未找到 %s 年的数据\n', prov_abbr, target_year);
        continue;
    end
    
    fprintf('\n=======================================================\n');
    fprintf('✅ 开始处理省份: [%s] | 年份: %s\n', prov_abbr, target_year);
    fprintf('=======================================================\n');
    
    output_prov_dir = fullfile(output_base_dir, folder_name);
    if ~exist(output_prov_dir, 'dir'), mkdir(output_prov_dir); end
    
    % 理论上应该只有 1 个文件，但还是用循环保险
    for t = 1:length(tif_files)
        file_name = tif_files(t).name;
        input_file = fullfile(input_prov_dir, file_name);
        
        tile_out_dir = fullfile(output_prov_dir, sprintf('%s_%s_Tiles', prov_abbr, target_year));
        if ~exist(tile_out_dir, 'dir'), mkdir(tile_out_dir); end
        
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
            fprintf('  ⚠️ 警告: %s 读取失败，跳过。\n', file_name);
            continue; 
        end
        
        num_blocks_r = ceil(total_rows / block_size);
        num_blocks_c = ceil(total_cols / block_size);
        tile_count = 0;
        
        fprintf('  -> 正在清洗 2024 年基准影像 | 参数: 开R=%d, 闭R=%d | 切片进度: ', r_open, r_close);
        
        for r = 1:num_blocks_r
            for c = 1:num_blocks_c
                tile_count = tile_count + 1;
                
                % 简易进度条打印
                if mod(tile_count, 10) == 0, fprintf('.'); end
                
                r_start = (r-1)*block_size + 1; r_end = min(r*block_size, total_rows);
                c_start = (c-1)*block_size + 1; c_end = min(c*block_size, total_cols);
                
                read_r_start = max(1, r_start - pad); read_r_end = min(total_rows, r_end + pad);
                read_c_start = max(1, c_start - pad); read_c_end = min(total_cols, c_end + pad);
                
                block = imread(input_file, 'PixelRegion', {[read_r_start, read_r_end], [read_c_start, read_c_end]});
                
                bw = (block == 1);
                nodata_mask = (block == 255);
                clear block; 
                
                if ~any(bw(:))
                    final_bw = zeros(r_end - r_start + 1, c_end - c_start + 1, 'uint8');
                    valid_nodata = nodata_mask(1+(r_start-read_r_start) : end-(read_r_end-r_end), ...
                                               1+(c_start-read_c_start) : end-(read_c_end-c_end));
                    final_bw(valid_nodata) = 255;
                else
                    % ==========================================
                    % 应用 2024 专属的形态学与密度滤波参数
                    % ==========================================
                    bw_morph = imopen(bw, se_open);
                    bw_morph = imclose(bw_morph, se_close);
                    clear bw;
                    
                    % 连通域剔除
                    bw_morph = bwareaopen(bw_morph, min_area);
                    
                    % 密度滤波
                    density_map = imfilter(double(bw_morph), kernel, 'replicate');
                    bw_dense = bw_morph & (density_map >= min_density);
                    clear bw_morph density_map;
                    % ==========================================
                    
                    valid_r_start = 1 + (r_start - read_r_start);
                    valid_r_end = valid_r_start + (r_end - r_start);
                    valid_c_start = 1 + (c_start - read_c_start);
                    valid_c_end = valid_c_start + (c_end - c_start);
                    
                    core_pv = bw_dense(valid_r_start:valid_r_end, valid_c_start:valid_c_end);
                    core_nodata = nodata_mask(valid_r_start:valid_r_end, valid_c_start:valid_c_end);
                    clear bw_dense nodata_mask;
                    
                    final_bw = zeros(size(core_pv), 'uint8');
                    final_bw(core_pv) = 1;
                    final_bw(core_nodata) = 255;
                end
                
                block_x0 = x0 + (c_start - 1) * dx;
                block_y0 = y0 + (r_start - 1) * dy;
                out_name = sprintf('%s_%s_clean_r%02d_c%02d', prov_abbr, target_year, r, c);
                
                imwrite(final_bw, fullfile(tile_out_dir, [out_name, '.tif']));
                fid = fopen(fullfile(tile_out_dir, [out_name, '.tfw']), 'w');
                fprintf(fid, '%f\n%f\n%f\n%f\n%f\n%f\n', dx, 0, 0, dy, block_x0, block_y0);
                fclose(fid);
            end
        end
        fprintf(' (完成 %d 块)\n', tile_count);
    end
end

fprintf('\n🎉 剩余省份的 2024 年数据提纯全部完成！\n');
fprintf('结果已保存至: %s\n', output_base_dir);