function Plot_Provincial_PV
% Plot_Provincial_PV.m
% Independently creates and exports the four-province figure.
% Input: Province_Annual_Joint_Panel*.csv
% Output: PNG, TIFF, PDF and FIG.

clc;

%% Settings

fontName = 'Arial';
fontSize = 9;
dpi = 600;
sizeCm = [33 30];

C.blue      = [0.16 0.34 0.77];
C.teal      = [0.00 0.56 0.57];
C.tealFill  = [0.51 0.77 0.76];
C.coral     = [0.96 0.36 0.38];
C.coralFill = [0.96 0.65 0.65];
C.dark      = [0.22 0.24 0.27];
C.gray      = [0.58 0.60 0.62];
C.blueLight = [0.84 0.90 0.98];

years = (2017:2024)';
endYears = years(2:end);

codes = ["XJ","ZJ","AH","HeB"];
names = ["Xinjiang","Zhejiang","Anhui","Hebei"];
letters = 'abcdefghijklmnop';

%% Input

[file,folder] = uigetfile( ...
    {'*.csv','CSV files (*.csv)'}, ...
    'Select Province_Annual_Joint_Panel CSV');

if isequal(file,0)
    return;
end

P = readtable(fullfile(folder,file), ...
    'VariableNamingRule','preserve');

required = ["Province","Year","Area_km2","Gain_km2","Loss_km2", ...
    "Retention","Turnover","LAEA_X_km","LAEA_Y_km"];

missing = setdiff(required,string(P.Properties.VariableNames));

assert(isempty(missing),'Missing columns: %s', ...
    char(strjoin(missing,', ')));

P.Province = strtrim(string(P.Province));

records = cell(4,1);

for r = 1:4
    Q = sortrows(P(P.Province==codes(r) & ...
        ismember(P.Year,years),:),'Year');

    assert(height(Q)==8 && isequal(Q.Year(:),years), ...
        '%s must contain one record per year, 2017-2024.', ...
        char(codes(r)));

    v = [Q.Area_km2;Q.LAEA_X_km;Q.LAEA_Y_km; ...
        Q.Gain_km2(2:end);Q.Loss_km2(2:end); ...
        Q.Retention(2:end);Q.Turnover(2:end)];

    assert(all(isfinite(v)), ...
        'Missing values for %s.',char(codes(r)));

    assert(all(Q.Area_km2>=0) && ...
        all(Q.Gain_km2(2:end)>=0) && ...
        all(Q.Loss_km2(2:end)>=0), ...
        'Negative areas for %s.',char(codes(r)));

    ratios = [Q.Retention(2:end);Q.Turnover(2:end)];

    assert(all(ratios>=-1e-8 & ratios<=1+1e-8), ...
        'Retention and Turnover must be fractions from 0 to 1.');

    records{r} = Q;
end

stamp = char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
out = fullfile(folder,['Provincial_Figure_' stamp]);
mkdir(out);

[logID,message] = fopen( ...
    fullfile(out,'Export_Log.txt'),'w','n','UTF-8');

assert(logID~=-1,'Cannot create export log: %s',message);
cleanup = onCleanup(@() fclose(logID)); %#ok<NASGU>

fprintf(logID,'Input: %s\n',fullfile(folder,file));

%% Figure

f = figure('Name','Selected provincial PV changes', ...
    'NumberTitle','off','Color','w', ...
    'Units','pixels','Position',[60 40 1000 910], ...
    'WindowStyle','normal','MenuBar','none','ToolBar','none');

if isprop(f,'Theme')
    set(f,'Theme','light');
end

set(f,'Color','w', ...
    'DefaultAxesFontUnits','points', ...
    'DefaultTextFontUnits','points', ...
    'DefaultAxesFontSize',fontSize, ...
    'DefaultTextFontSize',fontSize, ...
    'DefaultAxesFontName',fontName, ...
    'DefaultTextFontName',fontName);

set(f,'PaperUnits','centimeters', ...
    'PaperPositionMode','manual', ...
    'PaperPosition',[0 0 sizeCm], ...
    'PaperSize',sizeCm);

leftEdges = [0.070 0.310 0.550 0.790];
rowBottoms = [0.765 0.535 0.305 0.075];

