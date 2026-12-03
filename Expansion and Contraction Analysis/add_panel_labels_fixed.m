function add_panel_labels_fixed()
% ========================================================================
% 为论文图片添加紧凑的左上角分图标注
%
% 本版调整：
% 1. 自动裁掉原图四周多余的近白色外边距。
% 2. 标注采用 Arial、12 pt、黑色、加粗、正体。
% 3. 标注紧贴裁剪后的图像内容，不再与图像相隔较远。
% 4. 仅在顶部保留容纳标注所需的窄白边，不遮挡原图内容。
% 5. 输出路径通过输入窗口设置，不调用 uigetdir。
% 6. 每张图片单独输出为 600 DPI TIFF。
%
% 注意：
% 请使用尚未添加 a、b、c 等字母的原始图片。
% 需要 Image Processing Toolbox。
%
% 保存文件名：
% add_panel_labels_fixed.m
% ========================================================================

clc;

%% 1. 标注样式配置

cfg.dpi = 600;

% 与参考图一致的无衬线粗体风格
cfg.fontName = 'Arial';
cfg.fontSizePt = 12;
cfg.fontWeight = 'bold';

% 自动裁剪原图外侧多余白边
cfg.trimWhiteMargins = true;

% RGB三个通道均 >= 254 时视为近白色背景
% 设为255可仅裁剪纯白色外边距
cfg.whiteThreshold = 254;

% 裁剪后保留少量边缘，避免内容紧贴图像边界
cfg.cropPaddingMM = 0.25;

% 标注距最终图片左边缘的距离
cfg.leftInsetMM = 1.0;

% 标注距顶部的距离
cfg.topInsetMM = 0.35;

% 标注与下方图像之间的最小留白
cfg.labelGapMM = 0.35;

% 标注所需的行高系数
cfg.labelLineHeightFactor = 1.20;

% 导出后是否预览第一张成功图片
cfg.showPreview = true;

%% 2. 选择未标注的原始图片

[fileNames, inputFolder] = uigetfile( ...
    {'*.png;*.tif;*.tiff;*.jpg;*.jpeg;*.bmp', ...
     '图像文件 (*.png, *.tif, *.tiff, *.jpg, *.jpeg, *.bmp)'}, ...
    '选择尚未添加分图字母的原始图片，可多选', ...
    'MultiSelect', 'on');

if isequal(fileNames, 0)
    fprintf('已在选择图片步骤取消。\n');
    return;
end

if ischar(fileNames)
    fileNames = {fileNames};
elseif isstring(fileNames)
    fileNames = cellstr(fileNames);
end

fileNames = fileNames(:);

% 按文件名排序，避免标注顺序依赖鼠标选择顺序
fileNames = sort(fileNames);
imageCount = numel(fileNames);

fprintf('已选择 %d 张图片。\n', imageCount);

%% 3. 设置最终宽度、起始字母及字号

dialogOptions = struct( ...
    'Resize', 'on', ...
    'WindowStyle', 'modal', ...
    'Interpreter', 'none');

defaults = {'180', 'a', num2str(cfg.fontSizePt)};

while true

    answer = inputdlg( ...
        { ...
        '每张图片最终宽度（mm，例如180或88）：', ...
        '起始标注字母（例如a、b或aa）：', ...
        '标注字号（pt，参考图风格建议使用12）：'}, ...
        '标注与输出设置', ...
        [1, 65], ...
        defaults, ...
        dialogOptions);

    if isempty(answer)
        fprintf('已在标注参数设置步骤取消。\n');
        return;
    end

    widthMM = str2double(strtrim(answer{1}));
    startLabel = lower(strtrim(answer{2}));
    fontSizePt = str2double(strtrim(answer{3}));

    validWidth = ...
        isfinite(widthMM) && widthMM >= 10;

    validLabel = ...
        ~isempty(regexp(startLabel, '^[a-z]{1,3}$', 'once'));

    validFont = ...
        isfinite(fontSizePt) && ...
        fontSizePt >= 4 && fontSizePt <= 36;

    if validWidth && validLabel && validFont
        break;
    end

    uiwait(errordlg( ...
        { ...
        '请检查输入：', ...
        '图片宽度应为不小于10的数值，单位mm。', ...
        '标注应为1至3个英文字母。', ...
        '字号应在4至36 pt之间。'}, ...
        '参数错误', ...
        'modal'));

    defaults = answer;
