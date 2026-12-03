function Plot_Result2_Heatmap_Improved()
% 重新绘制Result 2热力图
% 输入：原程序输出的Result2_Heatmap_Data.mat
% 不改变原始统计值，只调整排序、颜色映射和布局。
%
% 颜色变换：
%   Gain/Loss：log10(1 + area/1 km^2)
%   Net：sign(net)*log10(1 + abs(net)/1 km^2)
% 色标显示真实面积，不是变换后的数值。
%
% 无逐省归一化、无百分位截断。
% 输出600 DPI PNG/TIFF，以及PDF/FIG。

clc;

%% 1. 选择最新MAT结果

[f,p] = uigetfile('*.mat', ...
    '选择澳门修正后的Result2_Heatmap_Data.mat');

if isequal(f,0)
    return;
end

inputFile = fullfile(p,f);
S = load(inputFile);

required = {'A','G','L','codes'};

for k = 1:numel(required)
    if ~isfield(S,required{k})
        error('MAT缺少变量：%s',required{k});
    end
end

A = double(S.A);
G = double(S.G);
L = double(S.L);
codes = string(S.codes(:));

if isfield(S,'provinceNames')
    names = string(S.provinceNames(:));
elseif isfield(S,'englishNames')
    names = string(S.englishNames(:));
else
    names = codes;
end

