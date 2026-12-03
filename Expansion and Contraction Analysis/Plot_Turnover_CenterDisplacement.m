function Plot_Turnover_Comparison
% Plot_Turnover_Comparison.m
%
% Input:
%   Province_Annual_Joint_Panel(8).csv
%
% Reads the 2024 interval-end records, representing 2023-2024.
%
% Plot:
%   Province | Turnover (%) | Center displacement (km)
%
% Rendering:
%   Independent Python process using Matplotlib Agg.
%
% Output:
%   600 dpi PNG and TIFF
%   Vector PDF
%   Plotting data, exclusion records, renderer and log

clc;

%% ================= 1. Configuration =================

cfg.dpi = 600;

% 'selected': Xinjiang, Zhejiang, Anhui, Hebei
% 'all': all valid divisions, sorted by center displacement
cfg.scope = 'selected';

% Leave empty for automatic Python detection.
% Example:
% cfg.pythonExe = 'C:\Users\YourName\anaconda3\python.exe';

cfg.pythonExe = '';

selectedCodes = ["XJ","ZJ","AH","HeB"];

assert(ismember(string(cfg.scope),["selected","all"]), ...
    'cfg.scope must be selected or all.');

%% ================= 2. Detect external renderer =================

pythonCommand = detectPython(cfg.pythonExe);

fprintf('\nPython command:\n%s\n',pythonCommand);

%% ================= 3. Select provincial CSV =================

[file,folder] = uigetfile( ...
    {'*.csv','CSV files (*.csv)'}, ...
    'Select Province_Annual_Joint_Panel CSV');

if isequal(file,0)
    return;
end

inputPath = fullfile(folder,file);

P = readtable(inputPath, ...
    'VariableNamingRule','preserve');

required = ["Province","Year","Turnover","Step_km"];

missing = setdiff(required,string(P.Properties.VariableNames));

assert(isempty(missing), ...
    'Missing columns: %s',char(strjoin(missing,', ')));

P.Province = strtrim(string(P.Province));

assert(all(~ismissing(P.Province) & strlength(P.Province)>0), ...
    'Missing province codes were found.');

% The 2024 record represents the 2023-2024 transition.
Q = P(P.Year==2024,:);

assert(~isempty(Q),'No 2024 interval-end records were found.');

assert(numel(unique(Q.Province))==height(Q), ...
    'Duplicate 2024 records were found.');

%% ================= 4. Validate records =================

reason = strings(height(Q),1);

for k = 1:height(Q)

    if ~isfinite(Q.Turnover(k))
        reason(k) = "Undefined turnover";
        continue;
    end

    if ~isfinite(Q.Step_km(k))
        reason(k) = "Undefined center displacement";
        continue;
    end

    assert(Q.Turnover(k)>=-1e-8 && Q.Turnover(k)<=1+1e-8, ...
        'Turnover must be a 0-1 fraction for %s.', ...
        char(Q.Province(k)));

    assert(Q.Step_km(k)>=0, ...
        'Negative center displacement for %s.', ...
        char(Q.Province(k)));
end

included = reason=="";

allData = table( ...
    Q.Province, ...
    100*Q.Turnover, ...
    Q.Step_km, ...
    included,reason, ...
    'VariableNames',{ ...
    'Province','Turnover_pct','Step_km', ...
    'Included','ExclusionReason'});

validData = allData(allData.Included,:);

assert(~isempty(validData),'No valid records remain.');

validData.Turnover_pct = ...
    max(0,min(100,validData.Turnover_pct));

if strcmp(cfg.scope,'selected')

    [found,index] = ismember(selectedCodes,validData.Province);

    assert(all(found), ...
        'Missing or invalid selected divisions: %s', ...
        char(strjoin(selectedCodes(~found),', ')));

    % Retain the previously established case order.
    D = validData(index,:);

else

    D = sortrows(validData, ...
        {'Step_km','Province'}, ...
        {'descend','ascend'});

end

D.DisplayName = provinceNames(D.Province);

