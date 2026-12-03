function Plot_Center_Contribution_ColorUnified
% Plot_Center_Contribution_ColorUnified.m
%
% Analysis period: 2017-2024, seven annual intervals.
%
% Input dialog 1:
%   Province_Annual_Joint_Panel(8).csv
%
% Input dialog 2:
%   National_Centroid_Annual(8).csv
%
% Left:
%   One coordinate axis.
%   Paired signed stacked bars:
%       left bar  = east-west contribution
%       right bar = north-south contribution
%
% Right:
%   Seven vector diagrams with common coordinate limits.
%
% No a/b/c panel labels.
%
% All decomposition quantities use LAEA projected coordinates in km.

clc;

%% ================= 1. Settings =================

cfg.font = 'Arial';
cfg.fontSize = 9;
cfg.titleSize = 11;
cfg.dpi = 600;
cfg.sizeCm = [35 24];
cfg.topN = 6;

% Representative colors sampled from the supplied figures.
C.blue       = [30 81 183]/255;
C.teal       = [31 133 135]/255;
C.coral      = [201 71 71]/255;

C.blueLight  = [134 165 222]/255;
C.tealLight  = [132 199 199]/255;
C.coralLight = [240 140 135]/255;

C.dark       = [0.20 0.22 0.24];
C.gray       = [0.65 0.66 0.68];
C.other      = [0.81 0.82 0.83];
C.grid       = [0.90 0.91 0.92];

% Province colors are categorical.
% Their colors do not represent gain/loss signs.
provinceColors = [ ...
    C.teal; ...
    C.coral; ...
    C.blue; ...
    C.tealLight; ...
    C.coralLight; ...
    C.blueLight];

years = (2017:2024)';
endYears = years(2:end);
intervalLabels = compose('%d-%d',years(1:end-1),years(2:end));

%% ================= 2. Input files =================

[fileP,folderP] = uigetfile( ...
    {'*.csv','CSV files (*.csv)'}, ...
    '1. Select Province_Annual_Joint_Panel CSV');

if isequal(fileP,0)
    return;
end

[fileN,folderN] = uigetfile( ...
    {'*.csv','CSV files (*.csv)'}, ...
    '2. Select National_Centroid_Annual CSV', ...
    folderP);

if isequal(fileN,0)
    return;
end

pathP = fullfile(folderP,fileP);
pathN = fullfile(folderN,fileN);

P = readtable(pathP,'VariableNamingRule','preserve');
N = readtable(pathN,'VariableNamingRule','preserve');

requireColumns(P, ...
    ["Province","Year","Area_km2","LAEA_X_km","LAEA_Y_km"]);

requireColumns(N, ...
    ["Year","Area_km2","LAEA_X_km","LAEA_Y_km"]);

P.Province = strtrim(string(P.Province));

assert(all(~ismissing(P.Province) & strlength(P.Province)>0), ...
    'The provincial CSV contains missing province codes.');

P = P(ismember(P.Year,years),:);
N = sortrows(N(ismember(N.Year,years),:),'Year');

assert(height(N)==8 && isequal(N.Year(:),years), ...
    'National CSV must contain one record per year, 2017-2024.');

assert(all(isfinite([N.Area_km2;N.LAEA_X_km;N.LAEA_Y_km])), ...
    'National areas or coordinates contain missing values.');

provinces = unique(P.Province,'sorted');
nProvince = numel(provinces);

assert(nProvince>0,'The provincial CSV contains no usable records.');

A = zeros(nProvince,8);
X = zeros(nProvince,8);
Y = zeros(nProvince,8);

for p = 1:nProvince

    Q = sortrows(P(P.Province==provinces(p),:),'Year');

    assert(height(Q)==8 && isequal(Q.Year(:),years), ...
        '%s must have one record per year, 2017-2024.', ...
        char(provinces(p)));

    values = [Q.Area_km2;Q.LAEA_X_km;Q.LAEA_Y_km];

    assert(all(isfinite(values)), ...
        ['Missing areas or center coordinates for %s. ' ...
         'Defined annual centers are needed for this decomposition.'], ...
        char(provinces(p)));

    assert(all(Q.Area_km2>=0), ...
        'Negative mapped areas for %s.',char(provinces(p)));

    A(p,:) = Q.Area_km2';
    X(p,:) = Q.LAEA_X_km';
    Y(p,:) = Q.LAEA_Y_km';
