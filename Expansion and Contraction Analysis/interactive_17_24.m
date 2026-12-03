function pintu()
    % =========================================================================
    % 交互式学术论文拼图排版工具 (支持拖拽互换 + 强制缩放 + a,b,c标注 + 600 DPI)
    % =========================================================================
    clear; close all; clc;
    
    %% 1. 输入网格与图像尺寸参数
    prompt = { ...
        '纵向图片数量（高 / 行数）：', ...
        '横向图片数量（宽 / 列数）：', ...
        '单张子图高度 (像素)：', ...
        '单张子图宽度 (像素)：', ...
        '子图间隙 (像素，0为无缝贴合)：'};
    dlgtitle = '拼图规格设置';
    dims = [1 45];
    definput = {'3', '6', '600', '600', '0'}; % 默认 3 行 6 列，无缝拼接
    answer = inputdlg(prompt, dlgtitle, dims, definput);
    if isempty(answer)
        disp('已取消操作。');
        return;
    end
    
    num_rows = round(str2double(answer{1}));
    num_cols = round(str2double(answer{2}));
    target_H = round(str2double(answer{3}));
    target_W = round(str2double(answer{4}));
    gap      = round(str2double(answer{5}));
    total_needed = num_rows * num_cols;
    
    %% 2. 批量选择图片
    [file_names, folder_path] = uigetfile( ...
        {'*.jpg;*.png;*.tif;*.bmp', '所有图像文件 (*.jpg, *.png, *.tif, *.bmp)'}, ...
        '请选择要拼接的图片 (按 Ctrl+A 全选)', ...
        'MultiSelect', 'on');
    if isequal(file_names, 0)
        disp('未选择任何图片，操作终止。');
        return;
    end
    if ischar(file_names)
        file_names = {file_names};
    end
    total_selected = length(file_names);
    
    %% 3. 读取并统一缩放至目标尺寸
    img_cells = cell(total_needed, 1);
    for i = 1:total_needed
        if i <= total_selected
            img = imread(fullfile(folder_path, file_names{i}));
            % 统一通道数：单通道转RGB，去除四通道Alpha
            if size(img, 3) == 1
                img = repmat(img, [1 1 3]);
            elseif size(img, 3) > 3
                img = img(:, :, 1:3);
            end
            % 强制缩放到用户设定的长宽
            img_cells{i} = imresize(img, [target_H, target_W]);
        else
            % 图片不足时填充纯白占位块
            img_cells{i} = 255 * ones(target_H, target_W, 3, 'uint8');
        end
    end
    
    %% 4. 构建交互式窗口
    fig = figure('Name', '排版微调界面 (可直接拖拽调整顺序)', ...
        'Color', [0.15 0.15 0.15], ... % 深色背景方便看清边界
        'NumberTitle', 'off', ...
        'Units', 'pixels', ...
        'Position', [100, 80, 1100, 800]);
        
    % 存储状态数据
    ud = struct();
    ud.num_rows = num_rows;
    ud.num_cols = num_cols;
    ud.target_H = target_H;
    ud.target_W = target_W;
    ud.gap = gap;
    ud.folder_path = folder_path;
    ud.output_dpi = 600;
    ud.img_cells = img_cells;
    ud.axes_list = gobjects(total_needed, 1);
    ud.h_images = gobjects(total_needed, 1);
    ud.selected_idx = [];  
    ud.drag_start_idx = [];
    
    % 界面布局：计算各子图在窗口中的坐标
    margin_x = 0.03;
    margin_y = 0.12; 
    avail_w = 0.94;
    avail_h = 0.84;
    
    % 在界面预览时如果是无缝拼接，把间隙设为 0
    if gap == 0
        spacing = 0; 
    else
        spacing = 0.005;
    end
    
    cell_w = (avail_w - (num_cols - 1) * spacing) / num_cols;
    cell_h = (avail_h - (num_rows - 1) * spacing) / num_rows;
    
    for r = 1:num_rows
        for c = 1:num_cols
            idx = (r - 1) * num_cols + c;
            x = margin_x + (c - 1) * (cell_w + spacing);
            y = margin_y + (num_rows - r) * (cell_h + spacing);
            ax = axes('Parent', fig, 'Units', 'normalized', ...
                'Position', [x, y, cell_w, cell_h], ...
                'Visible', 'off');
            h_img = imshow(ud.img_cells{idx}, 'Parent', ax);
            
            % 绑定点击/拖拽触发事件
            set(h_img, 'ButtonDownFcn', @(~, ~) onImageDown(fig, idx));
            set(ax, 'ButtonDownFcn', @(~, ~) onImageDown(fig, idx));
            ud.axes_list(idx) = ax;
            ud.h_images(idx) = h_img;
        end
    end
    
    % 底部控制按钮与说明 (修改为调用本地的 exportTIFF 函数)
    uicontrol('Parent', fig, 'Style', 'pushbutton', ...
        'String', '💾 导出 600 DPI 图像 (带a,b,c标注)', ...
        'FontSize', 12, 'FontWeight', 'bold', ...
        'Units', 'normalized', ...
        'Position', [0.35, 0.03, 0.3, 0.05], ...
        'Callback', @(~, ~) exportTIFF(fig)); % 这里将 fig 句柄传递给导出函数
        
    uicontrol('Parent', fig, 'Style', 'text', ...
        'String', '提示：鼠标【按住拖拽】到目标格子松开；或【先后点击】两张图片即可直接互换位置。', ...
        'FontSize', 10, 'ForegroundColor', [0.8 0.8 0.8], ...
        'BackgroundColor', [0.15 0.15 0.15], ...
        'Units', 'normalized', ...
        'Position', [0.1, 0.005, 0.8, 0.025]);
        
    fig.UserData = ud;
