% =========================================================================
% 单省份单年份光伏切片无缝镶嵌脚本 (大矩形极简版)
% 核心特性: 纯净直接、内存极简 (uint8)、保留防越界格网对齐
% =========================================================================

clear; clc;

% 1. 配置输入与输出路径 (👉 每次跑新省份，只需要修改这里 👈)
inputDir = 'F:\小实验\8期\2017\GS';    % 你存放某个省份所有切片的文件夹
outputDir = 'F:\小实验\output\2017_Clipped';   % 结果输出的文件夹
outputFileName = 'GS_PV_2017_FullRect.tif';        % 你想要保存的文件名

% -------------------------------------------------------------------------
% 以下核心逻辑自动执行，无需修改
% -------------------------------------------------------------------------

if ~exist(outputDir, 'dir')
    mkdir(outputDir);
end

% 获取输入文件夹下所有的 .tif 切片文件
tifFiles = dir(fullfile(inputDir, '*.tif'));
if isempty(tifFiles)
    error('错误: 在指定的输入文件夹中未找到任何 .tif 文件！请检查路径。');
end

fprintf('======================================================\n');
fprintf('▶ 正在无缝拼接: %s (共找到 %d 个切片)\n', outputFileName, length(tifFiles));
fprintf('======================================================\n');

% 读取首张切片的关键元数据与投影标签
baseTiffInfo = geotiffinfo(fullfile(inputDir, tifFiles(1).name));
baseGeoTags = baseTiffInfo.GeoTIFFTags.GeoKeyDirectoryTag;

% --- 阶段A：极端经纬度边界解算 ---
fprintf('>> 阶段1/3: 正在计算全局边界...\n');
latLimGlobal = [inf, -inf];
lonLimGlobal = [inf, -inf];
refObjList = cell(length(tifFiles), 1);

for j = 1:length(tifFiles)
    info = georasterinfo(fullfile(inputDir, tifFiles(j).name)); 
    refObjList{j} = info.RasterReference;
    
    latLimGlobal(1) = min(latLimGlobal(1), info.RasterReference.LatitudeLimits(1));
    latLimGlobal(2) = max(latLimGlobal(2), info.RasterReference.LatitudeLimits(2));
    lonLimGlobal(1) = min(lonLimGlobal(1), info.RasterReference.LongitudeLimits(1));
    lonLimGlobal(2) = max(lonLimGlobal(2), info.RasterReference.LongitudeLimits(2));
end

cellSize = refObjList{1}.CellExtentInLatitude; 
globalRef = georefcells(latLimGlobal, lonLimGlobal, cellSize, cellSize);

fprintf('>> 阶段2/3: 生成底层画布 (尺寸: %d 行 x %d 列)\n', globalRef.RasterSize(1), globalRef.RasterSize(2));

% --- 阶段B：低内存大矩阵初始化 ---
imgClass = 'uint8'; 
mosaicRaster = zeros(globalRef.RasterSize, imgClass); 

% --- 阶段C：精确网格映射与像素级拼接 ---
fprintf('>> 阶段3/3: 正在逐个写入切片数据...\n');
for j = 1:length(tifFiles)
    [img, ref] = readgeoraster(fullfile(inputDir, tifFiles(j).name));
    img = uint8(img);    
    
    % 基于空间分辨率进行网格转换，消除边界处浮点型 NaN 错位隐患
    rowStart = round((globalRef.LatitudeLimits(2) - ref.LatitudeLimits(2)) / cellSize) + 1;
    colStart = round((ref.LongitudeLimits(1) - globalRef.LongitudeLimits(1)) / cellSize) + 1;
    
    [numRows, numCols] = size(img);
    rowEnd = rowStart + numRows - 1;
    colEnd = colStart + numCols - 1;
    
    maxRow = size(mosaicRaster, 1);
    maxCol = size(mosaicRaster, 2);
    
    % 限制边界范围，实行防御性安全控制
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
        % 采用最大值重叠规则拼接
        mosaicRaster(mRowStart:mRowEnd, mColStart:mColEnd) = ...
            max(mosaicRaster(mRowStart:mRowEnd, mColStart:mColEnd), img_safe);
    end
end

% --- 阶段D：大矩形标准 GeoTIFF 输出 ---
outFilename = fullfile(outputDir, outputFileName);
geotiffwrite(outFilename, mosaicRaster, globalRef, 'GeoKeyDirectoryTag', baseGeoTags);

fprintf('\n🎉 拼接完成！成功输出: %s\n', outFilename);