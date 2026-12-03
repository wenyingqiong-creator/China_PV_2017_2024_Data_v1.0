%% 全国34省光伏累计识别年数栅格归集（MATLAB R2020a）
% 仅复制已有成果，不加载栅格、不改变像元/投影/分辨率。
clear; clc;

rootDir = 'F:\minexperiment\output\扩张和收缩分析';
outDir  = fullfile(rootDir, '34省_光伏存续寿命_汇总');
COPY_SIDECARS = true;   % 一并复制 .tfw/.aux.xml/.ovr/.xml 等
OVERWRITE = true;       % 目标文件已存在则覆盖（源文件不变）
EXPECTED_PROVINCES = 34;

assert(exist(rootDir, 'dir') == 7, '源目录不存在：%s', rootDir);
if exist(outDir, 'dir') ~= 7, mkdir(outDir); end

folders = dir(rootDir);
folders = folders([folders.isdir]);
folders = folders(~ismember({folders.name}, {'.','..', '34省_光伏存续寿命_汇总', ...
    'National_Cumulative_Detection_Years'}));

province = {};
sourceTif = {};
targetTif = {};
sizeMB = [];
sidecarCount = [];
status = {};

for ii = 1:numel(folders)
    prov = folders(ii).name;
    sourceDir = fullfile(rootDir, prov);
    candidates = dir(fullfile(sourceDir, '*光伏存续寿命*.tif'));
    if isempty(candidates)
        candidates = dir(fullfile(sourceDir, '*存续寿命*.tif'));
    end
    if isempty(candidates)
        continue;
    end
    % 严格避免省级文件夹中存在两个以上匹配文件时随意选一个。
    if numel(candidates) ~= 1
        warning('省份文件夹 %s 找到%d个候选TIFF，请人工核对；已跳过。', prov, numel(candidates));
        continue;
    end
    src = fullfile(sourceDir, candidates(1).name);
    dst = fullfile(outDir, candidates(1).name);
    % 同名冲突直接跳过，防止不同省文件被覆盖。
    if any(strcmpi(targetTif, dst))
        warning('目标文件名冲突：%s，已跳过。', dst);
        continue;
    end
    try
        if exist(dst,'file') && ~OVERWRITE
            error('目标文件已存在且OVERWRITE=false');
        end
        [ok,msg] = copyfile(src,dst,'f');
        assert(ok,'复制失败：%s',msg);
        nSide = 0;
        if COPY_SIDECARS
            [~,stem,~] = fileparts(src);
            extras = {'.tfw', '.tif.aux.xml', '.tif.ovr', '.tif.xml', '.aux.xml', '.ovr'};
            for jj = 1:numel(extras)
                sideSource = fullfile(sourceDir, [stem extras{jj}]);
                sideTarget = fullfile(outDir, [stem extras{jj}]);
                if exist(sideSource, 'file') == 2
                    [okSide,msgSide] = copyfile(sideSource, sideTarget,'f');
                    if okSide
                        nSide = nSide + 1;
                    else
                        warning('附属文件复制失败：%s (%s)',sideSource,msgSide);
                    end
                end
            end
        end
        province{end+1,1} = prov; %#ok<SAGROW>
        sourceTif{end+1,1} = src; %#ok<SAGROW>
        targetTif{end+1,1} = dst; %#ok<SAGROW>
        sizeMB(end+1,1) = candidates(1).bytes / (1024^2); %#ok<SAGROW>
        sidecarCount(end+1,1) = nSide; %#ok<SAGROW>
        status{end+1,1} = 'Copied'; %#ok<SAGROW>
        fprintf('[%02d] %s | %.1f MB | 附属文件 %d\n',numel(province),candidates(1).name,sizeMB(end),nSide);
    catch ME
        warning('复制失败 %s：%s',src,ME.message);
    end
end

T = table(province,sourceTif,targetTif,sizeMB,sidecarCount,status, ...
    'VariableNames',{'ProvinceFolder','SourceTIFF','CopiedTIFF','SizeMB','SidecarFiles','Status'});
manifestPath = fullfile(outDir, '34省_文件归集清单.csv');
writetable(T, manifestPath);

fprintf('\n=========================================\n');
fprintf('已归集省份栅格：%d / 预期 %d\n',height(T),EXPECTED_PROVINCES);
fprintf('输出目录：%s\n',outDir);
fprintf('清单：%s\n',manifestPath);
if height(T) ~= EXPECTED_PROVINCES
    warning('并非34个省份均成功归集。请检查文件名、缺失省份、重复候选。');
else
    fprintf('完成：34个省级栅格已集中存放。\n');
end
fprintf('=========================================\n');
