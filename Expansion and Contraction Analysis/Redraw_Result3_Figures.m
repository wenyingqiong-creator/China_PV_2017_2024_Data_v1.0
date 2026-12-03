function Plot_National_Center_Combined
% Plot_National_Center_Combined.m
%
% One chart containing:
%   East-west position relative to 2017
%   North-south position relative to 2017
%   Displacement from the preceding annual center
%
% Input:
%   National_Centroid_Annual*.csv
%
% Output:
%   PNG and TIFF at 600 dpi
%   Vector PDF
%   Editable FIG

clc;

%% 1. Settings

cfg.font = 'Arial';
cfg.fontSize = 10;
cfg.titleSize = 11;
cfg.lineWidth = 1.7;
cfg.markerSize = 5;
cfg.dpi = 600;

% Wide landscape figure, in centimeters.
cfg.sizeCm = [27 12];

C.blue = [0.16 0.34 0.77];
C.teal = [0.00 0.56 0.57];
C.dark = [0.22 0.24 0.27];
C.gray = [0.65 0.66 0.68];
C.grid = [0.90 0.91 0.92];

years = (2017:2024)';

%% 2. Select input

[file,folder] = uigetfile( ...
    {'*.csv','CSV files (*.csv)'}, ...
    'Select National_Centroid_Annual CSV');

if isequal(file,0)
    return;
end

inputPath = fullfile(folder,file);

T = readtable(inputPath, ...
    'VariableNamingRule','preserve');

required = ["Year","Area_km2", ...
    "LAEA_X_km","LAEA_Y_km","Step_km"];

missing = setdiff(required, ...
    string(T.Properties.VariableNames));

assert(isempty(missing), ...
    'Missing columns: %s',char(strjoin(missing,', ')));

T = sortrows(T(ismember(T.Year,years),:),'Year');

assert(height(T)==8 && isequal(T.Year(:),years), ...
    'Input must contain one record per year, 2017-2024.');

assert(all(isfinite([T.LAEA_X_km;T.LAEA_Y_km])), ...
    'Center coordinates contain missing values.');

assert(all(isfinite(T.Step_km(2:end))) && ...
       all(T.Step_km(2:end)>=0), ...
    'Annual displacement contains missing or negative values.');

%% 3. Prepare plotted values

eastWest = T.LAEA_X_km-T.LAEA_X_km(1);
northSouth = T.LAEA_Y_km-T.LAEA_Y_km(1);

% No preceding-year displacement is defined for 2017.
annualStep = T.Step_km;
annualStep(1) = NaN;

stamp = char(datetime('now', ...
    'Format','yyyyMMdd_HHmmss_SSS'));

out = fullfile(folder,['National_Center_Combined_' stamp]);
mkdir(out);

logPath = fullfile(out,'Export_Log.txt');

[logID,message] = fopen(logPath,'w','n','UTF-8');
assert(logID~=-1,'Cannot create export log: %s',message);

logCleanup = onCleanup(@() fclose(logID)); %#ok<NASGU>
fprintf(logID,'Input: %s\n',inputPath);

%% 4. Create figure

f = figure( ...
    'Name','National PV center redistribution', ...
    'NumberTitle','off', ...
    'Units','pixels', ...
    'Position',[60 80 1200 535], ...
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

ax = axes( ...
    'Parent',f, ...
    'Units','normalized', ...
    'Position',[0.105 0.205 0.865 0.615]);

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
    'TickLength',[0.010 0.010], ...
    'XGrid','off', ...
    'YGrid','on', ...
    'GridColor',C.grid, ...
    'GridAlpha',0.65, ...
    'TickLabelInterpreter','none', ...
    'XScale','linear', ...
    'YScale','linear', ...
    'XDir','normal', ...
    'YDir','normal', ...
    'Layer','top');

ax.XAxis.Exponent = 0;
ax.YAxis.Exponent = 0;

hold(ax,'on');

% Zero reference for signed position components.
yline(ax,0,'-', ...
    'Color',C.gray, ...
    'LineWidth',0.8, ...
    'HandleVisibility','off');

hEW = plot(ax,years,eastWest,'-o', ...
    'Color',C.blue, ...
    'LineWidth',cfg.lineWidth, ...
    'MarkerSize',cfg.markerSize, ...
    'MarkerFaceColor','w', ...
    'MarkerEdgeColor',C.blue);

