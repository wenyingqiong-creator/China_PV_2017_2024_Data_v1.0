function pintu()
% =========================================================================
% 两图交互拼接：左上角固定a/b + 紧凑排版 + 600 DPI
%
% 功能：
% 1. 分别选择两张图片
% 2. 可选择上下排列或左右排列
% 3. 支持拖拽互换、点击互换、按钮互换
% 4. 字母按位置固定，不随图片移动：
%       上下排列：上a、下b
%       左右排列：左a、右b
% 5. a、b位于各区域左上角的窄白边内
% 6. Arial、8 pt、黑色、加粗、正体
% 7. 默认图间距0 mm，标注区域高度3.4 mm
% 8. 保持原图宽高比，导出600 DPI TIFF
%
% MATLAB R2020a及以上
% 需要Image Processing Toolbox
%
% 保存为pintu.m，命令行运行：
% pintu
% =========================================================================

    clc;

    %% 1. 选择图片

    filters = { ...
        '*.png;*.tif;*.tiff;*.jpg;*.jpeg;*.bmp', ...
        '图像文件 (*.png, *.tif, *.tiff, *.jpg, *.jpeg, *.bmp)'};

    [name1, folder1] = uigetfile( ...
        filters, '选择第一张图片，例如时间分布图');

    if isequal(name1, 0)
        return;
    end

    [name2, folder2] = uigetfile( ...
        filters, '选择第二张图片，例如空间分布图', folder1);

    if isequal(name2, 0)
        return;
    end

    try
        img1 = readRGBImage(fullfile(folder1, name1));
        img2 = readRGBImage(fullfile(folder2, name2));
    catch ME
        errordlg(ME.message, '读取图片失败');
        return;
    end

    %% 2. 选择初始排列方式

    layoutAnswer = questdlg( ...
        '请选择排列方式，预览时仍可切换。', ...
        '排列方式', ...
        '上下排列', '左右排列', '上下排列');

    if isempty(layoutAnswer)
        return;
    end

    if strcmp(layoutAnswer, '上下排列')
        initialLayout = 1;
    else
        initialLayout = 2;
    end

    %% 3. 设置输出尺寸
    % 默认间距0 mm，使两图更紧凑
    % 标注区域不计入这里的图间距

    answer = inputdlg( ...
        { ...
        '最终整图宽度（mm）：', ...
        '两张图之间的额外间距（mm，紧凑排列建议0）：'}, ...
        '导出尺寸设置', ...
        [1, 52], ...
        {'180', '0'});

    if isempty(answer)
        return;
    end

    widthMM = str2double(answer{1});
    gapMM = str2double(answer{2});

    if ~isfinite(widthMM) || widthMM <= 0 || ...
            ~isfinite(gapMM) || gapMM < 0 || gapMM >= widthMM

        errordlg( ...
            '整图宽度必须为正数；间距必须非负且小于整图宽度。', ...
            '参数错误');
        return;
    end

    %% 4. 状态与样式

    S = struct();

    S.images = {img1, img2};

    % 图片顺序可以改变
    S.order = [1, 2];

    % 字母始终绑定位置
    S.slotLabels = {'a', 'b'};

    % 1=上下，2=左右
    S.layout = initialLayout;

    S.dpi = 600;
    S.widthMM = widthMM;
    S.gapMM = gapMM;

    S.fontName = 'Arial';
    S.labelFontPt = 8;

    % 紧凑标注区域：由上一版4 mm缩小至3.4 mm
    S.labelBandMM = 3.4;

    % 字母距各区域左边缘的距离
    S.labelInsetMM = 1.0;

    S.selected = [];
    S.dragSource = [];

    S.canvas = [];
    S.rects = [];
    S.labelPositions = [];

    S.outFolder = folder1;

    %% 5. 创建交互窗口

    fig = figure( ...
        'Name', '紧凑拼图：左上角固定a/b，600 DPI', ...
        'NumberTitle', 'off', ...
        'Color', [0.16, 0.16, 0.16], ...
        'Units', 'pixels', ...
        'Position', [100, 70, 1150, 820], ...
        'MenuBar', 'none', ...
        'ToolBar', 'none');

    ax = axes( ...
        'Parent', fig, ...
        'Units', 'normalized', ...
        'Position', [0.035, 0.17, 0.93, 0.79], ...
        'Visible', 'off');

    uicontrol( ...
        'Parent', fig, ...
        'Style', 'text', ...
        'Units', 'normalized', ...
        'Position', [0.035, 0.105, 0.095, 0.035], ...
        'String', '排列方式：', ...
        'FontSize', 11, ...
        'ForegroundColor', 'w', ...
        'BackgroundColor', [0.16, 0.16, 0.16], ...
        'HorizontalAlignment', 'left');

    layoutMenu = uicontrol( ...
        'Parent', fig, ...
        'Style', 'popupmenu', ...
        'Units', 'normalized', ...
        'Position', [0.13, 0.107, 0.16, 0.035], ...
        'String', {'上下排列', '左右排列'}, ...
        'Value', S.layout, ...
        'FontSize', 11, ...
        'Callback', @changeLayout);

    uicontrol( ...
        'Parent', fig, ...
        'Style', 'pushbutton', ...
        'Units', 'normalized', ...
        'Position', [0.32, 0.102, 0.16, 0.045], ...
        'String', '交换图片位置', ...
        'FontSize', 11, ...
        'Callback', @swapButton);

    exportButton = uicontrol( ...
        'Parent', fig, ...
        'Style', 'pushbutton', ...
        'Units', 'normalized', ...
        'Position', [0.53, 0.102, 0.25, 0.045], ...
        'String', '导出600 DPI TIFF', ...
        'FontSize', 11, ...
        'FontWeight', 'bold', ...
        'Callback', @exportImage);

    statusText = uicontrol( ...
        'Parent', fig, ...
        'Style', 'text', ...
        'Units', 'normalized', ...
        'Position', [0.035, 0.052, 0.93, 0.032], ...
        'String', '', ...
        'FontSize', 10, ...
        'ForegroundColor', [0.88, 0.88, 0.88], ...
        'BackgroundColor', [0.16, 0.16, 0.16], ...
        'HorizontalAlignment', 'left');

    uicontrol( ...
        'Parent', fig, ...
        'Style', 'text', ...
        'Units', 'normalized', ...
        'Position', [0.035, 0.012, 0.93, 0.030], ...
        'String', ...
        ['拖拽或先后点击两图可交换图片。', ...
         '字母固定在各区域左上角：上a下b；左a右b。'], ...
        'FontSize', 10, ...
        'ForegroundColor', [0.88, 0.88, 0.88], ...
        'BackgroundColor', [0.16, 0.16, 0.16], ...
        'HorizontalAlignment', 'left');

    previewLabels = gobjects(0);

    try
        rebuild();
    catch ME
        delete(fig);
        errordlg(ME.message, '无法生成拼图');
        return;
    end

    set(fig, 'SizeChangedFcn', @resizePreview);

    %% ================= 嵌套回调函数 =================

    function rebuild()

        [newCanvas, newRects, newPositions] = composeCanvas(S);

        S.canvas = newCanvas;
        S.rects = newRects;
        S.labelPositions = newPositions;

        renderPreview();

    end

    function renderPreview()

        cla(ax);

        H = size(S.canvas, 1);
        W = size(S.canvas, 2);

        hImage = image(ax, ...
            'CData', S.canvas, ...
            'XData', [1, W], ...
            'YData', [1, H]);

        set(hImage, 'ButtonDownFcn', @mouseDown);

        set(ax, ...
            'XLim', [0.5, W + 0.5], ...
            'YLim', [0.5, H + 0.5], ...
            'YDir', 'reverse', ...
            'DataAspectRatio', [1, 1, 1], ...
            'Visible', 'off', ...
            'ButtonDownFcn', @mouseDown);

        hold(ax, 'on');

        previewLabels = gobjects(2, 1);

        for slot = 1:2

            % 按位置取字母，与图片身份无关
            previewLabels(slot) = text(ax, ...
                S.labelPositions(slot, 1), ...
                S.labelPositions(slot, 2), ...
                S.slotLabels{slot}, ...
                'FontName', S.fontName, ...
                'FontWeight', 'bold', ...
                'FontAngle', 'normal', ...
                'Color', 'k', ...
                'HorizontalAlignment', 'left', ...
                'VerticalAlignment', 'middle', ...
                'Interpreter', 'none', ...
                'HitTest', 'off', ...
                'Clipping', 'on');

        end

        % 选中框仅用于交互预览，不导出
        if ~isempty(S.selected)

            rectangle(ax, ...
                'Position', S.rects(S.selected, :), ...
                'EdgeColor', [0.9, 0.15, 0.15], ...
                'LineWidth', 1.5, ...
                'HitTest', 'off');

        end

        hold(ax, 'off');

        actualWidthMM = W / S.dpi * 25.4;
        actualHeightMM = H / S.dpi * 25.4;

        if S.layout == 1
            layoutName = '上下排列：上a，下b';
        else
            layoutName = '左右排列：左a，右b';
        end

        set(statusText, 'String', sprintf( ...
            '%s | %d × %d像素 | %.2f × %.2f mm | 间距%.1f mm | 600 DPI', ...
            layoutName, W, H, ...
            actualWidthMM, actualHeightMM, S.gapMM));

        drawnow;
        updatePreviewFont();

    end

    function updatePreviewFont()
        % 预览文字随整图缩放
        % 正式导出仍固定为8 pt

        if isempty(S.canvas) || isempty(previewLabels)
            return;
        end

        H = size(S.canvas, 1);
        W = size(S.canvas, 2);

        position = getpixelposition(ax, true);

        displayScale = min(position(3) / W, position(4) / H);

        fontPixels = S.labelFontPt / 72 * S.dpi * displayScale;

        for k = 1:numel(previewLabels)

            if isgraphics(previewLabels(k))
                set(previewLabels(k), ...
                    'FontUnits', 'pixels', ...
                    'FontSize', max(1, fontPixels));
            end

        end

    end

    function resizePreview(~, ~)
        updatePreviewFont();
    end

    function changeLayout(~, ~)

        previousLayout = S.layout;

        S.layout = get(layoutMenu, 'Value');
        S.selected = [];
        S.dragSource = [];

        set(fig, 'WindowButtonUpFcn', []);

        try
            rebuild();
        catch ME
            S.layout = previousLayout;
            set(layoutMenu, 'Value', previousLayout);
            rebuild();
            errordlg(ME.message, '排列设置错误');
        end

    end

    function swapButton(~, ~)
        swapOrder();
    end

    function swapOrder()
        % 只交换图片，字母仍按位置固定

        S.order = fliplr(S.order);

        S.selected = [];
        S.dragSource = [];

        set(fig, 'WindowButtonUpFcn', []);

        rebuild();

    end

    function mouseDown(~, ~)

        slot = findSlot();

        if isempty(slot)
            return;
        end

        % 第二次点击另一张图：直接交换
        if ~isempty(S.selected) && S.selected ~= slot
            swapOrder();
            return;
        end

        S.selected = slot;
        S.dragSource = slot;

        renderPreview();

        set(fig, 'WindowButtonUpFcn', @mouseUp);

    end

    function mouseUp(~, ~)

        set(fig, 'WindowButtonUpFcn', []);

        source = S.dragSource;
        S.dragSource = [];

        if isempty(source)
            return;
        end

        target = findSlot();

        if ~isempty(target) && target ~= source
            swapOrder();
        end

    end

    function slot = findSlot()

        slot = [];

        point = get(ax, 'CurrentPoint');

        x = point(1, 1);
        y = point(1, 2);

        for k = 1:2

            rect = S.rects(k, :);

            insideX = x >= rect(1) && ...
                x < rect(1) + rect(3);

            insideY = y >= rect(2) && ...
                y < rect(2) + rect(4);

            if insideX && insideY
                slot = k;
                return;
            end

        end

    end

    function exportImage(~, ~)

        if S.layout == 1
            layoutTag = 'Vertical';
        else
            layoutTag = 'Horizontal';
        end

        defaultName = sprintf( ...
            'PV_Merged_%s_TopLeft_ab_600DPI.tif', layoutTag);

        [outputName, outputFolder] = uiputfile( ...
            {'*.tif', 'TIFF image (*.tif)'}, ...
            '保存600 DPI拼图', ...
            fullfile(S.outFolder, defaultName));

        if isequal(outputName, 0)
            return;
        end

        outputPath = fullfile(outputFolder, outputName);

        set(exportButton, 'Enable', 'off');

        restoreButton = onCleanup( ...
            @() enableIfValid(exportButton)); %#ok<NASGU>

        exportFig = [];

        try

            H = size(S.canvas, 1);
            W = size(S.canvas, 2);

            % 输出物理尺寸由像素数和600 DPI决定
            widthInch = W / S.dpi;
            heightInch = H / S.dpi;

            previewScale = min(1000 / W, 900 / H);

            windowWidth = max(100, round(W * previewScale));
            windowHeight = max(100, round(H * previewScale));

            exportFig = figure( ...
                'Visible', 'off', ...
                'Color', 'w', ...
                'Units', 'pixels', ...
                'Position', [50, 50, windowWidth, windowHeight], ...
                'MenuBar', 'none', ...
                'ToolBar', 'none', ...
                'InvertHardcopy', 'off', ...
                'Renderer', 'painters');

            exportAx = axes( ...
                'Parent', exportFig, ...
                'Units', 'normalized', ...
                'Position', [0, 0, 1, 1]);

            image(exportAx, ...
                'CData', S.canvas, ...
                'XData', [1, W], ...
                'YData', [1, H]);

            set(exportAx, ...
                'XLim', [0.5, W + 0.5], ...
                'YLim', [0.5, H + 0.5], ...
                'YDir', 'reverse', ...
                'Visible', 'off', ...
                'DataAspectRatioMode', 'auto', ...
                'PlotBoxAspectRatioMode', 'auto');

            hold(exportAx, 'on');

            for slot = 1:2

                % 导出标注：按位置固定，左对齐
                text(exportAx, ...
                    S.labelPositions(slot, 1), ...
                    S.labelPositions(slot, 2), ...
                    S.slotLabels{slot}, ...
                    'FontName', S.fontName, ...
                    'FontUnits', 'points', ...
                    'FontSize', S.labelFontPt, ...
                    'FontWeight', 'bold', ...
                    'FontAngle', 'normal', ...
                    'Color', 'k', ...
                    'HorizontalAlignment', 'left', ...
                    'VerticalAlignment', 'middle', ...
                    'Interpreter', 'none', ...
                    'Clipping', 'on');

            end

            hold(exportAx, 'off');

            set(exportFig, ...
                'PaperUnits', 'inches', ...
                'PaperPosition', ...
                    [0, 0, widthInch, heightInch], ...
                'PaperSize', [widthInch, heightInch], ...
                'PaperPositionMode', 'manual');

            drawnow;

            print(exportFig, outputPath, '-dtiff', '-r600');

            close(exportFig);
            exportFig = [];

            S.outFolder = outputFolder;

            info = imfinfo(outputPath);

            if S.layout == 1
                labelDescription = '上方a，下方b';
            else
                labelDescription = '左侧a，右侧b';
            end

            msgbox(sprintf( ...
                ['导出成功！\n\n%s\n\n', ...
                 '像素尺寸：%d × %d\n', ...
                 '分辨率：600 DPI\n', ...
                 '标注：%s，均位于各区域左上角\n', ...
                 '字体：Arial、8 pt、黑色加粗正体\n', ...
                 '额外图间距：%.1f mm'], ...
                outputPath, ...
                info(1).Width, info(1).Height, ...
                labelDescription, S.gapMM), ...
                '导出完成');

            fprintf('\n已导出：%s\n', outputPath);
            fprintf('实际像素尺寸：%d × %d\n', ...
                info(1).Width, info(1).Height);

        catch ME

            if ~isempty(exportFig) && isgraphics(exportFig)
                close(exportFig);
            end

            errordlg(sprintf('导出失败：\n%s', ME.message), ...
                '导出错误');

        end

    end

