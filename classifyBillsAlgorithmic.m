function [billLabels, billValues, billCurrencies, billScores] = classifyBillsAlgorithmic(Irgb, billBoxes, billCandidates, targetMode, SHOW)
% Purely algorithmic bill classification.
% - EUR uses HSV Color/Saturation mapping.
% - USD uses Normalized Cross-Correlation (normxcorr2) on Canny edges.

n = size(billBoxes,1);
billLabels     = strings(n,1);
billValues     = zeros(n,1);
billCurrencies = strings(n,1);
billScores     = zeros(n,1);

if n == 0
    return;
end

for i = 1:n
    [patch, ~, ~] = rectifyBillPatch(Irgb, billCandidates(i)); 

    if strcmpi(targetMode, 'EUR')
        [val, lab] = classifyEURColor(patch);
        billValues(i) = val; billLabels(i) = lab; billCurrencies(i) = "EUR";
        
    elseif strcmpi(targetMode, 'USD')
        [val, lab] = classifyUSDByCorrelation(patch);
        billValues(i) = val; billLabels(i) = lab; billCurrencies(i) = "USD";
        
    elseif strcmpi(targetMode, 'Mixed')
        try
            [val, lab] = classifyEURColor(patch);
            if val > 0
                billValues(i) = val; billLabels(i) = lab; billCurrencies(i) = "EUR"; continue;
            end
        catch
        end
        [val, lab] = classifyUSDByCorrelation(patch);
        if val > 0
            billValues(i) = val; billLabels(i) = lab; billCurrencies(i) = "USD"; continue;
        end
        billLabels(i) = "Unknown Bill"; billCurrencies(i) = "Unknown";
    end
end
end

% =====================================================
% EUR CLASSIFIER (HUE / COLOR BASED)
% =====================================================
function [value, label] = classifyEURColor(patch)
    Ihsv = rgb2hsv(patch);
    H = Ihsv(:,:,1); S = Ihsv(:,:,2); V = Ihsv(:,:,3);
    
    validPixels = (V > 0.30);
    medSat = median(S(validPixels));
    
    if medSat < 0.10
        value = 5; label = "5 €"; return;
    end
    
    m = (S > 0.15) & (V > 0.35);
    
    if nnz(m) < (0.05 * numel(H))
        value = 5; label = "5 €"; return;
    end
    
    hMed = median(H(m));
    
    if (hMed > 0.85 || hMed < 0.06)
        value = 10; label = "10 €";       
    elseif (hMed >= 0.06 && hMed < 0.12)
        value = 50; label = "50 €";       
    elseif (hMed >= 0.12 && hMed < 0.22)
        value = 200; label = "200 €";     
    elseif (hMed >= 0.22 && hMed < 0.45)
        value = 100; label = "100 €";     
    elseif (hMed >= 0.45 && hMed < 0.75)
        value = 20; label = "20 €";       
    else
        value = 0; label = "EUR Bill (?)";
    end
end

% =====================================================
% USD CLASSIFIER (NORMALIZED CROSS-CORRELATION)
% =====================================================
function [value, label] = classifyUSDByCorrelation(patch)
    % persistent memory keeps images loaded so the script runs fast
    persistent digitTemplates;
    if isempty(digitTemplates)
        digitTemplates = struct('val', {}, 'img', {});
        vals = [1, 2, 5, 10, 20, 50, 100];
        for v = vals
            fname = sprintf('digit_%d.png', v);
            if exist(fname, 'file')
                img = imread(fname);
                img = im2double(rgb2gray(img));
                % Convert to Canny edges for highly robust correlation
                tplEdge = double(edge(img, 'Canny'));
                digitTemplates(end+1) = struct('val', v, 'img', tplEdge);
            end
        end
    end

    value = 0; label = "USD Bill (?)";
    
    if isempty(digitTemplates)
        label = "Missing digit_X.jpg"; return; 
    end

    % Process the detected bill patch into Canny edges
    G = im2double(rgb2gray(patch));
    patchEdge = double(edge(G, 'Canny'));
    
    angles = [0, 180];
    bestVal = 0;
    maxCorr = 0;
    
    for ang = angles
        P = imrotate(patchEdge, ang);
        for i = 1:numel(digitTemplates)
            tpl = digitTemplates(i).img;
            
            % Skip if template is larger than the bill patch (prevents errors)
            if size(tpl,1) > size(P,1) || size(tpl,2) > size(P,2)
                continue;
            end
            
            % Perform 2D Cross-Correlation
            c = normxcorr2(tpl, P);
            peak = max(c(:));
            
            if peak > maxCorr
                maxCorr = peak;
                bestVal = digitTemplates(i).val;
            end
        end
    end
    
    % 0.12 is a solid minimum threshold for edge correlation
    if maxCorr > 0.12
        value = bestVal; label = "$" + string(value);
    end
end