% =========================================================================
% 全国省域光伏切片批量镶嵌与掩膜裁剪脚本 (防闪退超高可用版)
% 核心特性: 强制单精度极简内存、局部包围盒掩膜(破除MEX底层闪退)、安全裁剪
% =========================================================================

% 1. 初始化路径与映射字典
rasterBaseDir = 'F:\小实验\8期\2017'; 
shpBaseDir = 'F:\小实验\行政边界\SHP';
outputDir = 'F:\小实验\output\2017_Clipped';
if ~exist(outputDir, 'dir')
    mkdir(outputDir);
end

provKeys = {'GD', 'AH', 'hainan', 'hubei', 'ZJ', 'YN', 'TW', 'TJ', 'shaanxi', 'shanxi', 'sandong', 'sichuan', 'liaoning', 'jiangxi', 'hebei', 'HLJ', 'GZguizhou', 'GX', 'GS'};
provValues = {'广东省', '安徽省', '海南省', '湖北省', '浙江省', '云南省', '台湾省', '天津市','陕西省','山西省','山东省','四川省','辽宁省','江西省','河北省','黑龙江省','贵州省','广西省','甘肃'};
provMap = containers.Map(provKeys, provValues);

% 2. 遍历各省份文件夹执行处理 (采用串行以节约内存)
for i = 1:length(provKeys)
    abbrName = provKeys{i};
    chnName = provMap(abbrName);
    
    fprintf('▶ 正在处理: %s (%d/%d)...\n', chnName, i, length(provKeys));
    
    rasterProvDir = fullfile(rasterBaseDir, abbrName);
    shpProvDir = fullfile(shpBaseDir, chnName);
    
    tifFiles = dir(fullfile(rasterProvDir, '*.tif'));
    if isempty(tifFiles)
        fprintf('  [跳过] 未找到 %s 的 TIF 数据。\n\n', chnName);
        continue; 
    end
    
    baseTiffInfo = geotiffinfo(fullfile(rasterProvDir, tifFiles(1).name));
    baseGeoTags = baseTiffInfo.GeoTIFFTags.GeoKeyDirectoryTag;
    
    % --- 阶段A：基于地理坐标系的无缝镶嵌 ---
    latLimGlobal = [inf, -inf];
    lonLimGlobal = [inf, -inf];
    refObjList = cell(length(tifFiles), 1);
    
    for j = 1:length(tifFiles)
        info = georasterinfo(fullfile(rasterProvDir, tifFiles(j).name)); 
        refObjList{j} = info.RasterReference;
        
        latLimGlobal(1) = min(latLimGlobal(1), info.RasterReference.LatitudeLimits(1));
        latLimGlobal(2) = max(latLimGlobal(2), info.RasterReference.LatitudeLimits(2));
        lonLimGlobal(1) = min(lonLimGlobal(1), info.RasterReference.LongitudeLimits(1));
        lonLimGlobal(2) = max(lonLimGlobal(2), info.RasterReference.LongitudeLimits(2));
    end
    
    cellSize = refObjList{1}.CellExtentInLatitude; 
    globalRef = georefcells(latLimGlobal, lonLimGlobal, cellSize, cellSize);
    
    % 打印出矩阵大小，让你心里有数
    fprintf('  >> 生成底层画布尺寸: %d 行 x %d 列\n', globalRef.RasterSize(1), globalRef.RasterSize(2));
    
    imgClass = 'uint8'; 
    mosaicRaster = zeros(globalRef.RasterSize, imgClass); 
    
    for j = 1:length(tifFiles)
        [img, ref] = readgeoraster(fullfile(rasterProvDir, tifFiles(j).name));
        img = uint8(img);    
        
        rowStart = round((globalRef.LatitudeLimits(2) - ref.LatitudeLimits(2)) / cellSize) + 1;
        colStart = round((ref.LongitudeLimits(1) - globalRef.LongitudeLimits(1)) / cellSize) + 1;
        
        [numRows, numCols] = size(img);
        rowEnd = rowStart + numRows - 1;
        colEnd = colStart + numCols - 1;
        
        maxRow = size(mosaicRaster, 1);
        maxCol = size(mosaicRaster, 2);
        
        mRowStart = max(1, rowStart);
        mRowEnd   = min(maxRow, rowEnd);
        mColStart = max(1, colStart);
        mColEnd   = min(maxCol, colEnd);
        
        iRowStart = 1 + (mRowStart - rowStart);
        iRowEnd   = numRows - (rowEnd - mRowEnd);
        iColStart = 1 + (mColStart - colStart);
        iColEnd   = numCols - (colEnd - mColEnd);
        
        if mRowStart <= mRowEnd && mColStart <= mColEnd
            img_safe = img(iRowStart:iRowEnd, iColStart:iColEnd);
            mosaicRaster(mRowStart:mRowEnd, mColStart:mColEnd) = ...
                max(mosaicRaster(mRowStart:mRowEnd, mColStart:mColEnd), img_safe);
        end
    end
    
    % --- 阶段B：掩膜裁剪 (Masking) ---
    shpFiles = dir(fullfile(shpProvDir, '*.shp'));
    if isempty(shpFiles)
        fprintf('  [警告] 未找到 %s 的 SHP 边界文件，将导出未裁剪的矩形大图。\n', chnName);
    else
        S = shaperead(fullfile(shpProvDir, shpFiles(1).name), 'UseGeoCoords', true);
        mask = false(globalRef.RasterSize);
        
        fprintf('  >> 正在执行高精度边界裁剪 (防闪退局部算法)...\n');
        
        for k = 1:length(S)
            [lat_parts, lon_parts] = polysplit(S(k).Lat, S(k).Lon);
            for p = 1:length(lat_parts)
                [r, c] = geographicToDiscrete(globalRef, lat_parts{p}, lon_parts{p});
                valid = ~isnan(r) & ~isnan(c);
                r = round(r(valid)); % 取整，防范浮点坐标导致的索引越界
                c = round(c(valid));
                
                if length(r) > 2
                    % ======= 【终极防闪退核心：局部包围盒掩膜】 =======
                    % 1. 算出当前这个多边形的局部边界范围
                    minR = max(1, min(r));
                    maxR = min(globalRef.RasterSize(1), max(r));
                    minC = max(1, min(c));
                    maxC = min(globalRef.RasterSize(2), max(c));
                    
                    if minR <= maxR && minC <= maxC
                        % 2. 将全局坐标平移转换为局部小画布的相对坐标
                        local_r = r - minR + 1;
                        local_c = c - minC + 1;
                        
                        % 3. 只在极小的局部画布上调用 poly2mask，彻底避免底层整数溢出！
                        local_mask = poly2mask(local_c, local_r, maxR - minR + 1, maxC - minC + 1);
                        
                        % 4. 将生成好的小块贴纸，贴回全局 mask 矩阵中
                        mask(minR:maxR, minC:maxC) = mask(minR:maxR, minC:maxC) | local_mask;
                    end
                    % ===================================================
                end
            end
        end
        
        mosaicRaster(~mask) = 0; 
    end
    
    % --- 阶段C：输出结果 ---
    outFilename = fullfile(outputDir, sprintf('%s_PV_2017.tif', abbrName));
    geotiffwrite(outFilename, mosaicRaster, globalRef, 'GeoKeyDirectoryTag', baseGeoTags);
    
    fprintf('  ✔ 成功导出: %s_PV_2017.tif\n\n', abbrName);
    
    clear mosaicRaster mask S img img_safe lat_parts lon_parts r c local_mask;
end
fprintf('\n🎉 全部中东部省份处理完毕！\n');