yearColors = [ ...
    linspace(C.blueLight(1),C.blue(1),8)', ...
    linspace(C.blueLight(2),C.blue(2),8)', ...
    linspace(C.blueLight(3),C.blue(3),8)'];

for r = 1:4

    Q = records{r};

    for col = 1:4

        position = [leftEdges(col),rowBottoms(r),0.175,0.155];
        ax = makeAxes(f,position,fontName,fontSize,C);

        switch col
            case 1
                plot(ax,years,Q.Area_km2,'-o', ...
                    'Color',C.blue,'LineWidth',1.5, ...
                    'MarkerSize',4,'MarkerFaceColor',C.blue);

                set(ax,'XTick',[2017 2020 2024], ...
                    'XLim',[2016.85 2024.15]);

                styleText(title(ax,sprintf('%s | Mapped area', ...
                    char(names(r)))),fontName,10);
                styleText(xlabel(ax,'Year'),fontName,fontSize);
                styleText(ylabel(ax,'Area (km^2)'),fontName,fontSize);

            case 2
                hG = bar(ax,endYears,Q.Gain_km2(2:end),0.68, ...
                    'FaceColor',C.tealFill, ...
                    'EdgeColor',C.teal,'LineWidth',0.55);

                hL = bar(ax,endYears,-Q.Loss_km2(2:end),0.68, ...
                    'FaceColor',C.coralFill, ...
                    'EdgeColor',C.coral,'LineWidth',0.55);

                yline(ax,0,'-','Color',C.gray, ...
                    'LineWidth',0.8,'HandleVisibility','off');

                set(ax,'XTick',[2018 2021 2024], ...
                    'XLim',[2017.3 2024.7]);

                styleText(title(ax,'Gain and loss'),fontName,10);
                styleText(xlabel(ax,'End year'),fontName,fontSize);
                styleText(ylabel(ax,'Transition area (km^2)'), ...
                    fontName,fontSize);

                lg = legend(ax,[hG hL], ...
                    {'Gain','Loss'},'Location','best');
                styleLegend(lg,fontName);

            case 3
                hR = plot(ax,endYears,100*Q.Retention(2:end),'-o', ...
                    'Color',C.teal,'LineWidth',1.5, ...
                    'MarkerSize',3.5,'MarkerFaceColor','w');

                hT = plot(ax,endYears,100*Q.Turnover(2:end),'--s', ...
                    'Color',C.coral,'LineWidth',1.5, ...
                    'MarkerSize',3.5,'MarkerFaceColor','w');

                set(ax,'XTick',[2018 2021 2024], ...
                    'YTick',[0 50 100], ...
                    'XLim',[2017.85 2024.15],'YLim',[0 103]);

                styleText(title(ax,'Retention and turnover'), ...
                    fontName,10);
                styleText(xlabel(ax,'End year'),fontName,fontSize);
                styleText(ylabel(ax,'Ratio (%)'),fontName,fontSize);

                lg = legend(ax,[hR hT], ...
                    {'Retention','Turnover'},'Location','best');
                styleLegend(lg,fontName);

            case 4
                px = Q.LAEA_X_km-Q.LAEA_X_km(1);
                py = Q.LAEA_Y_km-Q.LAEA_Y_km(1);

                plot(ax,px,py,'-', ...
                    'Color',C.gray,'LineWidth',1.2);

                for k = 1:8
                    scatter(ax,px(k),py(k),32,yearColors(k,:), ...
                        'filled','MarkerEdgeColor',C.dark, ...
                        'LineWidth',0.65);
                end

                scatter(ax,px(end),py(end),40,C.blue, ...
                    's','filled','MarkerEdgeColor',C.dark, ...
                    'LineWidth',0.8);

                styleText(title(ax,'Center relative to 2017'), ...
                    fontName,10);
                styleText(xlabel(ax,'LAEA \Deltax (km)'), ...
                    fontName,fontSize);
                styleText(ylabel(ax,'LAEA \Deltay (km)'), ...
                    fontName,fontSize);

                % Expand limits to preserve equal physical km scales.
                % The allocated plot rectangle keeps its original size.
                ratio = (position(3)*sizeCm(1))/ ...
                    (position(4)*sizeCm(2));

                sx = max(max(px)-min(px),1);
                sy = max(max(py)-min(py),1);

                yr = 1.30*max(sy,sx/ratio);
                xr = yr*ratio;

                xc = (max(px)+min(px))/2;
                yc = (max(py)+min(py))/2;

                set(ax,'DataAspectRatioMode','auto', ...
                    'PlotBoxAspectRatioMode','auto', ...
                    'XLim',xc+[-0.5 0.5]*xr, ...
                    'YLim',yc+[-0.5 0.5]*yr);
        end

        % Letters use figure coordinates, independent of axis limits.
        h = annotation(f,'textbox', ...
            [position(1)-0.027, ...
             position(2)+position(4)+0.009,0.022,0.025], ...
            'String',letters((r-1)*4+col), ...
            'EdgeColor','none','Margin',0, ...
            'HorizontalAlignment','left', ...
            'VerticalAlignment','middle', ...
            'Color','k','Interpreter','none');

        set(h,'FontUnits','points');
        set(h,'FontName',fontName,'FontSize',12,'FontWeight','bold');
    end
end

drawnow;

%% Independent exports

base = fullfile(out,'Selected_Provinces');
formats = {'png','tif','pdf','fig'};
success = false(1,4);

for k = 1:4
    success(k) = exportOne(f,base,formats{k},dpi,logID);
end

fprintf('\nProvincial figure export results\n');
fprintf('PNG=%d  TIFF=%d  PDF=%d  FIG=%d\n',success);
fprintf('\nOutput folder:\n%s\n',out);

if ~all(success)
    warning('Some formats failed. See Export_Log.txt.');
end

end

%% Local functions

function ax = makeAxes(f,position,fontName,fontSize,C)

ax = axes('Parent',f,'Units','normalized','Position',position);

set(ax,'PositionConstraint','innerposition');
set(ax,'FontUnits','points');

set(ax,'FontName',fontName,'FontSize',fontSize, ...
    'FontWeight','normal','Color','w', ...
    'XColor',C.dark,'YColor',C.dark, ...
    'Box','off','LineWidth',0.8,'TickDir','out', ...
    'TickLength',[0.012 0.012], ...
    'XGrid','off','YGrid','off', ...
    'TickLabelInterpreter','none', ...
    'XScale','linear','YScale','linear', ...
    'XDir','normal','YDir','normal','Layer','top');

ax.XAxis.Exponent = 0;
ax.YAxis.Exponent = 0;
hold(ax,'on');

end

function styleText(h,fontName,sizePt)

set(h,'FontUnits','points');
set(h,'FontName',fontName,'FontSize',sizePt, ...
    'FontWeight','normal','Interpreter','tex', ...
    'Color',[0.15 0.15 0.15]);

end

function styleLegend(lg,fontName)

set(lg,'FontUnits','points');
set(lg,'FontName',fontName,'FontSize',7.5, ...
    'Interpreter','none','TextColor',[0.15 0.15 0.15], ...
    'Color','w','Box','off','AutoUpdate','off');

lg.ItemTokenSize = [18 8];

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
        fprintf(logID,'FIG: %s\n', ...
            getReport(ME,'extended','hyperlinks','off'));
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
                    'ContentType','vector','BackgroundColor','white');
            else
                exportgraphics(f,path, ...
                    'Resolution',dpi,'BackgroundColor','white');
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
            rgb = toRGB(rgb);

            if strcmp(format,'png')
                imwrite(rgb,path,'png', ...
                    'ResolutionUnit','meter', ...
                    'XResolution',dpi/0.0254, ...
                    'YResolution',dpi/0.0254);
            else
                imwrite(rgb,path,'tif', ...
                    'Compression','lzw','Resolution',dpi);
            end
        end

        info = dir(path);
        assert(~isempty(info) && info.bytes>0,'Output is empty.');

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
                rgb = uint8(round(double(rgb).*alpha+255*(1-alpha)));
            end

            sample = double(rgb(1:9:end,1:9:end,:))/255;
            brightness = mean(sample,3);

            assert(mean(brightness(:)>0.90)>0.10 && ...
                mean(brightness(:)<0.80)>0.0001, ...
                'Raster is dark or blank.');

            % Re-encode as opaque RGB.
            if strcmp(format,'png')
                imwrite(rgb,path,'png', ...
                    'ResolutionUnit','meter', ...
                    'XResolution',dpi/0.0254, ...
                    'YResolution',dpi/0.0254);
            else
                imwrite(rgb,path,'tif', ...
                    'Compression','lzw','Resolution',dpi);
            end
        end

        fprintf('Saved: %s\n',path);
        fprintf(logID,'%s succeeded using method %d.\n',format,method);
        ok = true;
        return;

    catch ME
        fprintf(logID,'\n%s method %d:\n%s\n',format,method, ...
            getReport(ME,'extended','hyperlinks','off'));
        fprintf('%s method %d failed: %s\n',format,method,ME.message);
    end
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