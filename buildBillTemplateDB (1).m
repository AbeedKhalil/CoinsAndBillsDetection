function [templateDB, info] = buildBillTemplateDB(templateRoot, targetMode, SHOW)
% Build template database from folder structure:
%   bill_templates/
%       USD/1/*.jpg
%       USD/2/*.jpg
%       EUR/5/*.jpg
%       ILS/20/*.jpg

allowedCurrencies = resolveAllowedCurrencies(targetMode);
templateDB = repmat(struct( ...
    'currency', "", ...
    'value', NaN, ...
    'valueToken', "", ...
    'label', "", ...
    'path', "", ...
    'features', [], ...
    'points', [], ...
    'detectorName', "none", ...
    'gray', []), 0, 1);

if ~isfolder(templateRoot)
    warning('Template root folder was not found: %s', templateRoot);
    info = struct('numTemplates',0,'allowedCurrencies',allowedCurrencies);
    return;
end

for c = 1:numel(allowedCurrencies)
    currency = allowedCurrencies(c);
    curDir = fullfile(templateRoot, char(currency));
    if ~isfolder(curDir)
        continue;
    end

    valueDirs = dir(curDir);
    valueDirs = valueDirs([valueDirs.isdir]);
    valueDirs = valueDirs(~ismember({valueDirs.name}, {'.','..'}));

    for v = 1:numel(valueDirs)
        valueToken = string(valueDirs(v).name);
        valueDir = fullfile(curDir, valueDirs(v).name);
        files = collectImageFiles(valueDir);

        for f = 1:numel(files)
            fpath = fullfile(files(f).folder, files(f).name);
            try
                It = imread(fpath);
                [features, points, detectorName, Iproc] = extractBillLocalFeatures(It);

                templateDB(end+1,1) = struct( ...
                    'currency', currency, ...
                    'value', parseNumericValue(valueToken), ...
                    'valueToken', valueToken, ...
                    'label', formatBillLabel(currency, valueToken), ...
                    'path', string(fpath), ...
                    'features', features, ...
                    'points', points, ...
                    'detectorName', detectorName, ...
                    'gray', Iproc); %#ok<AGROW>
            catch ME
                warning('Failed loading template: %s | %s', fpath, ME.message);
            end
        end
    end
end

if SHOW && ~isempty(templateDB)
    fprintf('[Template DB] Loaded %d templates.\n', numel(templateDB));
end

info = struct('numTemplates', numel(templateDB), 'allowedCurrencies', allowedCurrencies);
end

function allowed = resolveAllowedCurrencies(targetMode)
switch upper(string(targetMode))
    case "USD"
        allowed = ["USD"];
    case "EUR"
        allowed = ["EUR"];
    case "ILS"
        allowed = ["ILS"];
    otherwise
        allowed = ["ILS", "USD", "EUR"];
end
end

function files = collectImageFiles(folder)
exts = {'*.jpg','*.jpeg','*.png','*.bmp','*.tif','*.tiff'};
files = [];
for i = 1:numel(exts)
    files = [files; dir(fullfile(folder, exts{i}))]; %#ok<AGROW>
end
end

function value = parseNumericValue(valueToken)
str = regexprep(char(valueToken), '[^0-9\.]', '');
value = str2double(str);
if isnan(value)
    value = NaN;
end
end

function label = formatBillLabel(currency, valueToken)
switch upper(char(currency))
    case 'USD'
        label = "$" + valueToken;
    case 'EUR'
        label = valueToken + " €";
    case 'ILS'
        label = valueToken + " ₪";
    otherwise
        label = currency + " " + valueToken;
end
end
