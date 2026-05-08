function [billLabels, billValues, billCurrencies, billScores, dbg] = classifyBillsHybrid(Irgb, billBoxes, billCandidates, templateDB, targetMode, SHOW)
% Hybrid bill classification for USD / EUR / Mixed.
% Uses:
%   1) local feature matching against templates
%   2) OCR fallback / confirmation
%   3) existing ILS hue classifier as fallback in Mixed mode

n = size(billBoxes,1);
billLabels     = strings(n,1);
billValues     = zeros(n,1);
billCurrencies = strings(n,1);
billScores     = zeros(n,1);

emptyDbg = struct('feature',[],'ocr',[],'hueLabel',"",'hueValue',0,'decision',"");
dbg = repmat(emptyDbg, n, 1);

if n == 0
    return;
end

% Optional ILS hue fallback for Mixed mode only
hueLabels = strings(n,1);
hueValues = zeros(n,1);
if strcmpi(targetMode, 'Mixed')
    try
        [hueLabels, hueValues] = classifyILSBillsByHue(Irgb, billBoxes);
    catch
        % leave empty fallback if the existing helper is unavailable
    end
end

for i = 1:n
    [patch, ~, rectMeta] = rectifyBillPatch(Irgb, billCandidates(i)); %#ok<NASGU>

    featRes = matchBillPatchToTemplates(patch, templateDB);
    ocrRes  = ocrBillDenomination(patch, targetMode);

    hueLabel = hueLabels(i);
    hueValue = hueValues(i);

    featStrong = featRes.score >= 10 || featRes.inliers >= 8;
    featWeak   = featRes.score >= 5  || featRes.inliers >= 4;
    ocrStrong  = ocrRes.score >= 4;
    ocrWeak    = ocrRes.score >= 2;
    hueValid   = hueValue > 0;

    sameFeatOCR = false;
    if strlength(featRes.currency) > 0 && strlength(ocrRes.currency) > 0
        sameFeatOCR = strcmpi(char(featRes.currency), char(ocrRes.currency)) && abs(featRes.value - ocrRes.value) < 1e-9;
    end

    if featStrong && (sameFeatOCR || ~ocrStrong || featRes.margin >= 2)
        [billLabels(i), billValues(i), billCurrencies(i)] = adoptDecision(featRes.label, featRes.value, featRes.currency);
        billScores(i) = featRes.score;
        dbg(i).decision = "feature-strong";
    elseif ocrStrong && (~featWeak || sameFeatOCR)
        [billLabels(i), billValues(i), billCurrencies(i)] = adoptDecision(ocrRes.label, ocrRes.value, ocrRes.currency);
        billScores(i) = ocrRes.score;
        dbg(i).decision = "ocr-strong";
    elseif featWeak
        [billLabels(i), billValues(i), billCurrencies(i)] = adoptDecision(featRes.label, featRes.value, featRes.currency);
        billScores(i) = featRes.score;
        dbg(i).decision = "feature-weak";
    elseif strcmpi(targetMode, 'Mixed') && hueValid
        billLabels(i)     = hueLabel;
        billValues(i)     = hueValue;
        billCurrencies(i) = "ILS";
        billScores(i)     = 3.0;
        dbg(i).decision = "hue-ils-fallback";
    elseif ocrWeak
        [billLabels(i), billValues(i), billCurrencies(i)] = adoptDecision(ocrRes.label, ocrRes.value, ocrRes.currency);
        billScores(i) = ocrRes.score;
        dbg(i).decision = "ocr-weak";
    else
        switch upper(targetMode)
            case 'USD'
                billLabels(i)     = "USD Bill (?)";
                billCurrencies(i) = "USD";
            case 'EUR'
                billLabels(i)     = "EUR Bill (?)";
                billCurrencies(i) = "EUR";
            otherwise
                if hueValid
                    billLabels(i)     = hueLabel;
                    billValues(i)     = hueValue;
                    billCurrencies(i) = "ILS";
                    billScores(i)     = 2.0;
                    dbg(i).decision = "hue-ils-last";
                else
                    billLabels(i)     = "Unknown Bill";
                    billCurrencies(i) = "Unknown";
                    dbg(i).decision = "unknown";
                end
        end
    end

    dbg(i).feature = featRes;
    dbg(i).ocr = ocrRes;
    dbg(i).hueLabel = hueLabel;
    dbg(i).hueValue = hueValue;

    if SHOW
        fprintf('[Bill %d] decision=%s | feature=(%s, %.1f) | ocr=(%s, %.1f)\n', ...
            i, char(dbg(i).decision), char(featRes.label), featRes.score, char(ocrRes.label), ocrRes.score);
    end