fprintf('\nValid divisions: %d\n',height(validData));
fprintf('Excluded divisions: %d\n',sum(~included));
fprintf('Displayed divisions: %d\n',height(D));

disp(D(:,{'DisplayName','Turnover_pct','Step_km'}));

if any(~included)
    disp(allData(~included,{'Province','ExclusionReason'}));
end

%% ================= 5. Prepare output =================

stamp = char(datetime('now', ...
    'Format','yyyyMMdd_HHmmss_SSS'));

out = fullfile(folder, ...
    ['Turnover_Comparison_' cfg.scope '_' stamp]);

mkdir(out);

writetable(allData, ...
    fullfile(out,'All_Records_and_Exclusions.csv'));

writetable(D, ...
    fullfile(out,'Displayed_Provincial_Data.csv'));

payload.records = table2struct(D);
payload.dpi = cfg.dpi;
payload.scope = cfg.scope;
payload.outputDir = out;
payload.validCount = height(validData);
payload.excludedCount = sum(~included);
payload.inputFile = inputPath;

jsonPath = fullfile(out,'Plot_Input.json');
writeTextFile(jsonPath,jsonencode(payload));

%% ================= 6. Generate external Python renderer =================

scriptPath = fullfile(out,'render_comparison.py');

lines = {
'import os'
'import sys'
'import json'
'import math'
''
'os.environ["MPLBACKEND"] = "Agg"'
'os.environ.setdefault("OMP_NUM_THREADS", "1")'
''
'import matplotlib'
'matplotlib.use("Agg", force=True)'
'import matplotlib.pyplot as plt'
'from matplotlib.lines import Line2D'
'from PIL import Image, ImageStat'
''
'def main():'
'    with open(sys.argv[1], "r", encoding="utf-8-sig") as stream:'
'        payload = json.load(stream)'
''
'    records = payload["records"]'
'    if isinstance(records, dict):'
'        records = [records]'
''
'    n = len(records)'
'    dpi = int(payload["dpi"])'
'    out = payload["outputDir"]'
'    selected = payload["scope"] == "selected"'
'    base = os.path.join(out, "Turnover_CenterDisplacement_Comparison")'
''
'    plt.style.use("default")'
'    matplotlib.rcParams.update({'
'        "font.family": "sans-serif",'
'        "font.sans-serif": ["Arial", "DejaVu Sans"],'
'        "font.size": 10,'
'        "axes.linewidth": 0.8,'
'        "axes.edgecolor": "#34383d",'
'        "axes.labelcolor": "#34383d",'
'        "text.color": "#34383d",'
'        "xtick.color": "#34383d",'
'        "figure.facecolor": "white",'
'        "axes.facecolor": "white",'
'        "savefig.facecolor": "white",'
'        "pdf.fonttype": 42,'
'        "ps.fonttype": 42'
'    })'
''
'    colors = {'
'        "XJ": "#1e51b7",'
'        "ZJ": "#1f8587",'
'        "AH": "#c94747",'
'        "HeB": "#86a5de"'
'    }'
''
'    width = 9.2'
'    height = 4.6 if selected else max(5.4, 0.28 * n + 2.0)'
'    fig = plt.figure(figsize=(width, height), dpi=100)'
''
'    bottom = 0.21 if selected else 0.09'
'    top = 0.75 if selected else 0.88'
'    ax = fig.add_axes([0.45, bottom, 0.48, top-bottom])'
''
'    maximum = max(float(r["Step_km"]) for r in records)'
'    scale = max(maximum, 1.0)'
'    ax.set_xlim(0, scale * 1.22)'
'    ax.set_ylim(-0.6, n-0.4)'
'    ax.set_yticks([])'
'    ax.set_axisbelow(True)'
'    ax.grid(axis="x", color="#e6e8eb", linewidth=0.6)'
'    ax.spines["top"].set_visible(False)'
'    ax.spines["right"].set_visible(False)'
'    ax.spines["left"].set_visible(False)'
'    ax.tick_params(axis="x", direction="out", length=3)'
'    ax.set_xlabel("Annual center displacement (km)", labelpad=9)'
''
'    title = "Similar turnover, contrasting center displacement"'
'    if not selected:'
'        title = "Provincial turnover and center displacement"'
''
'    title_y = 0.95 if selected else 0.97'
'    subtitle_y = 0.88 if selected else 0.935'
'    header_y = top + (0.055 if selected else 0.025)'
''
'    fig.text(0.05, title_y, title, fontsize=13, va="center")'
'    subtitle = "2023-2024 | Four previously selected provincial examples"'
'    if not selected:'
'        subtitle = f"2023-2024 | {n} valid provincial-level divisions"'
'    fig.text(0.05, subtitle_y, subtitle, fontsize=9, color="#66686b")'
''
'    fig.text(0.05, header_y, "Division", fontsize=10, weight="bold")'
'    fig.text(0.36, header_y, "Turnover (%)", fontsize=10,'
'             ha="right", weight="bold")'
'    fig.text(0.45, header_y, "Center displacement", fontsize=10,'
'             weight="bold")'
''
'    for i, r in enumerate(records):'
'        y = n-1-i'
'        value = float(r["Step_km"])'
'        turnover = float(r["Turnover_pct"])'
'        color = colors.get(r["Province"], "#a3a8ad")'
''
'        fraction = (y + 0.6) / (n + 0.2)'
'        figure_y = bottom + fraction * (top-bottom)'
''
'        name_color = color if r["Province"] in colors else "#34383d"'
'        fig.text(0.05, figure_y, r["DisplayName"],'
'                 va="center", fontsize=10, color=name_color)'
'        fig.text(0.36, figure_y, f"{turnover:.2f}",'
'                 va="center", ha="right", fontsize=10,'
'                 color="#34383d")'
''
'        ax.hlines(y, 0, value, color=color, linewidth=2.0, zorder=2)'
'        ax.scatter([value], [y], s=58, color=color,'
'                   edgecolors="white", linewidths=0.7, zorder=3)'
'        ax.annotate(f"{value:.2f}", (value, y),'
'                    xytext=(7, 0), textcoords="offset points",'
'                    va="center", fontsize=9.5, color=name_color)'
''
'        if i < n-1:'
'            separator = bottom + ((y + 0.1) / (n + 0.2)) * (top-bottom)'
'            fig.add_artist(Line2D([0.05, 0.94], [separator, separator],'
'                transform=fig.transFigure, color="#eef0f2",'
'                linewidth=0.5, zorder=0))'
''
'    note_y = 0.075 if selected else 0.025'
'    note = "Turnover and center displacement describe different aspects of mapped change."'
'    fig.text(0.05, note_y, note, fontsize=8.5, color="#66686b")'
''
'    png_path = base + ".png"'
'    tif_path = base + ".tif"'
'    pdf_path = base + ".pdf"'
'    errors = []'
''
'    try:'
'        fig.savefig(png_path, dpi=dpi, facecolor="white",'
'                    transparent=False)'
'        with Image.open(png_path) as image:'
'            rgb = image.convert("RGB")'
'            sample = rgb.resize((200, 150))'
'            brightness = sum(ImageStat.Stat(sample).mean) / 3.0'
'            if not 100 < brightness < 254.99:'
'                raise RuntimeError("Unexpected dark or blank raster.")'
'        rgb.save(png_path, format="PNG", dpi=(dpi, dpi))'
'        rgb.save(tif_path, format="TIFF",'
'                 compression="tiff_lzw", dpi=(dpi, dpi))'
'        print("Raster dimensions:", rgb.size)'
'        rgb.close()'
'    except Exception as exc:'
'        errors.append("Raster export: " + str(exc))'
''
'    try:'
'        fig.savefig(pdf_path, format="pdf",'
'                    facecolor="white", transparent=False)'
'    except Exception as exc:'
'        errors.append("PDF export: " + str(exc))'
''
'    plt.close(fig)'
''
'    for path in [png_path, tif_path, pdf_path]:'
'        if not os.path.isfile(path) or os.path.getsize(path) == 0:'
'            errors.append("Missing or empty output: " + path)'
''
'    if errors:'
'        raise RuntimeError("\n".join(errors))'
''
'    print("Displayed divisions:", n)'
'    print("Available valid divisions:", payload["validCount"])'
'    print("Excluded divisions:", payload["excludedCount"])'
'    print("Export completed.")'
''
'if __name__ == "__main__":'
'    main()'
};

