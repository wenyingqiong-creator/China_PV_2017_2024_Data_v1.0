      % =========================================================================
% 光伏面板时空动态分析 - 逐年状态轨迹提取算子 (17-18, 18-19...23-24)
% 目标: 为每个省份输出 7 张逐年变化 TIFF (1=稳定, 2=扩张, 3=收缩)
% =========================================================================
clear; clc; close all;

% --- 1. 设置主输入与新的输出路径 ---
base_input_dir = 'F:\minexperiment\output\最终面积剔除结果0925'; 
base_output_dir = 'F:\minexperiment\output\逐年扩张和收缩轨迹'; % 新的独立文件夹

if ~exist(base_output_dir, 'dir')
    mkdir(base_output_dir);
end

years_list = 2017:2024;
num_years = length(years_list);
num_pairs = num_years - 1; % 一共 7 个时间段 (7 years gap)

% --- 2. 自动抓取所有省份文件夹 ---
folders = dir(fullfile(base_input_dir, '*_final_area'));
prov_folders = folders([folders.isdir]);
fprintf('共检测到 %d 个省份待分析，启动逐年流式直写算子...\n\n', length(prov_folders));

% --- 3. 遍历每个省份进行独立分析 ---
for p = 1:length(prov_folders)
    folder_name = prov_folders(p).name;
    prov_name = strrep(folder_name, '_final_area', '');
    
    fprintf('=======================================================\n');
    fprintf('>>> 正在提取省份: %s (%d/%d) 的逐年状态轨迹 <<<\n', prov_name, p, length(prov_folders));
    fprintf('=======================================================\n');
    
    data_dir = fullfile(base_input_dir, folder_name);
    output_dir = fullfile(base_output_dir, prov_name);
    if ~exist(output_dir, 'dir')
        mkdir(output_dir);
    end
    
    % 获取第一年的文件作为空间参考基准
    first_file = fullfile(data_dir, sprintf('%s_%d_final.tif', prov_name, years_list(1)));
    if ~exist(first_file, 'file')
        fprintf('  ⚠️ 未找到初始年份文件: %s，跳过。\n', first_file);
        continue;
    end
    
    warning('off', 'all');
    
    % =====================================================================
    % 【核心解析】：双轨制空间参考解析器
    % =====================================================================
    has_R = true;
    try
        info = geotiffinfo(first_file);
        h = info.Height;
        w = info.Width;
        R = info.SpatialRef;
    catch
        fprintf('  ⚠️ 未找到内部 GeoTIFF 标签，自动切换至读取外部 TFW 文件...\n');
        has_R = false;
        info = imfinfo(first_file);
        h = info(1).Height;
        w = info(1).Width;
        
        tfw_file = strrep(first_file, '.tif', '.tfw');
        if ~exist(tfw_file, 'file')
            error('致命错误: 找不到对应的 %s 文件以获取坐标信息！', tfw_file);
        end
        tfw_data = load(tfw_file);
        % TFW 文件六行含义：[X像元大小, 旋转X, 旋转Y, Y像元大小(负值), 左上角X坐标, 左上角Y坐标]
        dx = tfw_data(1); dy = tfw_data(4);
        x0 = tfw_data(5); y0 = tfw_data(6);
    end
    
    % =====================================================================
    % 【初始化】：为该省份的 7 个年份段分别创建 Tiff 写入对象
    % =====================================================================
    max_pixels_per_chunk = 40000000; 
    chunk_size = floor(max_pixels_per_chunk / w);
    chunk_size = max(500, min(chunk_size, 5000));
    
    tags = struct();
    tags.ImageLength = h;  tags.ImageWidth = w;
    tags.Photometric = Tiff.Photometric.MinIsBlack;
    tags.BitsPerSample = 8; tags.SamplesPerPixel = 1;
    tags.PlanarConfiguration = Tiff.PlanarConfiguration.Chunky;
    tags.Compression = Tiff.Compression.LZW; 
    tags.RowsPerStrip = chunk_size; 
    
    t_out = cell(num_pairs, 1);
    tif_paths = cell(num_pairs, 1);
    
    for i = 1:num_pairs
        y1 = years_list(i);
        y2 = years_list(i+1);
        filename = sprintf('%s_%d_%d_状态轨迹.tif', prov_name, y1, y2);
        tif_paths{i} = fullfile(output_dir, filename);
        t_out{i} = Tiff(tif_paths{i}, 'w8');
        t_out{i}.setTag(tags);
    end
    
    num_chunks = ceil(h / chunk_size);
    fprintf('  -> 目标尺寸: %dx%d，自适应分块: %d行/块 (共%d块)...\n', h, w, chunk_size, num_chunks);
    
    % =====================================================================
    % 【流式分块处理】：逐块读取 8 年数据，对比生成 7 组轨迹
    % =====================================================================
    for row_start = 1:chunk_size:h
        row_end = min(row_start + chunk_size - 1, h);
        target_h = row_end - row_start + 1;
        
        % 使用一个三维逻辑矩阵临时存放该分块的 8 年数据
        chunk_data = false(target_h, w, num_years);
        
        for t = 1:num_years
            file_t = fullfile(data_dir, sprintf('%s_%d_final.tif', prov_name, years_list(t)));
            if exist(file_t, 'file')
                try
                    img_chunk = imread(file_t, 'PixelRegion', {[row_start, row_end], [1, w]});
                    if ndims(img_chunk) > 2, img_chunk = img_chunk(:,:,1); end
                    if size(img_chunk, 1) ~= target_h || size(img_chunk, 2) ~= w
                        temp = zeros(target_h, w, 'uint8'); 
                        copy_h = min(size(img_chunk, 1), target_h); copy_w = min(size(img_chunk, 2), w);
                        temp(1:copy_h, 1:copy_w) = uint8(img_chunk(1:copy_h, 1:copy_w));
                        img_chunk = temp;
                    end
                    chunk_data(:,:,t) = (img_chunk == 1); 
                catch
                    % 读取失败按全 0 处理
                end
            end
        end
        
        strip_num = floor(row_start / chunk_size) + 1;
        
        % 对 7 个相邻年份对 (17-18, 18-19...) 进行差分计算
        for i = 1:num_pairs
            mask_t  = chunk_data(:,:,i);     % 前一年
            mask_t1 = chunk_data(:,:,i+1);   % 后一年
            
            % 核心逻辑：1=稳定, 2=扩张, 3=收缩
            status_chunk = zeros(target_h, w, 'uint8');
            status_chunk(mask_t & mask_t1)   = 1;  % 两年都有 -> 稳定
            status_chunk(~mask_t & mask_t1)  = 2;  % 前无后有 -> 扩张
            status_chunk(mask_t & ~mask_t1)  = 3;  % 前有后无 -> 收缩
            
            % 写入对应年份的 TIF 文件中
            t_out{i}.writeEncodedStrip(strip_num, status_chunk);
        end
    end
    
    % 安全关闭所有 Tiff 文件句柄
    for i = 1:num_pairs
        t_out{i}.close();
    end
    
    % =====================================================================
    % 【坐标系注入】：为 7 张生成的 TIF 同步写入 TFW 和 XML
    % =====================================================================
    fprintf('  -> 正在为 7 张状态图挂载空间参考系...\n');
    src_xml = [first_file, '.aux.xml'];
    has_xml = exist(src_xml, 'file');
    
    for i = 1:num_pairs
        tfw_path = strrep(tif_paths{i}, '.tif', '.tfw');
        if has_R
            worldfilewrite(R, tfw_path);
        else
            fid = fopen(tfw_path, 'w');
            fprintf(fid, '%f\n%f\n%f\n%f\n%f\n%f\n', dx, 0, 0, dy, x0, y0);
            fclose(fid);
        end
        
        if has_xml
            xml_path = [tif_paths{i}, '.aux.xml'];
            copyfile(src_xml, xml_path);
        end
    end
    
    fprintf('  ✅ %s 的 7 张逐年状态图谱提取完毕！\n\n', prov_name);
end
warning('on', 'all'); 
disp('🎉 全国 34 省份逐年 (17-24) 光伏态势演变 TIF 输出大功告成！');