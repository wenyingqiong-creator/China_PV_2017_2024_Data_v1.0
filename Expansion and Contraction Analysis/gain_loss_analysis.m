% =========================================================================
% 光伏面板时空动态分析核心算子 - 全国34省终极内存安全版 
% (集成 TFW 外部辅助空间参考双轨制解析器)
% =========================================================================
clear; clc; close all;

% --- 1. 设置主输入与输出路径 ---
base_input_dir = 'F:\minexperiment\output\最终面积剔除结果0925'; % 如果你用了 Aligned 文件夹，请修改这里
base_output_dir = 'F:\minexperiment\output\扩张和收缩分析';
if ~exist(base_output_dir, 'dir')
    mkdir(base_output_dir);
end
years_list = 2017:2024;
num_years = length(years_list);

% --- 2. 自动抓取所有省份文件夹 ---
folders = dir(fullfile(base_input_dir, '*_final_area'));
prov_folders = folders([folders.isdir]);
fprintf('共检测到 %d 个省份待分析，启动流式直写算子...\n\n', length(prov_folders));

% --- 3. 遍历每个省份进行独立分析 ---
for p = 1:length(prov_folders)
    folder_name = prov_folders(p).name;
    prov_name = strrep(folder_name, '_final_area', '');
    
    fprintf('=======================================================\n');
    fprintf('>>> 正在分析省份: %s (%d/%d) <<<\n', prov_name, p, length(prov_folders));
    fprintf('=======================================================\n');
    
    data_dir = fullfile(base_input_dir, folder_name);
    output_dir = fullfile(base_output_dir, prov_name);
    if ~exist(output_dir, 'dir')
        mkdir(output_dir);
    end
    
    first_file = fullfile(data_dir, sprintf('%s_%d_final.tif', prov_name, years_list(1)));
    if ~exist(first_file, 'file')
        fprintf('  ⚠️ 未找到初始年份文件: %s，跳过。\n', first_file);
        continue;
    end
    
    warning('off', 'all');
    
    % =====================================================================
    % 【核心修复 1】：双轨制空间参考解析器 (GeoTIFF内部标签 / TFW外部文件)
    % =====================================================================
    has_R = true;
    try
        % 尝试读取内部标签
        info = geotiffinfo(first_file);
        h = info.Height;
        w = info.Width;
        R = info.SpatialRef;
        
        if isprop(R, 'CellExtentInLongitude')
            cell_x = R.CellExtentInLongitude; cell_y = R.CellExtentInLatitude;
        elseif isprop(R, 'CellExtentInWorldX')
            cell_x = R.CellExtentInWorldX; cell_y = R.CellExtentInWorldY;
        else
            if isprop(R, 'LongitudeLimits')
                cell_x = diff(R.LongitudeLimits)/w; cell_y = diff(R.LatitudeLimits)/h;
            else
                cell_x = diff(R.XWorldLimits)/w; cell_y = diff(R.YWorldLimits)/h;
            end
        end
        
        if cell_x < 1
            lat_center = mean(R.LatitudeLimits);
            pixel_area_km2 = (cell_x * 111.32 * cosd(lat_center)) * (cell_y * 111.32);
        else
            pixel_area_km2 = (cell_x * cell_y) / 1e6;
        end
        
    catch
        % 当缺少内部标签时，立刻切换至读取外部 .tfw 辅助文件
        fprintf('  ⚠️ 未找到内部 GeoTIFF 标签，自动切换至读取外部 TFW 文件...\n');
        has_R = false;
        
        info = imfinfo(first_file);
        h = info(1).Height;
        w = info(1).Width;
        
        tfw_file = strrep(first_file, '.tif', '.tfw');
        if ~exist(tfw_file, 'file')
            error('致命错误: 既没有 GeoTIFF 标签，也找不到对应的 %s 文件以获取坐标信息！', tfw_file);
        end
        
        % TFW 文件六行含义：[X像元大小, 旋转X, 旋转Y, Y像元大小(负值), 左上角X坐标, 左上角Y坐标]
        tfw_data = load(tfw_file);
        cell_x = abs(tfw_data(1));
        cell_y = abs(tfw_data(4));
        X_top_left = tfw_data(5);
        Y_top_left = tfw_data(6);
        
        if cell_x < 1
            lat_center = Y_top_left + (h/2) * tfw_data(4);
            pixel_area_km2 = (cell_x * 111.32 * cosd(lat_center)) * (cell_y * 111.32);
            fprintf('  -> [TFW解析] 地理坐标系. 单像元面积: %.6f km^2\n', pixel_area_km2);
        else
            pixel_area_km2 = (cell_x * cell_y) / 1e6;
            fprintf('  -> [TFW解析] 投影坐标系(米). 单像元面积: %.6f km^2\n', pixel_area_km2);
        end
    end
    % =====================================================================
    
    % 动态自适应分块机制
    max_pixels_per_chunk = 40000000; 
    chunk_size = floor(max_pixels_per_chunk / w);
    chunk_size = max(500, min(chunk_size, 5000));
    
    status_tif = fullfile(output_dir, sprintf('%s_光伏状态轨迹.tif', prov_name));
    lifespan_tif = fullfile(output_dir, sprintf('%s_光伏存续寿命.tif', prov_name));
    
    t_stat = Tiff(status_tif, 'w8');
    t_life = Tiff(lifespan_tif, 'w8');
    
    tags = struct();
    tags.ImageLength = h;  tags.ImageWidth = w;
    tags.Photometric = Tiff.Photometric.MinIsBlack;
    tags.BitsPerSample = 8; tags.SamplesPerPixel = 1;
    tags.PlanarConfiguration = Tiff.PlanarConfiguration.Chunky;
    tags.Compression = Tiff.Compression.LZW; 
    tags.RowsPerStrip = chunk_size; 
    
    t_stat.setTag(tags); t_life.setTag(tags);
    
    Year_Array = (2017:2024)';
    TotalArea_Array = zeros(num_years, 1);
    GainArea_Array = zeros(num_years, 1);
    LossArea_Array = zeros(num_years, 1);
    truelable = strings(num_years, 1);
    Sum_X = zeros(num_years, 1);
    Sum_Y = zeros(num_years, 1);
    Pixel_Count = zeros(num_years, 1);
    global_lifespan_hist = zeros(1, 8); 
    
    num_chunks = ceil(h / chunk_size);
    fprintf('  -> 启动动态内存安全算子，自适应分块大小: %d 行，总计 %d 个分块...\n', chunk_size, num_chunks);
    
    for row_start = 1:chunk_size:h
        row_end = min(row_start + chunk_size - 1, h);
        target_h = row_end - row_start + 1;
        
        first_chunk = []; prev_chunk = []; last_chunk = [];
        lifespan_chunk = zeros(target_h, w, 'uint8');
        
        for t = 1:num_years
            file_t = fullfile(data_dir, sprintf('%s_%d_final.tif', prov_name, years_list(t)));
            if exist(file_t, 'file')
                try
                    img_chunk = imread(file_t, 'PixelRegion', {[row_start, row_end], [1, w]});
                catch
                    img_chunk = false(target_h, w);
                end
                
                if ndims(img_chunk) > 2, img_chunk = img_chunk(:,:,1); end
                if size(img_chunk, 1) ~= target_h || size(img_chunk, 2) ~= w
                    temp = zeros(target_h, w, 'uint8'); 
                    copy_h = min(size(img_chunk, 1), target_h); copy_w = min(size(img_chunk, 2), w);
                    temp(1:copy_h, 1:copy_w) = uint8(img_chunk(1:copy_h, 1:copy_w));
                    img_chunk = temp;
                end
                img_chunk = (img_chunk == 1); 
            else
                img_chunk = false(target_h, w);
            end
            
            lifespan_chunk = lifespan_chunk + uint8(img_chunk);
            [r_local, c_global] = find(img_chunk);
            r_global = r_local + row_start - 1;
            
            TotalArea_Array(t) = TotalArea_Array(t) + length(r_local) * pixel_area_km2;
            Sum_Y(t) = Sum_Y(t) + sum(double(r_global));
            Sum_X(t) = Sum_X(t) + sum(double(c_global));
            Pixel_Count(t) = Pixel_Count(t) + length(r_local);
            
            if t == 1
                first_chunk = img_chunk; prev_chunk = img_chunk;
            else
                gain_mask = img_chunk & ~prev_chunk;
                loss_mask = ~img_chunk & prev_chunk;
                GainArea_Array(t) = GainArea_Array(t) + sum(gain_mask(:)) * pixel_area_km2;
                LossArea_Array(t) = LossArea_Array(t) + sum(loss_mask(:)) * pixel_area_km2;
                prev_chunk = img_chunk;
            end
            if t == num_years; last_chunk = img_chunk; end
        end
        
        status_chunk = zeros(size(first_chunk), 'uint8');
        status_chunk(first_chunk & last_chunk) = 1;
        status_chunk(~first_chunk & last_chunk) = 2;
        status_chunk(first_chunk & ~last_chunk) = 3;
        
        global_lifespan_hist = global_lifespan_hist + histcounts(lifespan_chunk(:), 0.5:8.5);
        
        strip_num = floor(row_start / chunk_size) + 1;
        t_stat.writeEncodedStrip(strip_num, status_chunk);
        t_life.writeEncodedStrip(strip_num, lifespan_chunk);
    end
    t_stat.close(); t_life.close();
    
    NetGrowth_Array = GainArea_Array - LossArea_Array; NetGrowth_Array(1) = 0; 
    truelable(:) = "有效"; 
    Lifespan_Years = (1:8)'; Lifespan_Area_km2 = (global_lifespan_hist(:) .* pixel_area_km2);
    
    Center_Col = zeros(num_years, 1); Center_Row = zeros(num_years, 1);
    valid_idx = Pixel_Count > 0;
    Center_Col(valid_idx) = Sum_X(valid_idx) ./ Pixel_Count(valid_idx);
    Center_Row(valid_idx) = Sum_Y(valid_idx) ./ Pixel_Count(valid_idx);
    
    % =====================================================================
    % 【核心修复 2】：仿射变换坐标计算器
    % =====================================================================
    if has_R
        if contains(class(R), 'Geographic')
            [World_Y, World_X] = intrinsicToGeographic(R, Center_Col, Center_Row);
        else
            [World_X, World_Y] = intrinsicToWorld(R, Center_Col, Center_Row);
        end
    else
        % 当失去 GeoTIFF 内部标签时，使用 TFW 绝对物理法则计算重心真实经纬度
        World_X = X_top_left + (Center_Col - 1) * tfw_data(1);
        World_Y = Y_top_left + (Center_Row - 1) * tfw_data(4);
    end
    
    World_X(~valid_idx) = NaN; World_Y(~valid_idx) = NaN;
    fprintf('  -> 正在导出 %s 的统计报表与空间坐标系挂载...\n', prov_name);
    
    T1 = table(Year_Array, TotalArea_Array, GainArea_Array, LossArea_Array, NetGrowth_Array, truelable, ...
        'VariableNames', {'年份', '总面积_平方公里', '新增扩张面积_平方公里', '退役收缩面积_平方公里', '净增长面积_平方公里', 'truelable'});
    writetable(T1, fullfile(output_dir, sprintf('%s_时空统计面板.xlsx', prov_name)), 'Sheet', '逐年演变趋势');
    
    T2 = table(Year_Array, World_X, World_Y, ...
        'VariableNames', {'年份', '重心坐标_X', '重心坐标_Y'});
    writetable(T2, fullfile(output_dir, sprintf('%s_时空统计面板.xlsx', prov_name)), 'Sheet', '重心偏移轨迹');
    
    T3 = table(Lifespan_Years, Lifespan_Area_km2, ...
        'VariableNames', {'存续时长_年', '覆盖面积_平方公里'});
    writetable(T3, fullfile(output_dir, sprintf('%s_时空统计面板.xlsx', prov_name)), 'Sheet', '存续寿命分布');
    
    tfw_stat = strrep(status_tif, '.tif', '.tfw');
    tfw_life = strrep(lifespan_tif, '.tif', '.tfw');
    if has_R
        worldfilewrite(R, tfw_stat); worldfilewrite(R, tfw_life);
    else
        copyfile(tfw_file, tfw_stat); copyfile(tfw_file, tfw_life);
    end
    
    src_xml = [first_file, '.aux.xml'];
    if exist(src_xml, 'file')
        copyfile(src_xml, [status_tif, '.aux.xml']); copyfile(src_xml, [lifespan_tif, '.aux.xml']);
    end
    
    fprintf('  ✅ %s 计算完毕！成果已保存在: %s\n\n', prov_name, output_dir);
end
warning('on', 'all'); 
disp('🎉 全国 34 省份光伏时空动态演变分析全部完成！');