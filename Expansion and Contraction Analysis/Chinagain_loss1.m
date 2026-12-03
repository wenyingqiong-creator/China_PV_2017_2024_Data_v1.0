% =========================================================================
% 光伏时序图像物理层级修复引擎 (断点续传 + 强力解除文件占用防断版)
% =========================================================================
clear; clc; close all;

%% 1. 路径设置与规则定义
base_input_dir = 'F:\minexperiment\output\最终面积剔除结果0925'; 
raw_2024_dir   = 'F:\minexperiment\output\2024_Clipped';       

min_area_threshold = 50.0; % 2024年触发回退的最小面积阈值

% 【核心新增】：断点续传控制，填入你报错崩溃的省份简称
resume_prov = 'XZ'; 
is_resumed = false; % 内部控制标，勿动

% -------------------------------------------------------------------------
% 早期清洗规则 (省份简称 -> 需要被强制掩膜清洗的年份)
% -------------------------------------------------------------------------
mask_rules = containers.Map();
mask_rules('XZ')  = [2017, 2018, 2019];
mask_rules('HeB') = [2017, 2018, 2019];
mask_rules('HLJ') = [2017, 2018, 2019];
mask_rules('hubei') = [2017, 2018];
mask_rules('SX')    = [2017, 2018];
mask_rules('LN')    = [2017, 2018];
single_year_provs = {'XJ', 'GD', 'GX', 'GZH', 'ShaanX', 'AH', 'SD', 'QH', 'JX'};
for k = 1:length(single_year_provs)
    mask_rules(single_year_provs{k}) = 2017;
end

%% 2. 遍历扫描并修复图像 (断点续传 & 原地覆盖)
folders = dir(fullfile(base_input_dir, '*_final_area'));
prov_folders = folders([folders.isdir]);

fprintf('=======================================================\n');
fprintf('启动光伏图像修复引擎 (已开启断点续传: 从 %s 开始)...\n', resume_prov);
fprintf('=======================================================\n');