end

%% ================= 以下为所有回调子函数 ================= %%

function onImageDown(fig, idx)
    ud = fig.UserData;
    ud.drag_start_idx = idx;
    if ~isempty(ud.selected_idx) && ud.selected_idx ~= idx
        swapImages(fig, ud.selected_idx, idx);
        clearHighlight(fig, ud.selected_idx);
        ud.selected_idx = [];
        ud.drag_start_idx = [];
        fig.UserData = ud;
        return;
    end
    highlightAxes(ud.axes_list(idx), true);
    ud.selected_idx = idx;
    fig.UserData = ud;
    set(fig, 'WindowButtonUpFcn', @(f, ~) onMouseUp(f));
end

function onMouseUp(fig)
    set(fig, 'WindowButtonUpFcn', []);
    ud = fig.UserData;
    src_idx = ud.drag_start_idx;
    ud.drag_start_idx = [];
    if isempty(src_idx)
        fig.UserData = ud;
        return;
    end
    target_idx = findHoverAxes(fig);
    if ~isempty(target_idx) && target_idx ~= src_idx
        swapImages(fig, src_idx, target_idx);
        clearHighlight(fig, src_idx);
        ud.selected_idx = []; 
    end
    fig.UserData = ud;
end

function idx = findHoverAxes(fig)
    idx = [];
    ud = fig.UserData;
    pt = get(fig, 'CurrentPoint'); 
    fig_pos = get(fig, 'Position');
    norm_x = pt(1) / fig_pos(3);
    norm_y = pt(2) / fig_pos(4);
    for i = 1:numel(ud.axes_list)
        pos = ud.axes_list(i).Position; 
        if norm_x >= pos(1) && norm_x <= (pos(1) + pos(3)) && ...
           norm_y >= pos(2) && norm_y <= (pos(2) + pos(4))
            idx = i;
            return;
        end
    end
end

function swapImages(fig, idx1, idx2)
    ud = fig.UserData;
    temp = ud.img_cells{idx1};
    ud.img_cells{idx1} = ud.img_cells{idx2};
    ud.img_cells{idx2} = temp;
    ud.h_images(idx1).CData = ud.img_cells{idx1};
    ud.h_images(idx2).CData = ud.img_cells{idx2};
    fig.UserData = ud;
end

function highlightAxes(ax, enable)
    if enable
        set(ax, 'Visible', 'on', 'XTick', [], 'YTick', [], ...
            'Box', 'on', 'XColor', [1 0 0], 'YColor', [1 0 0], 'LineWidth', 2.5);
    else
        set(ax, 'Visible', 'off');
    end