end
end

function [label, value, currency] = adoptDecision(labelIn, valueIn, currencyIn)
label = string(labelIn);
value = valueIn;
currency = string(currencyIn);
if strlength(label) == 0
    label = "Unknown Bill";
end
if isempty(value) || isnan(value)
    value = 0;
end
if strlength(currency) == 0
    currency = "Unknown";
end
end

function res = matchBillPatchToTemplates(patch, templateDB)
res = struct('label',"",'currency',"",'value',0,'score',0,'inliers',0,'matches',0,'margin',0,'rotation',0,'templatePath',"");
if isempty(templateDB)
    return;
end

angles = [0 180 90 270];
bestScore = -inf;
secondScore = -inf;
bestRes = res;

for a = 1:numel(angles)
    prot = imrotate(patch, angles(a));
    [pFeat, pPts, detectorName, Iproc] = extractBillLocalFeatures(prot); %#ok<NASGU>
    if isempty(pFeat) || isempty(pPts) || size(pPts,1) < 4
        continue;
    end

    for t = 1:numel(templateDB)
        if isempty(templateDB(t).features) || isempty(templateDB(t).points)
            continue;
        end

        try
            idxPairs = matchFeatures(pFeat, templateDB(t).features, 'Unique', true, 'MaxRatio', 0.85);
        catch
            try
                idxPairs = matchFeatures(pFeat, templateDB(t).features, 'Unique', true);
            catch
                idxPairs = zeros(0,2);
            end
        end

        nMatches = size(idxPairs,1);
        nInliers = 0;

        if nMatches >= 4
            mp1 = pPts(idxPairs(:,1));
            mp2 = templateDB(t).points(idxPairs(:,2));
            try
                if exist('estimateGeometricTransform2D', 'file') == 2
                    [~, inlierIdx] = estimateGeometricTransform2D(mp1, mp2, 'similarity', 'MaxDistance', 4);
                    nInliers = nnz(inlierIdx);
                elseif exist('estgeotform2d', 'file') == 2
                    [~, inlierIdx] = estgeotform2d(mp1, mp2, 'similarity', 'MaxDistance', 4);
                    nInliers = nnz(inlierIdx);
                end
            catch
                nInliers = 0;
            end
        end

        score = nInliers + 0.15*nMatches;
        if nInliers >= 8
            score = score + 2;
        end

        if score > bestScore
            secondScore = bestScore;
            bestScore = score;
            bestRes = struct( ...
                'label', templateDB(t).label, ...
                'currency', templateDB(t).currency, ...
                'value', templateDB(t).value, ...
                'score', score, ...
                'inliers', nInliers, ...
                'matches', nMatches, ...
                'margin', 0, ...
                'rotation', angles(a), ...
                'templatePath', templateDB(t).path);
        elseif score > secondScore
            secondScore = score;
        end
    end
end

if bestScore > -inf
    bestRes.margin = bestScore - max(0, secondScore);
    res = bestRes;
end
end

function res = ocrBillDenomination(patch, targetMode)
res = struct('label',"",'currency',"",'value',0,'score',0,'text',"");
if exist('ocr', 'file') ~= 2
    return;
end

angles = [0 180 90 270];
allText = "";

for a = 1:numel(angles)
    P = imrotate(patch, angles(a));
    G = preprocessPatchForOCR(P);
    try
        r1 = ocr(G, 'LayoutAnalysis', 'block');
        txt1 = upper(string(r1.Text));
        allText = allText + " " + txt1;
    catch
    end

    try
        r2 = ocr(imcomplement(G), 'LayoutAnalysis', 'block');
        txt2 = upper(string(r2.Text));
        allText = allText + " " + txt2;
    catch
    end
end

allText = regexprep(allText, '[^A-Z0-9\s€$₪]', ' ');
allText = regexprep(allText, '\s+', ' ');
res.text = strtrim(allText);