end

%% ================= 3. Reconstruct national centers =================

nationalArea = sum(A,1);

assert(all(nationalArea>0), ...
    'National area must be positive in every year.');

areaTolerance = 1e-6 + 1e-8*max(N.Area_km2);

assert(max(abs(nationalArea-N.Area_km2'))<=areaTolerance, ...
    ['National and provincial areas disagree. ' ...
     'Select files from the same processing run.']);

W = A./nationalArea;

CX = sum(W.*X,1);
CY = sum(W.*Y,1);

centerDifference = [ ...
    CX-N.LAEA_X_km'; ...
    CY-N.LAEA_Y_km'];

centerError = max(abs(centerDifference(:)));

assert(centerError<1e-5, ...
    ['Provincial centers do not reproduce the national centers. ' ...
     'Check the input versions and coordinate definitions.']);

%% ================= 4. Decomposition =================

% National projected center:
%   C_t = sum_p w_pt * c_pt
%
% Provincial contribution:
%   g_pt = delta(w_pt) * (mean(c_pt) - C_(t-1))
%          + mean(w_pt) * delta(c_pt)
%
% The preceding national center defines the reference point
% for individual provincial area-share contributions.

deltaW = diff(W,1,2);
meanW = (W(:,1:end-1)+W(:,2:end))/2;

meanX = (X(:,1:end-1)+X(:,2:end))/2;
meanY = (Y(:,1:end-1)+Y(:,2:end))/2;

shareX = deltaW.*(meanX-CX(1:end-1));
shareY = deltaW.*(meanY-CY(1:end-1));

withinX = meanW.*diff(X,1,2);
withinY = meanW.*diff(Y,1,2);

totalX = shareX+withinX;
totalY = shareY+withinY;

netX = diff(CX);
netY = diff(CY);

shareTotalX = sum(shareX,1);
shareTotalY = sum(shareY,1);

withinTotalX = sum(withinX,1);
withinTotalY = sum(withinY,1);

closureX = sum(totalX,1)-netX;
closureY = sum(totalY,1)-netY;

closureError = max(abs([closureX closureY]));

assert(closureError<1e-7, ...
    'The contribution decomposition failed its closure check.');

fprintf('\nNumber of divisions: %d\n',nProvince);
fprintf('Maximum center discrepancy: %.3g km\n',centerError);
fprintf('Maximum decomposition residual: %.3g km\n',closureError);

%% ================= 5. Rank provinces =================

importance = sum(hypot(totalX,totalY),2);

ranking = table(provinces,importance, ...
    'VariableNames',{ ...
    'Province','CumulativeContributionMagnitude_km'});

ranking = sortrows(ranking, ...
    {'CumulativeContributionMagnitude_km','Province'}, ...
    {'descend','ascend'});

topN = min([cfg.topN,nProvince,size(provinceColors,1)]);

[~,topIndex] = ismember(ranking.Province(1:topN),provinces);

remaining = setdiff((1:nProvince)',topIndex,'stable');

displayX = totalX(topIndex,:);
displayY = totalY(topIndex,:);

displayNames = provinceDisplayNames(provinces(topIndex));
displayColors = provinceColors(1:topN,:);

if ~isempty(remaining)
    displayX(end+1,:) = sum(totalX(remaining,:),1);
    displayY(end+1,:) = sum(totalY(remaining,:),1);

    displayNames(end+1,1) = "Other divisions";
    displayColors(end+1,:) = C.other;
end

fprintf('\nDisplayed provinces:\n');
disp(ranking(1:topN,:));

%% ================= 6. Save numerical results =================

stamp = char(datetime('now', ...
    'Format','yyyyMMdd_HHmmss_SSS'));

out = fullfile(folderP,['Center_Contribution_Unified_' stamp]);
mkdir(out);

[logID,message] = fopen( ...
    fullfile(out,'Export_Log.txt'),'w','n','UTF-8');

assert(logID~=-1,'Cannot create export log: %s',message);
logCleanup = onCleanup(@() fclose(logID)); %#ok<NASGU>

fprintf(logID,'Provincial input: %s\n',pathP);
fprintf(logID,'National input: %s\n',pathN);
fprintf(logID,'Reference point: preceding national center.\n');
fprintf(logID,'Maximum center discrepancy: %.12g km\n',centerError);
fprintf(logID,'Maximum closure residual: %.12g km\n',closureError);

detail = table( ...
    repmat(provinces,7,1), ...
    repelem(years(1:end-1),nProvince), ...
    repelem(endYears,nProvince), ...
    shareX(:),shareY(:), ...
    withinX(:),withinY(:), ...
    totalX(:),totalY(:), ...
    'VariableNames',{ ...
    'Province','StartYear','EndYear', ...
    'AreaShare_X_km','AreaShare_Y_km', ...
    'WithinProvince_X_km','WithinProvince_Y_km', ...
    'TotalContribution_X_km','TotalContribution_Y_km'});

summary = table( ...
    years(1:end-1),endYears, ...
    shareTotalX',shareTotalY', ...
    withinTotalX',withinTotalY', ...
    netX',netY',hypot(netX',netY'), ...
    closureX',closureY', ...
    'VariableNames',{ ...
    'StartYear','EndYear', ...
    'AreaShare_X_km','AreaShare_Y_km', ...
    'WithinProvince_X_km','WithinProvince_Y_km', ...
    'Net_X_km','Net_Y_km','ProjectedDisplacement_km', ...
    'Residual_X_km','Residual_Y_km'});

writetable(detail,fullfile(out,'Provincial_Contributions.csv'));
writetable(summary,fullfile(out,'Annual_Decomposition.csv'));
writetable(ranking,fullfile(out,'Province_Contribution_Ranking.csv'));

%% ================= 7. Figure settings =================

f = figure( ...
    'Name','National center displacement contributions', ...
    'NumberTitle','off', ...
    'Units','pixels', ...
    'Position',[40 40 1225 840], ...
    'WindowStyle','normal', ...
    'MenuBar','none', ...
    'ToolBar','none', ...
    'Color','w');

if isprop(f,'Theme')
    set(f,'Theme','light');
end

set(f,'Color','w', ...
    'DefaultAxesFontUnits','points', ...
    'DefaultTextFontUnits','points', ...
    'DefaultAxesFontName',cfg.font, ...
    'DefaultTextFontName',cfg.font, ...
    'DefaultAxesFontSize',cfg.fontSize, ...
    'DefaultTextFontSize',cfg.fontSize);

set(f,'PaperUnits','centimeters', ...
    'PaperPositionMode','manual', ...
    'PaperPosition',[0 0 cfg.sizeCm], ...
    'PaperSize',cfg.sizeCm);

%% ================= 8. Left: one shared coordinate axis =================

leftPosition = [0.075 0.205 0.465 0.615];

ax = makeAxes(f,leftPosition,cfg,C);
hold(ax,'on');

set(ax,'YGrid','on', ...
    'GridColor',C.grid, ...
    'GridAlpha',0.65);

groupX = 1:7;
xEW = groupX-0.18;
xNS = groupX+0.18;
barWidth = 0.28;

provinceHandles = gobjects(size(displayX,1),1);

for p = 1:size(displayX,1)
    provinceHandles(p) = patch(ax,NaN,NaN,displayColors(p,:), ...
        'EdgeColor','none');
end

drawSignedStacks(ax,xEW,displayX,barWidth,displayColors);
drawSignedStacks(ax,xNS,displayY,barWidth,displayColors);

yline(ax,0,'-', ...
    'Color',C.gray, ...
    'LineWidth',0.85, ...
    'HandleVisibility','off');

% Open circles: net east-west displacement.
hNetEW = plot(ax,xEW,netX,'o', ...
    'LineStyle','none', ...
    'Color',C.dark, ...
    'MarkerFaceColor','w', ...
    'MarkerSize',5, ...
    'LineWidth',1.1);

% Filled diamonds: net north-south displacement.
hNetNS = plot(ax,xNS,netY,'d', ...
    'LineStyle','none', ...
    'Color',C.dark, ...
    'MarkerFaceColor',C.dark, ...
    'MarkerSize',4.5, ...
    'LineWidth',1.0);

set(ax,'XTick',groupX, ...
    'XTickLabel',cellstr(intervalLabels), ...
    'XLim',[0.45 7.55]);

xtickangle(ax,35);

positiveMax = max([ ...
    sum(max(displayX,0),1), ...
    sum(max(displayY,0),1),netX,netY,0]);

negativeMin = min([ ...
    sum(min(displayX,0),1), ...
    sum(min(displayY,0),1),netX,netY,0]);

span = max(positiveMax-negativeMin,1);

ylim(ax,[negativeMin-0.10*span positiveMax+0.12*span]);

styleText(title(ax, ...
    'Provincial contributions to center displacement'), ...
    cfg.titleSize,cfg);

styleText(ylabel(ax,'Signed contribution (km)'), ...
    cfg.fontSize,cfg);

styleText(xlabel(ax,'Annual interval'), ...
    cfg.fontSize,cfg);

legendNames = [displayNames; ...
    "Net east-west";"Net north-south"];

lg = legend(ax, ...
    [provinceHandles;hNetEW;hNetNS], ...
    cellstr(legendNames), ...
    'Orientation','horizontal', ...
    'NumColumns',3);

set(lg,'FontUnits','points');
set(lg,'FontName',cfg.font, ...
    'FontSize',8, ...
    'Interpreter','none', ...
    'TextColor',C.dark, ...
    'Box','off', ...
    'AutoUpdate','off');

set(lg,'Units','normalized', ...
    'Position',[0.075 0.855 0.465 0.105]);

addNote(f,[0.075 0.065 0.465 0.070], ...
    ['Within each pair: left = east-west; right = north-south. ' ...
     'Positive = east / north; negative = west / south.'], ...
    8.5,cfg);

%% ================= 9. Right: seven vector diagrams =================

addNote(f,[0.610 0.910 0.355 0.055], ...
    'Components of national center displacement', ...
    cfg.titleSize,cfg);

rightLeft = [0.625 0.825];
rightBottom = [0.735 0.525 0.315 0.105];

smallWidth = 0.145;
smallHeight = 0.140;

% Identical physical km scales in all seven panels.
physicalRatio = ...
    (smallWidth*cfg.sizeCm(1))/(smallHeight*cfg.sizeCm(2));

maximumX = max(abs([0 shareTotalX netX]));
maximumY = max(abs([0 shareTotalY netY]));

halfY = 1.35*max([maximumY,maximumX/physicalRatio,1]);
halfX = halfY*physicalRatio;

for t = 1:7

    row = ceil(t/2);
    col = mod(t-1,2)+1;

    position = [ ...
        rightLeft(col),rightBottom(row), ...
        smallWidth,smallHeight];

    av = makeAxes(f,position,cfg,C);
    hold(av,'on');

    set(av, ...
        'XLim',[-halfX halfX], ...
        'YLim',[-halfY halfY], ...
        'DataAspectRatioMode','auto', ...
        'PlotBoxAspectRatioMode','auto', ...
        'FontSize',8);

    xline(av,0,'-', ...
        'Color',[0.88 0.88 0.88], ...
        'LineWidth',0.5, ...
        'HandleVisibility','off');

    yline(av,0,'-', ...
        'Color',[0.88 0.88 0.88], ...
        'LineWidth',0.5, ...
        'HandleVisibility','off');

    % First vector: area-share change.
    quiver(av,0,0, ...
        shareTotalX(t),shareTotalY(t),0, ...
        'Color',C.teal, ...
        'LineWidth',1.6, ...
        'MaxHeadSize',0.35);

    % Second vector: within-province center change.
    % Starts at the end of the area-share vector.
    quiver(av,shareTotalX(t),shareTotalY(t), ...
        withinTotalX(t),withinTotalY(t),0, ...
        'Color',C.coral, ...
        'LineWidth',1.6, ...
        'MaxHeadSize',0.35);

    % Net displacement: origin to final endpoint.
    quiver(av,0,0,netX(t),netY(t),0, ...
        'Color',C.blue, ...
        'LineWidth',1.3, ...
        'LineStyle','--', ...
        'MaxHeadSize',0.35);

    plot(av,0,0,'o', ...
        'Color',C.dark, ...
        'MarkerFaceColor','w', ...
        'MarkerSize',3.5);

    styleText(title(av,char(intervalLabels(t))),9,cfg);
    styleText(xlabel(av,'East-west (km)'),8,cfg);
    styleText(ylabel(av,'North-south (km)'),8,cfg);
end

% Use the eighth cell for a vector legend.
legendPosition = [ ...
    rightLeft(2),rightBottom(4),smallWidth,smallHeight];

al = axes('Parent',f, ...
    'Units','normalized', ...
    'Position',legendPosition, ...
    'Visible','off');

hold(al,'on');

hShare = plot(al,NaN,NaN,'-', ...
    'Color',C.teal,'LineWidth',1.6);

hWithin = plot(al,NaN,NaN,'-', ...
    'Color',C.coral,'LineWidth',1.6);

hNet = plot(al,NaN,NaN,'--', ...
    'Color',C.blue,'LineWidth',1.4);

lg2 = legend(al,[hShare hWithin hNet], ...
    {'Area-share change', ...
     'Within-province shift', ...
     'Net displacement'}, ...
    'Location','north', ...
    'Box','off');

set(lg2,'FontUnits','points');
set(lg2,'FontName',cfg.font, ...
    'FontSize',8, ...
    'Interpreter','none', ...
    'TextColor',C.dark, ...
    'AutoUpdate','off');

addNote(f,[0.610 0.025 0.355 0.040], ...
    'All vector panels use the same LAEA coordinate scale.', ...
    8,cfg);

% No a, b or c labels are added.
drawnow;

%% ================= 10. Independent exports =================

base = fullfile(out,'Center_Displacement_Contributions_Unified');

formats = {'png','tif','pdf','fig'};
success = false(1,4);

for k = 1:4
    success(k) = exportOne( ...
        f,base,formats{k},cfg.dpi,logID);
end

fprintf('\nExport results\n');
fprintf('PNG=%d  TIFF=%d  PDF=%d  FIG=%d\n',success);
fprintf('\nOutput folder:\n%s\n',out);

if ~all(success)
    warning('Some exports failed. Read Export_Log.txt.');
end

end

%% ================= Local functions =================

function requireColumns(T,required)

missing = setdiff(required,string(T.Properties.VariableNames));

assert(isempty(missing), ...
    'Missing columns: %s',char(strjoin(missing,', ')));

end

function names = provinceDisplayNames(codes)

names = codes;

knownCodes = [ ...
    "GS","XZ","XJ","hubei","fujian","jiangsu", ...
    "AH","ZJ","HeB","SD","SX","GD","JX","QH","NMG"];

knownNames = [ ...
    "Gansu","Xizang","Xinjiang","Hubei","Fujian","Jiangsu", ...
    "Anhui","Zhejiang","Hebei","Shandong","Shanxi", ...
    "Guangdong","Jiangxi","Qinghai","Inner Mongolia"];

[found,index] = ismember(codes,knownCodes);
names(found) = knownNames(index(found));

end

function ax = makeAxes(f,position,cfg,C)

ax = axes('Parent',f, ...
    'Units','normalized', ...
    'Position',position);

set(ax,'PositionConstraint','innerposition');
set(ax,'FontUnits','points');

set(ax, ...
    'FontName',cfg.font, ...
    'FontSize',cfg.fontSize, ...
    'FontWeight','normal', ...
    'Color','w', ...
    'XColor',C.dark, ...
    'YColor',C.dark, ...
    'Box','off', ...
    'LineWidth',0.8, ...
    'TickDir','out', ...
    'XGrid','off', ...
    'YGrid','off', ...
    'TickLabelInterpreter','none', ...
    'Layer','top', ...
    'XScale','linear', ...
    'YScale','linear', ...
    'XDir','normal', ...
    'YDir','normal');

ax.XAxis.Exponent = 0;
ax.YAxis.Exponent = 0;

end

function drawSignedStacks(ax,x,values,width,colors)

for t = 1:numel(x)

    positiveBase = 0;
    negativeBase = 0;

    for p = 1:size(values,1)

        value = values(p,t);

        if value>=0
            y0 = positiveBase;
            y1 = positiveBase+value;
            positiveBase = y1;
        else
            y0 = negativeBase;
            y1 = negativeBase+value;
            negativeBase = y1;
        end

        if value~=0
            patch(ax, ...
                [x(t)-width/2 x(t)+width/2 ...
                 x(t)+width/2 x(t)-width/2], ...
                [y0 y0 y1 y1], ...
                colors(p,:), ...
                'EdgeColor','w', ...
                'LineWidth',0.25, ...
                'HandleVisibility','off');
        end
    end
end

end

function styleText(h,sizePt,cfg)

set(h,'FontUnits','points');

set(h, ...
    'FontName',cfg.font, ...
    'FontSize',sizePt, ...
    'FontWeight','normal', ...
    'Color',[0.15 0.15 0.15], ...
    'Interpreter','none');

end

function addNote(f,position,value,sizePt,cfg)

h = annotation(f,'textbox',position, ...
    'String',value, ...
    'EdgeColor','none', ...
    'Margin',0, ...
    'HorizontalAlignment','left', ...
    'VerticalAlignment','middle');

styleText(h,sizePt,cfg);

end

function ok = exportOne(f,base,format,dpi,logID)

path = [base '.' format];
ok = false;

if strcmp(format,'fig')
    try
        savefig(f,path);
        info = dir(path);
        ok = ~isempty(info) && info.bytes>0;

        if ok
            fprintf('Saved: %s\n',path);
        end

    catch ME
        logError(logID,format,0,ME);
    end
    return;
end

if strcmp(format,'pdf')
    attempts = 2;
else
    attempts = 3;
end

for method = 1:attempts
    try
        drawnow;

        if method==1

            if strcmp(format,'pdf')
                exportgraphics(f,path, ...
                    'ContentType','vector', ...
                    'BackgroundColor','white');
            else
                exportgraphics(f,path, ...
                    'Resolution',dpi, ...
                    'BackgroundColor','white');
            end

        elseif method==2

            switch format
                case 'png'
                    print(f,path,'-dpng',sprintf('-r%d',dpi));

                case 'tif'
                    print(f,path,'-dtiff',sprintf('-r%d',dpi));

                case 'pdf'
                    print(f,path,'-dpdf','-vector');
            end

        else

            rgb = print(f,'-RGBImage',sprintf('-r%d',dpi));
            writeRGB(toRGB(rgb),path,format,dpi);

        end

        info = dir(path);

        assert(~isempty(info) && info.bytes>0, ...
            'The exported file is empty.');

        if ~strcmp(format,'pdf')

            [A,map,alpha] = imread(path);

            if ~isempty(map)
                A = ind2rgb(A,map);
            end

            rgb = toRGB(A);

            if ~isempty(alpha)

                if isinteger(alpha)
                    alpha = double(alpha)/double(intmax(class(alpha)));
                else
                    alpha = double(alpha);
                end

                alpha = max(0,min(1,alpha));

                rgb = uint8(round( ...
                    double(rgb).*alpha+255*(1-alpha)));
            end

            sample = double(rgb(1:9:end,1:9:end,:))/255;
            brightness = mean(sample,3);

            assert(mean(brightness(:)>0.90)>0.10 && ...
                   mean(brightness(:)<0.80)>0.0001, ...
                'The exported raster is dark or blank.');

            % Store explicit RGB pixels without transparency.
            writeRGB(rgb,path,format,dpi);
        end

        fprintf('Saved: %s\n',path);

        fprintf(logID, ...
            '%s succeeded using method %d.\n',format,method);

        ok = true;
        return;

    catch ME
        logError(logID,format,method,ME);
    end
end

end

function writeRGB(rgb,path,format,dpi)

if strcmp(format,'png')

    imwrite(rgb,path,'png', ...
        'ResolutionUnit','meter', ...
        'XResolution',dpi/0.0254, ...
        'YResolution',dpi/0.0254);

else

    imwrite(rgb,path,'tif', ...
        'Compression','lzw', ...
        'Resolution',dpi);

end

end

function rgb = toRGB(A)

if isa(A,'uint8')

    rgb = A;

elseif isinteger(A)

    rgb = uint8(round( ...
        255*double(A)/double(intmax(class(A)))));

elseif islogical(A)

    rgb = uint8(A)*255;

else

    A = double(A);
    assert(all(isfinite(A(:))),'Nonfinite image pixels.');

    rgb = uint8(round(255*max(0,min(1,A))));

end

if ndims(rgb)==2
    rgb = repmat(rgb,1,1,3);
end

assert(size(rgb,3)==3,'Expected an RGB image.');

end

function logError(logID,format,method,ME)

fprintf(logID,'\n%s method %d:\n%s\n', ...
    format,method, ...
    getReport(ME,'extended','hyperlinks','off'));

fprintf('%s method %d failed: %s\n', ...
    format,method,ME.message);

end