writeTextFile(scriptPath,strjoin(lines,newline));

%% ================= 7. Run independent renderer =================

command = [pythonCommand ' ' shellQuote(scriptPath) ...
    ' ' shellQuote(jsonPath) ' 2>&1'];

fprintf('\nRendering comparison figure...\n');

[status,output] = system(command);

logPath = fullfile(out,'Export_Log.txt');
writeTextFile(logPath,output);

fprintf('%s\n',output);

if status~=0
    error('External rendering failed.\nLog: %s\n\n%s', ...
        logPath,output);
end

%% ================= 8. Check output files =================

base = fullfile(out,'Turnover_CenterDisplacement_Comparison');
extensions = {'.png','.tif','.pdf'};

for k = 1:numel(extensions)

    destination = [base extensions{k}];
    info = dir(destination);

    assert(~isempty(info) && info.bytes>0, ...
        'Missing or empty output: %s',destination);

    fprintf('Saved: %s\n',destination);
end

fprintf('\nOutput folder:\n%s\n',out);

end

%% ================= Local functions =================

function names = provinceNames(codes)

names = codes;

sourceCodes = [ ...
    "XJ","ZJ","AH","HeB","GS","XZ","SD","SX","ShaanX", ...
    "GD","JX","QH","NMG","HuN","HaiN", ...
    "hubei","fujian","jiangsu","henan","aomen"];

