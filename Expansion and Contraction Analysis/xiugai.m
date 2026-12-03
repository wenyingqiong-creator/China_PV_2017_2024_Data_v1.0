% =========================================================================
% 自动为三图并排的拼接图添加子图序号 (b 和 c)
% =========================================================================
clear; clc; close all;

% 1. 配置文件路径
% 输入图片路径 (请确保路径和文件名完全正确)
input_path = 'F:\minexperiment\output\扩张和收缩分析\Analysis06_07_Top4_20261117_165758\Fig06_National_Centroid.png';

% 输出图片路径 (在原文件基础上加上 _labeled 后缀，防止覆盖原文件)
output_path = 'F:\minexperiment\output\扩张和收缩分析\Analysis06_07_Top4_20261117_165758\Fig06_National_Centroid_labeled.png';

% 2. 读取原始图像
if ~isfile(input_path)
    error('未找到指定路径的图像，请检查文件是否存在: %s', input_path);
end
img = imread(input_path);
[img_h, img_w, ~] = size(img);

% 3. 创建不可见的绘图窗口 (避免弹窗打扰)
fig = figure('Visible', 'off', 'Color', 'w');
% 根据图像宽高比设定窗口尺寸，避免文字变形
fig.Position = [100, 100, 1200, 1200 * (img_h / img_w)];

% 创建无边缘的绝对坐标系
ax = axes('Parent', fig, 'Position', [0 0 1 1], 'XColor', 'none', 'YColor', 'none');
set(ax, 'XLim', [1 img_w], 'YLim', [1 img_h], 'YDir', 'reverse');
hold(ax, 'on');

% 渲染原始图像
image(ax, 1:img_w, 1:img_h, img);

% 4. 计算并添加标注字母 b 和 c
% 字体设置参数 (请根据您的原始 'a' 字母大小微调 FontSize)
font_name = 'Arial';
font_size = 28;     
font_weight = 'bold';

% Y坐标：高度统一设定为距离顶部约 5% 的位置
y_pos = img_h * 0.05; 

% X坐标：图像分为三等分，'b' 在约 36% 处，'c' 在约 69% 处
x_pos_b = img_w * 0.355; 
x_pos_c = img_w * 0.69;  

% 写入字母 b
text(ax, x_pos_b, y_pos, 'b', ...
    'FontName', font_name, 'FontSize', font_size, 'FontWeight', font_weight, ...
    'Color', 'k', 'HorizontalAlignment', 'left', 'VerticalAlignment', 'top');

% 写入字母 c
text(ax, x_pos_c, y_pos, 'c', ...
    'FontName', font_name, 'FontSize', font_size, 'FontWeight', font_weight, ...
    'Color', 'k', 'HorizontalAlignment', 'left', 'VerticalAlignment', 'top');

% 5. 导出高分辨率图像
% 使用 exportgraphics 保证 600 DPI 输出且去除任何白边
exportgraphics(ax, output_path, 'Resolution', 600);
close(fig); % 释放内存

% 完成提示
fprintf('✅ 标注已完成！\n');
fprintf('新图片已保存至: %s\n', output_path);