if isfield(S,'CHANGE_YEARS')
    years = double(S.CHANGE_YEARS(:)');
elseif isfield(S,'END_YEARS')
    years = double(S.END_YEARS(:)');
else
    years = 2018:2024;
end

assert(isequal(size(G),[34 7]),'G应为34×7矩阵。');
assert(isequal(size(L),size(G)),'G和L尺寸不同。');
assert(isequal(size(A),[34 8]),'A应为34×8矩阵。');
assert(numel(codes)==34 && numel(names)==34, ...
    '省份标签数量不正确。');
assert(isequal(years,2018:2024),'变化年份应为2018—2024。');
assert(all(isfinite(A(:))) && all(isfinite(G(:))) && ...
    all(isfinite(L(:))),'输入存在缺失值。');
assert(all(A(:)>=0) && all(G(:)>=0) && ...
    all(L(:)>=0),'面积、Gain、Loss不能为负。');

%% 2. 检查并计算

net = G-L;
den = A(:,1:end-1)+A(:,2:end);

balance = diff(A,1,2)-net;

if max(abs(balance(:)))>0.03
    error('年度面积不守恒，请先检查MAT是否为最终版本。');
end

previousPersistent = A(:,1:end-1)-L;
currentPersistent = A(:,2:end)-G;

if any(previousPersistent(:)<-0.03) || ...
        any(currentPersistent(:)<-0.03)
    error('持续面积出现负值，请检查输入。');
end

turnover = nan(size(G));
valid = den>0;
turnover(valid) = 100*(G(valid)+L(valid))./den(valid);

if any(turnover(valid)>100+1e-4)
    error('周转率超过100%%，请检查统计值。');
end

turnoverPlot = turnover;
turnoverPlot(valid) = max(0,min(100,turnoverPlot(valid)));

fprintf('\n读取：%s\n',inputFile);
fprintf('全国累计Gain：%.2f km^2\n',sum(G(:)));
fprintf('全国累计Loss：%.2f km^2\n',sum(L(:)));

%% 3. 全部面板采用相同省份排序

activity = sum(G+L,2);

% 第一排序：累计Gain+Loss降序；
% 第二排序：原省份顺序，用于处理相同值。
[~,order] = sortrows([-activity,(1:34)'],[1 2]);

Gplot = G(order,:);
Lplot = L(order,:);
Nplot = net(order,:);
Tplot = turnoverPlot(order,:);
labels = names(order);

%% 4. 绘图参数

FONT = 'Arial';
DPI = 600;

WIDTH_CM = 30;
HEIGHT_CM = 24;

% 固定尺度，单位km^2；不要与逐省归一化混淆。
AREA_SCALE = 1;

% 与Result 1接近的配色。
TEAL = [0.00 0.53 0.55];
RED  = [0.88 0.24 0.25];
BLUE = [0.12 0.32 0.72];
WHITE = [1 1 1];

gainMap = colorRamp([WHITE;0.72 0.88 0.87;TEAL],256);
lossMap = colorRamp([WHITE;0.98 0.76 0.73;RED],256);

% Net：负值红，正值青绿，0为白色。
netMap = colorRamp([RED;0.98 0.80 0.78;WHITE; ...
    0.76 0.89 0.88;TEAL],257);

% Turnover使用蓝色，与Result 1总面积线协调。
turnMap = colorRamp([WHITE;0.76 0.84 0.96;BLUE],256);

transform = @(x) log10(1+x/AREA_SCALE);

flowMax = max([G(:);L(:)]);
netMax = max(abs(net(:)));

% 防止全零矩阵导致色标范围退化。
flowMax = max(flowMax,AREA_SCALE);
netMax = max(netMax,AREA_SCALE);

Z = {
    sign(Nplot).*transform(abs(Nplot))
    transform(Gplot)
    transform(Lplot)
    Tplot
};

maps = {netMap,gainMap,lossMap,turnMap};

lims = {
    [-transform(netMax),transform(netMax)]
    [0,transform(flowMax)]
    [0,transform(flowMax)]
    [0,100]
};

titles = {'Net change','PV gain','PV loss','State turnover'};

%% 5. 固定四列布局

fig = figure('Visible','off','Color','w', ...
    'Units','centimeters', ...
    'Position',[2 2 WIDTH_CM HEIGHT_CM], ...
    'MenuBar','none','ToolBar','none', ...
    'NumberTitle','off', ...
    'Name','Provincial PV changes');

set(fig,'PaperUnits','centimeters', ...
    'PaperSize',[WIDTH_CM HEIGHT_CM], ...
    'PaperPosition',[0 0 WIDTH_CM HEIGHT_CM], ...
    'PaperPositionMode','manual', ...
    'InvertHardcopy','off');

left = [0.165 0.370 0.575 0.780];
panelWidth = 0.175;
bottom = 0.195;
panelHeight = 0.735;

for k = 1:4

    pos = [left(k),bottom,panelWidth,panelHeight];
    ax = axes('Parent',fig,'Position',pos);

    h = imagesc(ax,1:7,1:34,Z{k});
    h.AlphaData = double(isfinite(Z{k}));

    set(ax,'YDir','reverse', ...
        'XLim',[0.5 7.5],'YLim',[0.5 34.5], ...
        'XTick',1:7,'XTickLabel',cellstr(string(years)), ...
        'YTick',1:34, ...
        'FontName',FONT,'FontSize',8, ...
        'TickLength',[0 0], ...
        'TickLabelInterpreter','none', ...
        'Color',[0.82 0.82 0.82], ...
        'LineWidth',0.65,'Box','on','Layer','top');

    if k==1
        ax.YTickLabel = cellstr(labels);
    else
        ax.YTickLabel = [];
    end

    xtickangle(ax,45);
    colormap(ax,maps{k});
    caxis(ax,lims{k});

    title(ax,titles{k},'FontName',FONT, ...
        'FontSize',11,'FontWeight','bold');

    xlabel(ax,'End year','FontName',FONT,'FontSize',8);

    % 仅保留很细的省份分隔线，不绘制粗网格。
    hold(ax,'on');
    for y = 1.5:1:33.5
        line(ax,[0.5 7.5],[y y], ...
            'Color',[0.97 0.97 0.97], ...
            'LineWidth',0.15,'HandleVisibility','off');
    end
    hold(ax,'off');

    cb = colorbar(ax,'southoutside');
    cb.Units = 'normalized';
    cb.Position = [left(k),0.100,panelWidth,0.014];
    cb.FontName = FONT;
    cb.FontSize = 7;
    cb.LineWidth = 0.6;

    if k==1
        % 少量刻度，避免水平色标拥挤。
        v = [0,netMax/10,netMax];
        ticks = [-fliplr(v(2:end)),v];
        cb.Ticks = sign(ticks).*transform(abs(ticks));
        cb.TickLabels = arrayfun(@(x)sprintf('%.3g',x), ...
            ticks,'UniformOutput',false);
        cb.Label.String = 'Net change (km^2)';

    elseif k==2 || k==3
        zticks = linspace(0,transform(flowMax),4);
        vals = AREA_SCALE*(10.^zticks-1);
        vals(1) = 0;

        cb.Ticks = zticks;
        cb.TickLabels = arrayfun(@(x)sprintf('%.3g',x), ...
            vals,'UniformOutput',false);
        cb.Label.String = 'Area (km^2)';

    else
        cb.Ticks = [0 25 50 75 100];
        cb.Label.String = 'Turnover (%)';
    end

    cb.Label.FontName = FONT;
    cb.Label.FontSize = 8;
    cb.Label.Interpreter = 'tex';

    ax.Position = pos;

    if isprop(ax,'Toolbar') && ~isempty(ax.Toolbar)
        ax.Toolbar.Visible = 'off';
    end
end

annotation(fig,'textbox',[0.165 0.018 0.79 0.035], ...
    'String',{ ...
    'Rows ranked by cumulative gain + loss; area colours use log scaling.', ...
    'Colour bars show original areas. Grey cells indicate undefined turnover.'}, ...
    'EdgeColor','none','FontName',FONT,'FontSize',8, ...
    'Color',[0.25 0.25 0.25],'Interpreter','none');

%% 6. 保存图及排序记录

out = fullfile(p,['Heatmap_Improved_' ...
    datestr(now,'yyyymmdd_HHMMSS')]);
mkdir(out);

orderTable = table((1:34)',codes(order),names(order),activity(order), ...
    'VariableNames',{'PlotOrder','ProvinceCode','Province', ...
    'CumulativeGainPlusLoss_km2'});

writetable(orderTable,fullfile(out,'Heatmap_Row_Order.csv'));

save(fullfile(out,'Heatmap_Plot_Data.mat'), ...
    'A','G','L','net','turnover','order','codes','names', ...
    'years','AREA_SCALE','inputFile');

drawnow;

base = fullfile(out,'Result2_Heatmap_Improved');
savefig(fig,[base '.fig']);
print(fig,[base '.png'],'-dpng',sprintf('-r%d',DPI));
print(fig,[base '.tif'],'-dtiff',sprintf('-r%d',DPI));

try
    print(fig,[base '.pdf'],'-dpdf','-painters');
catch ME
    warning('PDF导出失败，PNG/TIFF/FIG已保存：%s',ME.message);
end

fig.Visible = 'on';
fprintf('\n热力图输出目录：\n%s\n',out);

end

function map = colorRamp(anchors,n)
map = interp1(linspace(0,1,size(anchors,1)), ...
    anchors,linspace(0,1,n),'linear');
map = min(1,max(0,map));
end