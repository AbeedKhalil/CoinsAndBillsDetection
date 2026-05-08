%% main.m
% ------------------------------------------------------------
% Currency recognition entry point
%
% IMPORTANT DESIGN RULES IMPLEMENTED:
% 1) The original ILS bills-first then coins flow is kept intact for ILS.
% 2) USD / EUR / Mixed use a new bill-only pipeline.
% 3) Coins are skipped for USD / EUR / Mixed.
% 4) Mixed mode identifies currency first, then denomination.
% ------------------------------------------------------------

clear; close all; clc;

%% ============ STARTUP MENU ============
choice = menu('Select target currency mode', 'ILS', 'USD', 'EUR', 'Mixed');
if choice == 0
    error('No currency mode selected.');
end
modeList   = ["ILS", "USD", "EUR", "Mixed"];
targetMode = modeList(choice);

%% ============ USER PARAMETERS (COINS: KEEP ORIGINAL) ============
px_per_mm = [];              % manual override (recommended if possible)
largest_mm_override = 26;    % [] = auto choose (23 vs 24); 26 = force 0.5₪ as largest

% Detection knobs (COINS)
SENSITIVITY  = 0.89;
EDGE_THR     = 0.08;
OVERLAP_FRAC = 0.55;

% Debug visualization
SHOW_STEPS = true;

%% ============ LOAD IMAGE ============
[fn, fp] = uigetfile({'*.jpg;*.png;*.jpeg;*.bmp'}, 'Select an image with bills and/or coins');
if isequal(fn,0)
    error('No image selected.');
end
I0 = imread(fullfile(fp, fn));
I  = im2double(I0);

if SHOW_STEPS
    figure; imshow(I0); title(sprintf('Original image | Mode = %s', targetMode));
end

%% ============ REFERENCE TEMPLATES ROOT ============
thisFile = mfilename('fullpath');
if isempty(thisFile)
    templateRoot = fullfile(pwd, 'bill_templates');
else
    templateRoot = fullfile(fileparts(thisFile), 'bill_templates');
end

