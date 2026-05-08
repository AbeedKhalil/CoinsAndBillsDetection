function [px_per_mm, chosenLargestMM] = autoCalibratePxPerMM(radiiPx, largestMMOverride)
% Auto-calibration using the largest detected circle.
% Default (requested): assume largest coin is either 10₪ (23mm) or 5₪ (24mm).
% You can override to 26mm if 0.5₪ is present and is the largest.

rSorted = sort(radiiPx, 'descend');
numCoins = numel(rSorted);

% FIX: Ensure K does not exceed the actual number of detected coins
K = min(numCoins, max(3, round(0.15 * numCoins))); 
largestDiamPx = 2 * median(rSorted(1:K));

if ~isempty(largestMMOverride)
    chosenLargestMM = largestMMOverride;
    px_per_mm = largestDiamPx / chosenLargestMM;
    return;
end

% Candidate largest coin sizes (requested)
candidatesMM = [23, 24];
% Use a simple plausibility score based on how well other coins match known diameters.
knownMM = [26, 24, 23, 22, 21.6, 18];  % 0.5₪, 5₪, 10₪, 10ag, 2₪, 1₪
scores = zeros(numel(candidatesMM),1);

for k = 1:numel(candidatesMM)
    pxmm = largestDiamPx / candidatesMM(k);
    diams = (2*radiiPx) / pxmm; %#ok<NASGU>
    diams = (2*radiiPx) / pxmm;  % mm
    
    % match each detected diameter to nearest known and sum relative errors
    err = 0;
    for i = 1:numel(diams)
        [~, idx] = min(abs(knownMM - diams(i)));
        err = err + abs(knownMM(idx) - diams(i)) / knownMM(idx);
    end
    scores(k) = err;
end

[~, best] = min(scores);
chosenLargestMM = candidatesMM(best);
px_per_mm = largestDiamPx / chosenLargestMM;
end