end

cfg.widthMM = widthMM;
cfg.fontSizePt = fontSizePt;

%% 4. 自动生成字母并逐张确认

startNumber = lettersToNumber(startLabel);

labels = cell(imageCount, 1);

for k = 1:imageCount
    labels{k} = numberToLetters(startNumber + k - 1);
end

% 每页最多显示6张，避免对话框过高
pageSize = 6;

for firstIndex = 1:pageSize:imageCount

    lastIndex = min(firstIndex + pageSize - 1, imageCount);
    indices = firstIndex:lastIndex;

    prompts = cell(numel(indices), 1);

    for j = 1:numel(indices)

        k = indices(j);

        prompts{j} = sprintf( ...
            '%d. %s\n左上角标注：', ...
            k, fileNames{k});
    end

    labelDefaults = labels(indices);

    while true

        editedLabels = inputdlg( ...
            prompts, ...
            sprintf('确认标注：第%d至%d张', ...
                firstIndex, lastIndex), ...
            [1, 65], ...
            labelDefaults, ...
            dialogOptions);

        if isempty(editedLabels)
            fprintf('已在逐张确认标注步骤取消。\n');
            return;
        end

        valid = true;

        for j = 1:numel(editedLabels)

            editedLabels{j} = ...
                lower(strtrim(editedLabels{j}));

            if isempty(regexp(editedLabels{j}, ...
                    '^[a-z]{1,3}$', 'once'))
                valid = false;
            end
        end

        if valid
            labels(indices) = editedLabels;
            break;
        end

        uiwait(errordlg( ...
            '每个标注请输入1至3个英文字母，例如a、b或aa。', ...
            '标注格式错误', ...
            'modal'));

        labelDefaults = editedLabels;
    end
end

%% 5. 设置输出位置，不调用系统文件夹选择器

defaultOutputParent = inputFolder;

drawnow;

while true

    folderAnswer = inputdlg( ...
        { ...
        ['请输入输出文件夹完整路径。', ...
         '保留默认值即可保存到原图所在目录；', ...
         '程序会自动新建结果子文件夹：']}, ...
        '设置输出文件夹', ...
        [2, 75], ...
        {defaultOutputParent}, ...
        dialogOptions);

    if isempty(folderAnswer)
        fprintf('已在输出路径设置步骤取消，尚未导出图片。\n');
        return;
    end

    outputParent = strtrim(folderAnswer{1});

    % 兼容Windows复制路径时附带的双引号
    if numel(outputParent) >= 2 && ...
            outputParent(1) == '"' && ...
            outputParent(end) == '"'

        outputParent = ...
            strtrim(outputParent(2:end-1));
    end

    if isempty(outputParent)

        uiwait(errordlg( ...
            '输出路径不能为空，请保留默认路径或填写完整文件夹路径。', ...
            '保存路径错误', ...
            'modal'));

        continue;
    end

    defaultOutputParent = outputParent;

    try

        if isfile(outputParent)
            error('指定路径是文件，请填写文件夹路径。');
        end

        if ~isfolder(outputParent)

            [made, why] = mkdir(outputParent);

            if ~made
                error('无法创建文件夹：%s', why);
            end
        end

        if ~isfolder(outputParent)
            error('指定路径不是有效文件夹。');
        end

    catch ME

        uiwait(errordlg( ...
            ME.message, ...
            '保存路径错误', ...
            'modal'));

        continue;
    end

    break;
end

%% 6. 创建独立结果文件夹，避免覆盖原图

timeTag = datestr(now, 'yyyymmdd_HHMMSS');

baseFolder = fullfile(outputParent, ...
    ['Labeled_Images_Compact_', timeTag]);

outputFolder = baseFolder;
suffix = 1;

while isfolder(outputFolder) || isfile(outputFolder)

    outputFolder = sprintf( ...
        '%s_%02d', baseFolder, suffix);

    suffix = suffix + 1;
end