end

function clearHighlight(fig, idx)
    ud = fig.UserData;
    if ~isempty(idx) && isvalid(ud.axes_list(idx))
        highlightAxes(ud.axes_list(idx), false);
    end
end

%% 高分辨率画布组装、自动间隙与防压盖标注 600 DPI 导出
function exportTIFF(fig)
    ud = fig.UserData;
    
    % 【修改点1】将顶部留白从 80 像素缩减为 40 像素，使排版更紧凑
    label_margin = 40; 
    
    % 拼图总画布大小计算
    canvas_H = ud.num_rows * (ud.target_H + label_margin) + (ud.num_rows - 1) * ud.gap;
    canvas_W = ud.num_cols * ud.target_W + (ud.num_cols - 1) * ud.gap;
    canvas = 255 * ones(canvas_H, canvas_W, 3, 'uint8'); % 纯白背景
    
    % 组装完整大图
    for r = 1:ud.num_rows
        for c = 1:ud.num_cols
            idx = (r - 1) * ud.num_cols + c;
            img = ud.img_cells{idx};
            
            % 计算当前图像放置的起止坐标 (Y方向向下移，留出 label_margin 的空间)
            y_start = (r - 1) * (ud.target_H + label_margin + ud.gap) + label_margin + 1;
            y_end   = y_start + ud.target_H - 1;
            
            % X方向根据你输入的 ud.gap 产生间隙
            x_start = (c - 1) * (ud.target_W + ud.gap) + 1;
            x_end   = x_start + ud.target_W - 1;
            
            canvas(y_start:y_end, x_start:x_end, :) = img;
        end
    end
    
    % 创建不可见的图形窗口进行标注，防止弹窗打扰
    export_fig = figure('Visible', 'off', 'Color', 'w');
    export_fig.Position = [100, 100, 1200, 1200 * (canvas_H / canvas_W)];
    
    ax = axes('Parent', export_fig, 'Position', [0 0 1 1], 'XColor', 'none', 'YColor', 'none');
    set(ax, 'XLim', [1 canvas_W], 'YLim', [1 canvas_H], 'YDir', 'reverse');
    hold(ax, 'on');
    
    image(ax, 1:canvas_W, 1:canvas_H, canvas);
    
    % 生成标注字母池 (a, b, c, d...)
    letters = {'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j', 'k', 'l', 'm', 'n', 'o', 'p', 'q', 'r', 's', 't', 'u', 'v', 'w', 'x', 'y', 'z'};
    
    % 循环为每个子图打上标注
    for r = 1:ud.num_rows
        for c = 1:ud.num_cols
            idx = (r - 1) * ud.num_cols + c;
            if idx <= length(letters)
                % X 坐标：与图片左边缘对齐 (向右微调 5 个像素)
                x_pos = (c - 1) * (ud.target_W + ud.gap) + 5;
                
                % Y 坐标：精确放置在刚留出的纯白 label_margin 的正中间位置
                y_pos = (r - 1) * (ud.target_H + label_margin + ud.gap) + label_margin / 2;
                
                % 【修改点2】字号从 36 缩小到 18，字体改为 Arial，匹配参考图样式
                text(ax, x_pos, y_pos, letters{idx}, ...
                    'FontName', 'Arial', 'FontSize', 18, 'FontWeight', 'bold', ...
                    'Color', 'k', 'HorizontalAlignment', 'left', 'VerticalAlignment', 'middle');
            end
        end
    end
    
    % 导出为 600 DPI TIFF
    output_filename = sprintf('Merged_%dx%d_Labeled_600DPI.tif', ud.num_rows, ud.num_cols);
    output_path = fullfile(ud.folder_path, output_filename);
    
    exportgraphics(ax, output_path, 'Resolution', ud.output_dpi);
    close(export_fig); % 释放内存
    
    msgbox(sprintf('防压盖带标注的拼图导出成功！\n文件路径: %s\n分辨率: %d DPI', output_path, ud.output_dpi), '导出完成');
    fprintf('✅ 已导出: %s\n', output_path);
end