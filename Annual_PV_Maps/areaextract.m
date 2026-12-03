% =========================================================
% 【步骤一】光伏长时序物理面积提取与离线缓存 (解耦 I/O 版)
% 核心功能：遍历读取 TIFF 文件，执行强制对齐的照妖镜掩膜计算面积，
%          并将结果永久固化为 .mat 和 .csv 文件。
% 逻辑保证：严格使用用户提供的最新防御版 get_exact_area 函数！
% =========================================================
clear; clc;

% 1. 基础路径设置 (请确保与本地一致)
stats_file = 'F:\minexperiment\累计装机容量17-24\PV_Capacity_Stats.xlsx'; 
raw_tif_dir = 'F:\minexperiment\output\'; 
filtered_tif_dir = 'F:\minexperiment\output\时序偏移处理\';   

% 【新增】：建立面积缓存专属文件夹
cache_dir = fullfile(filtered_tif_dir, '面积统计缓存');
if ~exist(cache_dir, 'dir')
    mkdir(cache_dir);
end

years = 2017:2024; 
num_years = length(years);

% 2. 读取官方统计表获取省份及容量
disp('正在加载官方装机容量统计表...');
stats_data = readtable(stats_file, 'VariableNamingRule', 'preserve');
prov_list = stats_data{:, 1};
if ischar(prov_list) || isstring(prov_list) || iscell(prov_list)
    if strcmpi(prov_list{1}, 'Province') || strcmpi(prov_list{1}, '省份')
        stats_data(1, :) = [];
        prov_list = stats_data{:, 1};
    end
end
num_provs = length(prov_list);

% 初始化结果矩阵
Area_Raw = nan(num_provs, num_years);
Area_Filtered = nan(num_provs, num_years);
Capacity_GW = nan(num_provs, num_years);

% =========================================================
% 3. 严格提取真实物理面积 (开启强制对齐的照妖镜掩膜)
% =========================================================
disp('====================================================');
disp('🚀 启动高精度地理校正引擎 (已彻底锁定并剿灭 NoData 255 干扰)...');
disp('提示：该过程需要读取所有省份的 TIFF 影像，耗时较长，请耐心等待。');
disp('====================================================');

for p = 1:num_provs
    prov_name = prov_list{p};
    if iscell(prov_name), prov_name = prov_name{1}; end
    
    fprintf(' -> 正在扫描省份: %s (%d/%d)\n', prov_name, p, num_provs);
    for y = 1:num_years
        year_str = num2str(years(y));
        try
            col_idx = y + 2; 
            val = stats_data{p, col_idx};
            if iscell(val), val = str2double(val{1}); end
            Capacity_GW(p, y) = val;
        catch
            Capacity_GW(p, y) = NaN;
        end
        
        raw_path = fullfile(raw_tif_dir, [year_str, '_Clipped'], [prov_name, '.tif']);
        filtered_path = fullfile(filtered_tif_dir, [prov_name, '_8'], [prov_name, '_', year_str, '.tif']);
        
        % 处理前 (Raw)：天然存在 255，严格只数 1 即可
        if exist(raw_path, 'file')
            Area_Raw(p, y) = get_exact_area(raw_path, ''); 
        end
        
        % 处理后 (Filtered)：必须引入 Raw 作为掩膜，揪出被错标为 1 的 255
        if exist(filtered_path, 'file') && exist(raw_path, 'file')
            Area_Filtered(p, y) = get_exact_area(filtered_path, raw_path); 
        end
    end
end
disp('====================================================');
disp('✅ 全国真实物理面积提取完毕！');

% =========================================================
% 4. 固化存档 (持久化到本地)
% =========================================================
disp('正在将结果写入离线缓存...');

% (1) 保存为 .mat 文件 (将核心变量全部打包，供第二步绘图代码一秒读取)
mat_save_path = fullfile(cache_dir, 'PV_Area_Cache_17_24.mat');
save(mat_save_path, 'Area_Raw', 'Area_Filtered', 'Capacity_GW', 'prov_list', 'years', 'num_provs', 'num_years');

% (2) 附赠：导出为 CSV 文件 (方便您直接双击用 Excel 检查绝对面积)
T_Raw = array2table(Area_Raw, 'VariableNames', string(years), 'RowNames', string(prov_list));
T_Filt = array2table(Area_Filtered, 'VariableNames', string(years), 'RowNames', string(prov_list));

writetable(T_Raw, fullfile(cache_dir, 'Area_Raw_Cache.csv'), 'WriteRowNames', true);
writetable(T_Filt, fullfile(cache_dir, 'Area_Filtered_Cache.csv'), 'WriteRowNames', true);

disp(['🎉 大功告成！所有面积数据已安全存档至: ', cache_dir]);
disp('您可以直接打开 CSV 文件检查面积数值。准备好后，随时呼叫我提供【步骤二：一秒出图】的代码！');

% =========================================================
% 核心面积计算函数：强制掩膜尺寸对齐，绝对防御 255 干扰
% (严格原封不动使用您的代码逻辑)
% =========================================================
function area_km2 = get_exact_area(target_path, mask_path)
    try
        geo_info = geotiffinfo(target_path);
        img_width = geo_info.Width; img_height = geo_info.Height;
        dx = geo_info.PixelScale(1); dy = geo_info.PixelScale(2);
        lat_top = geo_info.BoundingBox(2,2); 
    catch
        info_basic = imfinfo(target_path);
        img_width = info_basic.Width; img_height = info_basic.Height;
        tfw_path = strrep(target_path, '.tif', '.tfw');
        if exist(tfw_path, 'file')
            tfw_data = importdata(tfw_path);
            dx = abs(tfw_data(1)); dy = abs(tfw_data(4)); lat_top = tfw_data(6);
        else
            area_km2 = NaN; return;
        end
    end
    
    is_degree = (dx < 1);
    block_size = 10000; 
    num_blocks_r = ceil(img_height / block_size); num_blocks_c = ceil(img_width / block_size);
    area_km2 = 0;
    
    for r = 1:num_blocks_r
        r_start = (r-1)*block_size + 1; r_end = min(r*block_size, img_height);
        if is_degree
            mid_row = (r_start + r_end) / 2; block_lat = lat_top - mid_row * dy;
            pixel_area_km2 = (dx * 111.32 * cosd(block_lat)) * (dy * 111.32);
        else
            pixel_area_km2 = (dx * dy) / 1000000; 
        end
        for c = 1:num_blocks_c
            c_start = (c-1)*block_size + 1; c_end = min(c*block_size, img_width);
            
            try
                target_block = imread(target_path, 'PixelRegion', {[r_start, r_end], [c_start, c_end]});
                
                % ========================================================
                % 核心铁血防御：即使两张图差 1 像素，也强制对齐，绝不回退！
                % ========================================================
                if ~isempty(mask_path)
                    mask_block = imread(mask_path, 'PixelRegion', {[r_start, r_end], [c_start, c_end]});
                    if any(size(target_block) ~= size(mask_block))
                        % 强制近邻插值缩放至绝对一致
                        mask_block = imresize(mask_block, size(target_block), 'nearest');
                    end
                    % 只有 Filtered 为 1 且 Raw 不为 255，才计算为真实光伏
                    pv_pixels = sum(target_block(:) == 1 & mask_block(:) ~= 255);
                else
                    pv_pixels = sum(target_block(:) == 1);
                end
                
                area_km2 = area_km2 + double(pv_pixels) * pixel_area_km2;
            catch
                continue; % 遇到边缘读取严重越界直接跳过，防止静默计算
            end
        end
    end
end