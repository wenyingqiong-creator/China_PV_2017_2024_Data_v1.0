% =========================================================================
% 【单省份极速调参版】形态学 + 密度滤波 + 连通域面积剔除
% 核心功能：每次只处理您指定的一个省份，大幅缩短运行时间，专用于调参！
% =========================================================================
clear; clc;

% =========================================================================
% 1. 🎯 在此指定您当前要独立调试的省份缩写 (必须大写)
% 可选范围: 'GS' (甘肃), 'XJ' (新疆), 'QH' (青海), 'NMG' (内蒙古), 'NX' (宁夏), 'XZ' (西藏), 'SHAANX' (陕西)
target_prov = 'SHAANX'; 
% =========================================================================

% 2. 基础路径设置
input_base_dir = 'F:\minexperiment\output\最终面积剔除结果0922\'; 
% 为单省调试新建一个专属的干净输出文件夹，避免和之前的数据混淆
output_base_dir = 'F:\minexperiment\output\单省极速调参_测试结果\';        
if ~exist(output_base_dir, 'dir'), mkdir(output_base_dir); end

% =========================================================================
% 3. 🔥 核心调参区 (每次跑完去 ArcGIS 看看，不满意回来改这里再跑)
% =========================================================================
% (1) 形态学开运算：斩断细长山脊和相连的噪点。半径 3 意味着能斩断约 60 米宽的线
se_open = strel('disk', 3);    
% (2) 形态学闭运算：非常轻微的平滑，防止光伏内部被掏空
se_close = strel('disk', 1);   
% (3) 连通域面积剔除：极其关键！直接抹除面积小于 50 像素(5000平方米)的块状碎屑
min_area = 50; 
% (4) 密度滤波参数：要求 51x51 的窗口内，光伏纯度必须大于 2%
window_size = 51;                
min_density = 0.02;  
kernel = ones(window_size) / (window_size^2); 
% =========================================================================

pad = 30;                        
block_size = 10000;              

folders = dir(fullfile(input_base_dir, '*_final_area'));
prov_folders = folders([folders.isdir]);

fprintf('=======================================================\n');
fprintf('🚀 启动单省极速调参模式\n');
fprintf('🎯 当前锁定目标省份: [%s]\n', target_prov);
fprintf('=======================================================\n');

prov_found = false;

% 遍历查找目标省份
for p = 1:length(prov_folders)
    folder_name = prov_folders(p).name;
    parts = strsplit(folder_name, '_');
    prov_abbr = upper(parts{1});
    
    % 【核心分流逻辑】：严格比对当前文件夹是不是您指定的那个省
    if ~strcmp(prov_abbr, target_prov)
        continue; 
    end
    
    prov_found = true;
    fprintf('\n✅ 成功匹配到文件夹: %s，开始执行空间滤波...\n', folder_name);
    
    input_prov_dir = fullfile(input_base_dir, folder_name);
    output_prov_dir = fullfile(output_base_dir, folder_name);
    if ~exist(output_prov_dir, 'dir'), mkdir(output_prov_dir); end
    
    tif_files = dir(fullfile(input_prov_dir, '*.tif'));
    
    for t = 1:length(tif_files)
        file_name = tif_files(t).name;
        input_file = fullfile(input_prov_dir, file_name);
        
        name_parts = strsplit(file_name, '_');
        year_str = name_parts{2}; 
        tile_out_dir = fullfile(output_prov_dir, sprintf('%s_%s_Tiles', prov_abbr, year_str));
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
        
        fprintf('      -> 正在切片清洗: %s (共 %d x %d 块)\n', file_name, num_blocks_r, num_blocks_c);
        
        for r = 1:num_blocks_r
            for c = 1:num_blocks_c
                tile_count = tile_count + 1;
                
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
                    % 应用强化的形态学、面积与密度联合滤波
                    % ==========================================
                    bw_morph = imopen(bw, se_open);
                    bw_morph = imclose(bw_morph, se_close);
                    clear bw;
                    
                    % 连通域剔除：专门对付块状假阳性
                    bw_morph = bwareaopen(bw_morph, min_area);
                    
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
                out_name = sprintf('%s_%s_clean_r%02d_c%02d', prov_abbr, year_str, r, c);
                
                imwrite(final_bw, fullfile(tile_out_dir, [out_name, '.tif']));
                fid = fopen(fullfile(tile_out_dir, [out_name, '.tfw']), 'w');
                fprintf(fid, '%f\n%f\n%f\n%f\n%f\n%f\n', dx, 0, 0, dy, block_x0, block_y0);
                fclose(fid);
            end
        end
    end
end

if ~prov_found
    fprintf('\n❌ 错误：在输入目录中未能找到缩写为 [%s] 的文件夹！请检查拼写。\n', target_prov);
else
    fprintf('\n🎉 目标省份 [%s] 独立处理完成！\n', target_prov);
    fprintf('结果已保存至: %s\n', output_base_dir);
    fprintf('现在您可以去使用 arcpy 脚本进行镶嵌，并检查参数效果了。\n');
end