[ok, message] = mkdir(outputFolder);

if ~ok
    error('无法创建输出文件夹：%s', message);
end

fprintf('\n输出文件夹：\n%s\n\n', outputFolder);

%% 7. 逐张裁剪白边、添加标注并导出

outputPaths = repmat({''}, imageCount, 1);
errors = repmat({''}, imageCount, 1);

success = false(imageCount, 1);

originalWidth = nan(imageCount, 1);
originalHeight = nan(imageCount, 1);

croppedWidth = nan(imageCount, 1);
croppedHeight = nan(imageCount, 1);

exportWidth = nan(imageCount, 1);
exportHeight = nan(imageCount, 1);

progress = waitbar(0, ...
    '正在裁剪外边距并添加左上角标注……');

progressCleanup = onCleanup( ...
    @() closeIfValid(progress)); %#ok<NASGU>

for k = 1:imageCount

    if isgraphics(progress)

        waitbar((k-1)/imageCount, progress, ...
            sprintf('处理第%d/%d张，标注：%s', ...
                k, imageCount, labels{k}));
    end

    try

        inputPath = fullfile(inputFolder, fileNames{k});

        img = readRGBImage(inputPath);

        originalHeight(k) = size(img, 1);
        originalWidth(k) = size(img, 2);

        % 仅裁掉外围空白，不裁掉包围框内的内容
        if cfg.trimWhiteMargins

            img = trimOuterWhiteMargins( ...
                img, cfg.whiteThreshold);
        end

        croppedHeight(k) = size(img, 1);
        croppedWidth(k) = size(img, 2);

        [~, baseName, ~] = fileparts(fileNames{k});

        outputName = sprintf( ...
            '%03d_%s_label_%s_600DPI.tif', ...
            k, baseName, labels{k});

        outputPath = fullfile(outputFolder, outputName);

        [outW, outH] = exportCompactLabeledImage( ...
            img, labels{k}, outputPath, cfg);

        outputPaths{k} = outputPath;

        exportWidth(k) = outW;
        exportHeight(k) = outH;

        success(k) = true;

        fprintf('已完成 [%s]：%s\n', ...
            labels{k}, outputPath);

        fprintf('  原图：%d × %d px\n', ...
            originalWidth(k), originalHeight(k));

        fprintf('  裁剪外白边后：%d × %d px\n', ...
            croppedWidth(k), croppedHeight(k));

        fprintf('  输出：%d × %d px，%d DPI\n\n', ...
            outW, outH, cfg.dpi);

    catch ME

        errors{k} = ME.message;

        fprintf(2, '处理失败：%s\n原因：%s\n\n', ...
            fileNames{k}, ME.message);
    end

    if isgraphics(progress)
        waitbar(k/imageCount, progress);
    end
end

closeIfValid(progress);

%% 8. 保存文件与标注对应关系

sourceNames = fileNames(:);

manifest = table( ...
    sourceNames, ...
    labels, ...
    outputPaths, ...
    success, ...
    originalWidth, ...
    originalHeight, ...
    croppedWidth, ...
    croppedHeight, ...
    exportWidth, ...
    exportHeight, ...
    errors, ...
    'VariableNames', { ...
    'SourceFile', ...
    'PanelLabel', ...
    'OutputFile', ...
    'Success', ...
    'OriginalWidth_px', ...
    'OriginalHeight_px', ...
    'CroppedWidth_px', ...
    'CroppedHeight_px', ...
    'ExportWidth_px', ...
    'ExportHeight_px', ...
    'ErrorMessage'});

try

    writetable(manifest, ...
        fullfile(outputFolder, 'Label_File_Mapping.csv'));

catch ME

    fprintf(2, '对应关系清单保存失败：%s\n', ME.message);
end

%% 9. 完成提示

successCount = sum(success);

resultMessage = sprintf( ...
    ['处理完成。\n\n', ...
     '成功：%d张\n失败：%d张\n\n', ...
     '标注：Arial %.1f pt、黑色、加粗\n', ...
     '位置：紧贴图像内容的左上方\n', ...
     '输出：600 DPI TIFF\n\n', ...
     '保存位置：\n%s'], ...
    successCount, ...
    imageCount-successCount, ...
    cfg.fontSizePt, ...
    outputFolder);