for p = 1:length(prov_folders)
    prov = strrep(prov_folders(p).name, '_final_area', '');
    
    % --- 断点续传判定逻辑 ---
    if strcmp(prov, resume_prov)
        is_resumed = true;
    end
    if ~is_resumed
        % 如果还没到指定的断点省份，直接跳过，不输出任何信息
        continue;
    end
    
    prov_dir = fullfile(base_input_dir, prov_folders(p).name);
    fprintf('>>> 正在检查省份: %s\n', prov);
    
    raw_2024_tif = fullfile(raw_2024_dir, sprintf('%s.tif', prov));
    filtered_2024_tif = fullfile(prov_dir, sprintf('%s_2024_final.tif', prov));
    
    %% 第一步：判定 2024 年是否需要回退并覆盖
    if exist(filtered_2024_tif, 'file')
        info24 = imfinfo(filtered_2024_tif);
        h24 = info24(1).Height; w24 = info24(1).Width;
        
        try
            R = geotiffinfo(filtered_2024_tif); R = R.SpatialRef;
            if isprop(R, 'CellExtentInLongitude')
                cx = R.CellExtentInLongitude; cy = R.CellExtentInLatitude;
                lat_c = 35.0; if isprop(R, 'LatitudeLimits'), lat_c = mean(R.LatitudeLimits); end
                px_area = (cx * 111.32 * cosd(lat_c)) * (cy * 111.32);
            else
                cx = R.CellExtentInWorldX; cy = R.CellExtentInWorldY;
                px_area = (cx * cy) / 1e6;
            end
        catch
            px_area = 0.0001; 
        end
        
        chunk_size = max(500, min(floor(40000000 / w24), 5000));
        active_px = 0;
        for rs = 1:chunk_size:h24
            re = min(rs + chunk_size - 1, h24);
            chunk = imread(filtered_2024_tif, 'PixelRegion', {[rs, re], [1, w24]});
            active_px = active_px + nnz(chunk == 1);
        end
        area_24 = active_px * px_area;
        
        if area_24 < min_area_threshold && exist(raw_2024_tif, 'file')
            fprintf('  ⚠️ 2024年滤波后面积极小(%.2f km2)，触发回退...\n', area_24);
            fprintf('     -> 正在用原始数据原地覆盖 2024 年结果\n');
            copy_with_aux(raw_2024_tif, filtered_2024_tif);
        end
    end
    
    %% 第二步：处理 2017-2023 年并执行后向真值掩膜
    for yr = 2017:2023
        src_tif = fullfile(prov_dir, sprintf('%s_%d_final.tif', prov, yr));
        
        if ~exist(src_tif, 'file'), continue; end
        
        need_masking = isKey(mask_rules, prov) && ismember(yr, mask_rules(prov));
        
        if need_masking && exist(raw_2024_tif, 'file')
            fprintf('  🔨 正在对 %d 年执行后向真值掩膜清洗...\n', yr);
            
            temp_tif = fullfile(prov_dir, sprintf('%s_%d_final_temp.tif', prov, yr));
            
            info = imfinfo(src_tif);
            h = info(1).Height; w = info(1).Width;
            chunk_size = max(500, min(floor(40000000 / w), 5000));
            
            t_out = Tiff(temp_tif, 'w8');
            tags = struct();
            tags.ImageLength = h; tags.ImageWidth = w;
            tags.Photometric = Tiff.Photometric.MinIsBlack;
            tags.BitsPerSample = 8; tags.SamplesPerPixel = 1;
            tags.PlanarConfiguration = Tiff.PlanarConfiguration.Chunky;
            tags.Compression = Tiff.Compression.LZW;
            tags.RowsPerStrip = chunk_size;
            t_out.setTag(tags);
            
            for rs = 1:chunk_size:h
                re = min(rs + chunk_size - 1, h);
                try
                    chunk_early = imread(src_tif, 'PixelRegion', {[rs, re], [1, w]});
                    chunk_24raw = imread(raw_2024_tif, 'PixelRegion', {[rs, re], [1, w]});
                    
                    out_chunk = uint8((chunk_early == 1) & (chunk_24raw == 1));
                    
                    strip_num = floor(rs / chunk_size) + 1;
                    t_out.writeEncodedStrip(strip_num, out_chunk);
                catch
                    chunk_early = imread(src_tif, 'PixelRegion', {[rs, re], [1, w]});
                    strip_num = floor(rs / chunk_size) + 1;
                    t_out.writeEncodedStrip(strip_num, chunk_early);
                end
            end
            t_out.close();
            
            % =========================================================
            % 【防崩溃补丁】：强制清空内存句柄，延时等待系统释放文件锁
            % =========================================================
            clear chunk_early chunk_24raw out_chunk info;
            pause(1); % 强制暂停 1 秒，给杀毒软件和文件系统留出喘息时间
            
            % 带有 3 次重试机制的安全覆盖
            move_success = false;
            for retry = 1:3
                try
                    movefile(temp_tif, src_tif, 'f');
                    move_success = true;
                    break; % 成功则跳出重试循环
                catch
                    fprintf('     (系统占用中，等待 2 秒后进行第 %d 次重试...)\n', retry);
                    pause(2);
                end
            end
            
            if move_success
                fprintf('     -> 已覆盖修复: %s_%d_final.tif\n', prov, yr);
            else
                fprintf('  ❌ 覆盖失败！请手动将临时文件 %s 改名为原文件。\n', temp_tif);
            end
        end
    end
end

fprintf('\n=======================================================\n');
fprintf('🎉 原地图像物理修复全部完成！\n');
fprintf('=======================================================\n');

%% --- 辅助函数：连同 tfw 和 xml 一起复制覆盖 ---
function copy_with_aux(src_tif, dest_tif)
    copyfile(src_tif, dest_tif, 'f'); 
    
    [src_dir, src_name, ~] = fileparts(src_tif);
    [dest_dir, dest_name, ~] = fileparts(dest_tif);
    
    tfw_src = fullfile(src_dir, [src_name, '.tfw']);
    if exist(tfw_src, 'file')
        copyfile(tfw_src, fullfile(dest_dir, [dest_name, '.tfw']), 'f');
    end
    
    xml_src1 = fullfile(src_dir, [src_name, '.tif.aux.xml']);
    xml_src2 = fullfile(src_dir, [src_name, '.aux.xml']);
    if exist(xml_src1, 'file')
        copyfile(xml_src1, fullfile(dest_dir, [dest_name, '.tif.aux.xml']), 'f');
    elseif exist(xml_src2, 'file')
        copyfile(xml_src2, fullfile(dest_dir, [dest_name, '.aux.xml']), 'f');
    end
end