displayNames = [ ...
    "Xinjiang","Zhejiang","Anhui","Hebei","Gansu","Xizang", ...
    "Shandong","Shanxi","Shaanxi", ...
    "Guangdong","Jiangxi","Qinghai","Inner Mongolia", ...
    "Hunan","Hainan","Hubei","Fujian","Jiangsu","Henan","Macao"];

[found,index] = ismember(codes,sourceCodes);
names(found) = displayNames(index(found));

% Unlisted source codes remain visible as their original codes.

end

function command = detectPython(specifiedExe)

if ~isempty(specifiedExe)

    assert(isfile(specifiedExe), ...
        'The specified Python executable does not exist.');

    candidates = {shellQuote(specifiedExe)};

elseif ispc

    candidates = {'py -3','python','python3'};

else

    candidates = {'python3','python'};

end

diagnostics = strings(0,1);

for k = 1:numel(candidates)

    candidate = candidates{k};

    probe = [candidate ...
        ' -c "import matplotlib; import PIL; print(''PV_RENDERER_READY'')" 2>&1'];

    [status,message] = system(probe);

    if status==0 && contains(message,'PV_RENDERER_READY')
        command = candidate;
        return;
    end

    diagnostics(end+1,1) = ...
        string(candidate) + ": " + string(message);
end

error([ ...
    'No usable Python renderer was found.\n\n' ...
    'Install Python, then run in Windows Command Prompt:\n' ...
    'py -3 -m pip install matplotlib pillow\n\n' ...
    'Or specify cfg.pythonExe in this MATLAB file.\n\n%s'], ...
    char(strjoin(diagnostics,newline)));

end

function writeTextFile(path,text)

[fid,message] = fopen(path,'w','n','UTF-8');

assert(fid~=-1,'Cannot write file: %s\n%s',path,message);

cleanup = onCleanup(@() fclose(fid)); %#ok<NASGU>
fprintf(fid,'%s',text);

end

function quoted = shellQuote(path)

path = char(path);

assert(~contains(path,'"') && ...
       ~contains(path,newline) && ...
       ~contains(path,char(13)), ...
    'Unsupported quote or newline in file path.');

quoted = ['"' path '"'];

end