if successCount == imageCount
    msgbox(resultMessage, '导出完成');
else
    warndlg(resultMessage, '处理结果');
end

%% 10. 预览第一张成功结果

if cfg.showPreview

    firstSuccess = find(success, 1, 'first');

    if ~isempty(firstSuccess)

        try

            preview = imread(outputPaths{firstSuccess});

            figure( ...
                'Name', '紧凑左上角标注预览', ...
                'NumberTitle', 'off', ...
                'Color', 'w');

            imshow(preview, ...
                'InitialMagnification', 'fit');

        catch ME

            fprintf(2, ...
                '图片已导出，但预览失败：%s\n', ...
                ME.message);
        end
    end
end

end


%% ========================================================================
% 读取图片，并转为白色背景RGB
%% ========================================================================
function img = readRGBImage(filePath)

[img, map, alpha] = imread(filePath);

% 索引图转RGB
if ~isempty(map)
    img = ind2rgb(img, map);
end

img = im2uint8(img);

% 灰度图转RGB
if size(img, 3) == 1

    img = repmat(img, [1, 1, 3]);

elseif size(img, 3) ~= 3

    error('不支持该图片的颜色通道格式：%s', filePath);
end

% 将透明区域合成为白色
if ~isempty(alpha)

    alpha = im2double(alpha);

    if size(alpha,1) ~= size(img,1) || ...
            size(alpha,2) ~= size(img,2)

        error('图片透明度通道尺寸与图像不一致。');
    end

    % 按通道处理，减少临时数组占用
    for c = 1:3

        channel = double(img(:,:,c));

        if size(alpha,3) == 1
            channelAlpha = alpha;
        else
            channelAlpha = alpha(:,:,c);
        end

        img(:,:,c) = uint8(round( ...
            channel .* channelAlpha + ...
            255 .* (1-channelAlpha)));
    end
end

end


%% ========================================================================
% 裁剪外围近白色边距
% 只取全部非白色内容的包围框，内部留白不变
%% ========================================================================
function img = trimOuterWhiteMargins(img, threshold)

threshold = uint8(threshold);

% 任一RGB通道低于阈值，视为内容
contentMask = ...
    img(:,:,1) < threshold | ...
    img(:,:,2) < threshold | ...
    img(:,:,3) < threshold;

contentRows = find(any(contentMask, 2));
contentCols = find(any(contentMask, 1));

clear contentMask;

% 全白图片保持原样
if isempty(contentRows) || isempty(contentCols)
    return;
end

topRow = contentRows(1);
bottomRow = contentRows(end);

leftCol = contentCols(1);
rightCol = contentCols(end);

img = img(topRow:bottomRow, leftCol:rightCol, :);

end


%% ========================================================================
% 添加紧凑左上角标注并导出600 DPI TIFF
%% ========================================================================
function [outputWidth, outputHeight] = ...
    exportCompactLabeledImage(img, label, outputPath, cfg)

% 最终图片宽度，单位像素
outputWidth = round(cfg.widthMM / 25.4 * cfg.dpi);

% 裁剪后图像周围保留少量保护边缘
padding = max(0, round( ...
    cfg.cropPaddingMM / 25.4 * cfg.dpi));

contentWidth = outputWidth - 2*padding;

if contentWidth < 10
    error('输出宽度过小，无法容纳图片内容。');
end

% 保持图像内容的宽高比
contentHeight = max(1, round( ...
    size(img,1) * contentWidth / size(img,2)));

resized = imresize(img, ...
    [contentHeight, contentWidth], ...
    'bicubic');

% 根据字号计算顶部所需空间
fontHeightMM = cfg.fontSizePt / 72 * 25.4;

labelBandMM = ...
    cfg.topInsetMM + ...
    cfg.labelLineHeightFactor * fontHeightMM + ...
    cfg.labelGapMM;

labelBand = max(1, ceil( ...
    labelBandMM / 25.4 * cfg.dpi));

leftInset = cfg.leftInsetMM / 25.4 * cfg.dpi;
topInset = cfg.topInsetMM / 25.4 * cfg.dpi;