allowed = resolveAllowedCurrencies(targetMode);

bestScore = 0;
bestCurrency = "";
bestValue = 0;

for c = 1:numel(allowed)
    cur = allowed(c);
    [val, score] = scoreOCRForCurrency(res.text, cur);
    if score > bestScore
        bestScore = score;
        bestCurrency = cur;
        bestValue = val;
    end
end

if bestScore > 0
    res.currency = bestCurrency;
    res.value = bestValue;
    res.label = formatBillLabel(bestCurrency, bestValue);
    res.score = bestScore;
end
end

function G = preprocessPatchForOCR(P)
if size(P,3) == 3
    G = rgb2gray(im2double(P));
else
    G = im2double(P);
end
G = adapthisteq(G, 'ClipLimit', 0.02);
G = imsharpen(G, 'Radius', 1.2, 'Amount', 1.0);
G = imbinarize(G, 'adaptive', 'ForegroundPolarity', 'dark', 'Sensitivity', 0.45);
G = im2uint8(G);
end

function [bestValue, bestScore] = scoreOCRForCurrency(txt, currency)
bestValue = 0;
bestScore = 0;

switch upper(char(currency))
    case 'USD'
        currencyScore = contains(txt, 'DOLLAR') + contains(txt, 'FEDERAL') + contains(txt, 'RESERVE') + contains(txt, 'UNITED') + contains(txt, 'STATES');
        candidateValues = [1 2 5 10 20 50 100];
        for v = candidateValues
            score = currencyScore + valuePatternScore(txt, 'USD', v);
            if score > bestScore
                bestScore = score;
                bestValue = v;
            end
        end

    case 'EUR'
        currencyScore = contains(txt, 'EURO') + contains(txt, 'EUROS') + contains(txt, 'EYPQ') + contains(txt, 'EYPO');
        candidateValues = [5 10 20 50 100 200 500];
        for v = candidateValues
            score = currencyScore + valuePatternScore(txt, 'EUR', v);
            if score > bestScore
                bestScore = score;
                bestValue = v;
            end
        end

    case 'ILS'
        % Hebrew OCR may not be available, so keep this lightweight.
        candidateValues = [20 50 100 200];
        for v = candidateValues
            score = valuePatternScore(txt, 'ILS', v);
            if score > bestScore
                bestScore = score;
                bestValue = v;
            end
        end
end
end

function score = valuePatternScore(txt, currency, value)
score = 0;
numHits = countStandaloneNumber(txt, value);
score = score + 1.2 * numHits;

switch upper(currency)
    case 'USD'
        switch value
            case 1
                score = score + 2*max(0, contains(txt, 'ONE') - contains(txt, 'ONE HUNDRED'));
            case 2
                score = score + 2*contains(txt, 'TWO');
            case 5
                score = score + 2*contains(txt, 'FIVE');
            case 10
                score = score + 2*contains(txt, 'TEN');
            case 20
                score = score + 2*contains(txt, 'TWENTY');
            case 50
                score = score + 2*contains(txt, 'FIFTY');
            case 100
                score = score + 3*contains(txt, 'ONE HUNDRED');
                score = score + 1*contains(txt, 'HUNDRED');
        end

    case 'EUR'
        if any(value == [5 10 20 50 100 200 500])
            score = score + 0.5*contains(txt, 'EURO');
        end

    case 'ILS'
        % Mostly numeric fallback only.
end
end

function n = countStandaloneNumber(txt, value)
pat = sprintf('(^|[^0-9])%d([^0-9]|$)', value);
mt = regexp(char(txt), pat, 'match');
n = numel(mt);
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

function label = formatBillLabel(currency, value)
if isempty(value) || isnan(value) || value == 0
    switch upper(char(currency))
        case 'USD'
            label = "USD Bill (?)";
        case 'EUR'
            label = "EUR Bill (?)";
        case 'ILS'
            label = "ILS Bill (?)";
        otherwise
            label = "Unknown Bill";
    end
    return;
end

switch upper(char(currency))
    case 'USD'
        label = "$" + string(round(value));
    case 'EUR'
        label = string(round(value)) + " €";
    case 'ILS'
        label = string(round(value)) + " ₪";
    otherwise
        label = string(currency) + " " + string(value);
end
end