end

%% ================= 读取并统一为RGB =================

function img = readRGBImage(filePath)

    [img, map, alpha] = imread(filePath);

    if ~isempty(map)
        img = ind2rgb(img, map);
    end

    img = im2uint8(img);

    if size(img, 3) == 1

        img = repmat(img, [1, 1, 3]);

    elseif size(img, 3) ~= 3

        error('图片必须为RGB图、灰度图或索引图：%s', filePath);

    end

    % 透明区域与白色背景合成
    if ~isempty(alpha)

        alpha = im2double(alpha);

        if size(alpha, 3) == 1
            alpha = repmat(alpha, [1, 1, 3]);
        end

        img = uint8(round( ...
            double(img) .* alpha + 255 .* (1 - alpha)));

    end

end

%% ================= 紧凑画布组装 =================

function [canvas, rects, labelPositions] = composeCanvas(S)

    fullWidth = max(1, round(S.widthMM / 25.4 * S.dpi));

    gap = max(0, round(S.gapMM / 25.4 * S.dpi));

    labelBand = max(1, ...
        round(S.labelBandMM / 25.4 * S.dpi));

    labelInset = max(1, ...
        round(S.labelInsetMM / 25.4 * S.dpi));

    img1 = S.images{S.order(1)};
    img2 = S.images{S.order(2)};

    ratio1 = size(img1, 2) / size(img1, 1);
    ratio2 = size(img2, 2) / size(img2, 1);

    rects = zeros(2, 4);
    labelPositions = zeros(2, 2);

    if S.layout == 1

        %% 上下排列：两张图片等宽

        if fullWidth < 2 * labelInset + labelBand
            error('整图宽度过小，无法容纳左上角标注。');
        end

        height1 = max(1, round(fullWidth / ratio1));
        height2 = max(1, round(fullWidth / ratio2));

        scaled1 = imresize(img1, [height1, fullWidth]);
        scaled2 = imresize(img2, [height2, fullWidth]);

        panelHeight1 = labelBand + height1;
        panelHeight2 = labelBand + height2;

        fullHeight = panelHeight1 + gap + panelHeight2;

        canvas = repmat(uint8(255), ...
            [fullHeight, fullWidth, 3]);

        % 第一张图片
        rowStart1 = labelBand + 1;

        canvas(rowStart1:rowStart1 + height1 - 1, :, :) = ...
            scaled1;

        % 第二张图片
        panelTop2 = panelHeight1 + gap;
        rowStart2 = panelTop2 + labelBand + 1;

        canvas(rowStart2:rowStart2 + height2 - 1, :, :) = ...
            scaled2;

        rects(1, :) = ...
            [0.5, 0.5, fullWidth, panelHeight1];

        rects(2, :) = ...
            [0.5, panelTop2 + 0.5, fullWidth, panelHeight2];

    else

        %% 左右排列：两张图片等高

        availableWidth = fullWidth - gap;

        if availableWidth < 2
            error('整图宽度过小或间距过大。');
        end

        commonHeight = max(1, ...
            round(availableWidth / (ratio1 + ratio2)));

        width1 = round( ...
            availableWidth * ratio1 / (ratio1 + ratio2));

        width1 = max(1, min(availableWidth - 1, width1));
        width2 = availableWidth - width1;

        if min(width1, width2) < 2 * labelInset + labelBand
            error(['某张图片区域过窄，无法容纳标注。', ...
                   '请增大整图宽度或选择上下排列。']);
        end

        scaled1 = imresize(img1, [commonHeight, width1]);
        scaled2 = imresize(img2, [commonHeight, width2]);

        fullHeight = labelBand + commonHeight;

        canvas = repmat(uint8(255), ...
            [fullHeight, fullWidth, 3]);

        rowStart = labelBand + 1;
        colStart2 = width1 + gap + 1;

        canvas(rowStart:end, 1:width1, :) = scaled1;
        canvas(rowStart:end, colStart2:end, :) = scaled2;

        rects(1, :) = ...
            [0.5, 0.5, width1, fullHeight];

        rects(2, :) = ...
            [width1 + gap + 0.5, 0.5, width2, fullHeight];

    end

    %% 固定在各自区域左上角
    % 第一个位置始终为a，第二个位置始终为b

    for slot = 1:2

        rect = rects(slot, :);

        % 距区域左边缘1 mm
        labelPositions(slot, 1) = ...
            rect(1) + labelInset;

        % 位于顶部窄白边中央
        labelPositions(slot, 2) = ...
            rect(2) + labelBand / 2;

    end

end

%% ================= 恢复导出按钮 =================

function enableIfValid(buttonHandle)

    if isgraphics(buttonHandle)
        set(buttonHandle, 'Enable', 'on');
    end

end