switch targetMode
    case "ILS"
        %% ============================================================
        %% 1) DETECT ILS BILLS (ORIGINAL LOGIC - UNCHANGED FLOW)
        %% ============================================================
        [billBoxes, billLabels, billValues, billMask, dbgBills] = detectILSBills_First(I, SHOW_STEPS); %#ok<NASGU>

        totalBills = sum(billValues);

        if SHOW_STEPS
            figure; imshow(billMask); title(sprintf('Bill mask (pixels=%d)', nnz(billMask)));
        end

        %% ============================================================
        %% 2) REMOVE BILLS FROM IMAGE (ORIGINAL LOGIC)
        %% ============================================================
        I_noBills = removeBillsFromImage(I, billMask);

        if SHOW_STEPS && any(billMask(:))
            figure; imshow(I_noBills); title('Image after removing bills (inpaint / fill)');
        end

        %% ============================================================
        %% 3) COINS PIPELINE (ORIGINAL LOGIC)
        %% ============================================================
        [IprepGray, IprepForCircles] = preprocessForCircles(I_noBills);

        if SHOW_STEPS
            figure; imshow(IprepGray, []); title('Preprocessed gray (CLAHE + illumination correction) - coins stage');
            figure; imshow(IprepForCircles, []); title('Preprocessed for imfindcircles - coins stage');
        end

        [H, W, ~] = size(I_noBills);
        minDim = min(H, W);

        rMin = max(10, round(0.03 * minDim));
        rMax = round(0.22 * minDim);

        [centers, radii, metric] = detectCirclesRobust(IprepForCircles, [rMin rMax], SENSITIVITY, EDGE_THR);

        [centers, radii, metric] = suppressOverlaps(centers, radii, metric, OVERLAP_FRAC);
        [centers, radii, metric] = removeBorderCircles(centers, radii, metric, H, W, 2);
        [centers, radii, metric] = filterNonCoinCircles(IprepGray, I_noBills, centers, radii, metric);

        if ~isempty(radii) && any(billMask(:))
            keep = true(numel(radii),1);
            for i = 1:numel(radii)
                cx = round(centers(i,1));
                cy = round(centers(i,2));
                if cx>=1 && cx<=W && cy>=1 && cy<=H
                    if billMask(cy,cx)
                        keep(i) = false;
                    end
                end
            end
            centers = centers(keep,:);
            radii   = radii(keep);
            metric  = metric(keep);
        end

        if isempty(radii)
            warning('No coins detected. Try increasing SENSITIVITY (e.g., 0.96) or lowering EDGE_THR (e.g., 0.03).');
        end

        if ~isempty(radii)
            if isempty(px_per_mm) || px_per_mm <= 0
                [px_per_mm, chosenLargestMM] = autoCalibratePxPerMM(radii, largest_mm_override);
                fprintf('[Calibration] px_per_mm = %.4f (largest coin assumed %.1f mm)\n', px_per_mm, chosenLargestMM);
            else
                fprintf('[Calibration] Using MANUAL px_per_mm = %.4f\n', px_per_mm);
            end

            [coinLabels, coinValues, debugFeat] = classifyILSCoins_Advanced(I_noBills, centers, radii, px_per_mm);
        else
            coinLabels = strings(0,1);
            coinValues = zeros(0,1);
            debugFeat  = struct('diam_mm',[],'goldScore',[],'bimetalScore',[]);
        end

        totalCoins = sum(coinValues);
        totalILS   = totalCoins + totalBills;

        figure; imshow(I0); hold on;

        for i = 1:size(billBoxes,1)
            rectangle('Position', billBoxes(i,:), 'EdgeColor','g', 'LineWidth',2);
            cx = billBoxes(i,1) + billBoxes(i,3)/2;
            cy = billBoxes(i,2) + billBoxes(i,4)/2;
            text(cx, cy, billLabels(i), ...
                'Color','g','FontSize',14,'FontWeight','bold', ...
                'HorizontalAlignment','center', 'BackgroundColor','k', ...
                'Margin',2);
        end

        if ~isempty(radii)
            viscircles(centers, radii, 'Color','r','LineWidth',2);
            for i = 1:numel(radii)
                text(centers(i,1), centers(i,2), sprintf('%s', coinLabels(i)), ...
                    'Color','y','FontSize',12,'FontWeight','bold', ...
                    'HorizontalAlignment','center', 'BackgroundColor','k', ...
                    'Margin',2);
            end
        end

        title(sprintf('ILS Total = %.2f | Coins=%.2f | Bills=%.2f | (#coins=%d, #bills=%d)', ...
            totalILS, totalCoins, totalBills, numel(coinValues), numel(billValues)), ...
            'FontSize',14,'FontWeight','bold');

        fprintf('\nBills ILS = %.2f | Coins ILS = %.2f | TOTAL ILS = %.2f\n', totalBills, totalCoins, totalILS);

        if ~isempty(billValues)
            fprintf('\nDetected bills:\n');
            for i = 1:numel(billValues)
                fprintf('  #%d: %-10s | value=%.0f\n', i, char(billLabels(i)), billValues(i));
            end
        end

        if ~isempty(coinValues)
            fprintf('\nDetected coins:\n');
            for i = 1:numel(coinValues)
                fprintf('  #%d: %-6s | value=%.2f | diam=%.1fmm | gold=%.2f | bimetal=%.2f\n', ...
                    i, char(coinLabels(i)), coinValues(i), debugFeat.diam_mm(i), debugFeat.goldScore(i), debugFeat.bimetalScore(i));
            end
        end

    otherwise
        %% ============================================================
        %% USD / EUR / MIXED : ALGORITHMIC PIPELINE (NO TEMPLATES)
        %% ============================================================
        [billBoxes, billMask, billCandidates, dbgBills] = detectBillsGeneric(I, SHOW_STEPS); %#ok<NASGU>

        if SHOW_STEPS
            figure; imshow(billMask); title(sprintf('Generic bill mask (pixels=%d)', nnz(billMask)));
        end

        % Call the new Algorithmic classifier
        [billLabels, billValues, billCurrencies, billScores] = classifyBillsAlgorithmic(...
            I, billBoxes, billCandidates, char(targetMode), SHOW_STEPS);

        figure; imshow(I0); hold on;
        for i = 1:size(billBoxes,1)
            rectangle('Position', billBoxes(i,:), 'EdgeColor','g', 'LineWidth',2);
            cx = billBoxes(i,1) + billBoxes(i,3)/2;
            cy = billBoxes(i,2) + billBoxes(i,4)/2;
            txt = sprintf('%s', billLabels(i));
            text(cx, cy, txt, ...
                'Color','g','FontSize',13,'FontWeight','bold', ...
                'HorizontalAlignment','center', 'BackgroundColor','k', ...
                'Margin',2);
        end

        totalKnown = sum(billValues);
        title(sprintf('%s bills only | detected=%d | known total=%.2f', targetMode, numel(billValues), totalKnown), ...
            'FontSize',14,'FontWeight','bold');

        fprintf('\nDetected bills (%s mode):\n', char(targetMode));
        for i = 1:numel(billValues)
            fprintf('  #%d: %-14s | currency=%-4s | value=%7.2f | score=%5.2f\n', ...
                i, char(billLabels(i)), char(billCurrencies(i)), billValues(i), billScores(i));
        end

        uq = unique(billCurrencies);
        fprintf('\nTotals by currency:\n');
        for k = 1:numel(uq)
            cur = uq(k);
            if strlength(cur) == 0
                continue;
            end
            mask = (billCurrencies == cur);
            fprintf('  %s : %.2f\n', char(cur), sum(billValues(mask)));
        end

        fprintf('\nCoins were skipped by design in %s mode.\n', char(targetMode));
end

fprintf('\nDONE.\n');