% 顶部窄标注区 + 图像内容及保护边缘
outputHeight = ...
    labelBand + padding + contentHeight + padding;

canvas = repmat(uint8(255), ...
    [outputHeight, outputWidth, 3]);

rowStart = labelBand + padding + 1;
rowEnd = rowStart + contentHeight - 1;

colStart = padding + 1;
colEnd = colStart + contentWidth - 1;

canvas(rowStart:rowEnd, colStart:colEnd, :) = resized;

clear resized;

% 按最终物理尺寸创建离屏图窗，统一字号和导出尺寸
widthInch = outputWidth / cfg.dpi;
heightInch = outputHeight / cfg.dpi;

exportFig = figure( ...
    'Visible', 'off', ...
    'Color', 'w', ...
    'Units', 'inches', ...
    'Position', [0.5 0.5 widthInch heightInch], ...
    'MenuBar', 'none', ...
    'ToolBar', 'none', ...
    'NumberTitle', 'off', ...
    'InvertHardcopy', 'off');

figureCleanup = onCleanup( ...
    @() closeIfValid(exportFig)); %#ok<NASGU>

ax = axes( ...
    'Parent', exportFig, ...
    'Units', 'normalized', ...
    'Position', [0 0 1 1]);

image(ax, ...
    'CData', canvas, ...
    'XData', [1 outputWidth], ...
    'YData', [1 outputHeight]);

clear canvas;

set(ax, ...
    'XLim', [0.5 outputWidth+0.5], ...
    'YLim', [0.5 outputHeight+0.5], ...
    'YDir', 'reverse', ...
    'Visible', 'off', ...
    'DataAspectRatioMode', 'auto', ...
    'PlotBoxAspectRatioMode', 'auto');

if isprop(ax, 'Toolbar')
    ax.Toolbar.Visible = 'off';
end

if exist('disableDefaultInteractivity', 'file') == 2
    disableDefaultInteractivity(ax);
end

hold(ax, 'on');

% 标注紧贴左上角；顶部区域只容纳字母，不覆盖图像
labelHandle = text(ax, ...
    0.5 + leftInset, ...
    0.5 + topInset, ...
    label, ...
    'FontName', cfg.fontName, ...
    'FontUnits', 'points', ...
    'FontSize', cfg.fontSizePt, ...
    'FontWeight', cfg.fontWeight, ...
    'FontAngle', 'normal', ...
    'Color', 'k', ...
    'HorizontalAlignment', 'left', ...
    'VerticalAlignment', 'top', ...
    'Interpreter', 'none', ...
    'Clipping', 'off');

hold(ax, 'off');

set(exportFig, ...
    'PaperUnits', 'inches', ...
    'PaperPosition', [0 0 widthInch heightInch], ...
    'PaperSize', [widthInch heightInch], ...
    'PaperPositionMode', 'manual');

drawnow;

% 核对字母是否仍位于顶部预留区域
labelExtent = get(labelHandle, 'Extent');

if labelExtent(2) + labelExtent(4) > labelBand + 0.5

    warning( ...
        '标注字体的实际高度较大，可将labelLineHeightFactor适当调高。');
end

if ~isgraphics(exportFig, 'figure')
    error('导出图窗无效，无法保存。');
end

print(exportFig, outputPath, ...
    '-dtiff', sprintf('-r%d', cfg.dpi));

end


%% ========================================================================
% 字母转序号：a -> 1，z -> 26，aa -> 27
%% ========================================================================
function number = lettersToNumber(letters)

number = 0;

for k = 1:numel(letters)

    number = number * 26 + ...
        double(letters(k)) - double('a') + 1;
end

end


%% ========================================================================
% 序号转字母：1 -> a，26 -> z，27 -> aa
%% ========================================================================
function letters = numberToLetters(number)

letters = '';

while number > 0

    remainder = mod(number-1, 26);

    letters = [ ...
        char(double('a')+remainder), letters]; %#ok<AGROW>

    number = floor((number-1)/26);
end

end


%% ========================================================================
% 安全关闭图窗
%% ========================================================================
function closeIfValid(handle)

if isgraphics(handle)
    delete(handle);
end

end