hNS = plot(ax,years,northSouth,'--s', ...
    'Color',C.teal, ...
    'LineWidth',cfg.lineWidth, ...
    'MarkerSize',cfg.markerSize, ...
    'MarkerFaceColor','w', ...
    'MarkerEdgeColor',C.teal);

hStep = plot(ax,years,annualStep,'-.d', ...
    'Color',C.dark, ...
    'LineWidth',cfg.lineWidth, ...
    'MarkerSize',cfg.markerSize, ...
    'MarkerFaceColor','w', ...
    'MarkerEdgeColor',C.dark);

set(ax,'XTick',years,'XLim',[2016.75 2024.25]);

% Allow sufficient vertical space for displacement labels.
allValues = [eastWest;northSouth;annualStep(2:end)];
lo = min(allValues);
hi = max(allValues);
span = max(hi-lo,1);

ylim(ax,[lo-0.12*span hi+0.18*span]);

h = xlabel(ax,'Year');
styleText(h,cfg.fontSize,cfg);

h = ylabel(ax,'Position offset / annual displacement (km)');
styleText(h,cfg.fontSize,cfg);

h = title(ax,'Redistribution of the approximate national PV center');
styleText(h,cfg.titleSize,cfg);

% Explicitly distinguish signed position and unsigned distance.
lg = legend(ax,[hEW hNS hStep], ...
    {'East (+) / west (-), relative to 2017', ...
     'North (+) / south (-), relative to 2017', ...
     'Displacement from preceding year'}, ...
    'Location','northoutside', ...
    'Orientation','horizontal', ...
    'NumColumns',3);

set(lg,'FontUnits','points');
set(lg, ...
    'FontName',cfg.font, ...
    'FontSize',8.5, ...
    'FontWeight','normal', ...
    'Interpreter','none', ...
    'TextColor',C.dark, ...
    'Box','off', ...
    'AutoUpdate','off');

% Label annual distances only, avoiding labels on all three series.
for k = 2:8
    h = text(ax,years(k), ...
        annualStep(k)+0.035*span, ...
        sprintf('%.1f',annualStep(k)));

    styleText(h,9,cfg);

    set(h, ...
        'Color',C.dark, ...
        'HorizontalAlignment','center', ...
        'VerticalAlignment','bottom', ...
        'Clipping','off');
end

% Footnote outside the plot area.
h = annotation(f,'textbox',[0.105 0.045 0.865 0.070], ...
    'String', ...
    ['Annual displacement is indexed by the interval ending year. ' ...
     'Position offsets use the 2017 center as the origin.'], ...
    'EdgeColor','none', ...
    'Margin',0, ...
    'HorizontalAlignment','left', ...
    'VerticalAlignment','middle');

styleText(h,8.5,cfg);

% No panel letters are added.
drawnow;

%% 5. Independent exports

base = fullfile(out,'National_Center_Combined');

formats = {'png','tif','pdf','fig'};
success = false(1,4);

for k = 1:4
    success(k) = exportOne( ...
        f,base,formats{k},cfg.dpi,logID);
end

fprintf('\nExport results\n');
fprintf('PNG=%d  TIFF=%d  PDF=%d  FIG=%d\n',success);
fprintf('\nCumulative annual displacement: %.2f km\n', ...
    sum(annualStep(2:end)));
fprintf('\nOutput folder:\n%s\n',out);

if ~all(success)
    warning('Some formats failed. Read Export_Log.txt.');
end

end

%% ================= Local functions =================

function styleText(h,sizePt,cfg)

set(h,'FontUnits','points');

set(h, ...
    'FontName',cfg.font, ...
    'FontSize',sizePt, ...
    'FontWeight','normal', ...
    'Color',[0.15 0.15 0.15], ...
    'Interpreter','none');

end

function ok = exportOne(f,base,format,dpi,logID)

path = [base '.' format];
ok = false;

if strcmp(format,'fig')
    try
        savefig(f,path);
        info = dir(path);
        ok = ~isempty(info) && info.bytes>0;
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

            writeRGB(rgb,path,format,dpi);
        end

        ok = true;

        fprintf('Saved: %s\n',path);
        fprintf(logID,'%s succeeded using method %d.\n', ...
            format,method);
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
    rgb = uint8(round(255*double(A)/double(intmax(class(A)))));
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

fprintf(logID,'\n%s method %d:\n%s\n',format,method, ...
    getReport(ME,'extended','hyperlinks','off'));

fprintf('%s method %d failed: %s\n', ...
    format,method,ME.message);

end