function [IgrayOut, Ifind] = preprocessForCircles(Irgb)
% Advanced pre-processing pipeline:
% 1) rgb2gray
% 2) illumination correction (optional but helps poor lighting)
% 3) CLAHE (adapthisteq)
% 4) denoise (median + small gaussian)
% 5) sharpen edges (imsharpen)
Igray = rgb2gray(Irgb);

% Illumination correction: estimate background with morphological opening and subtract
seRad = max(15, round(min(size(Igray,1), size(Igray,2)) / 25));
bg = imopen(Igray, strel('disk', seRad));
Icorr = im2double(Igray) - im2double(bg);
Icorr = mat2gray(Icorr);

% CLAHE for local contrast
Iclahe = adapthisteq(Icorr, 'ClipLimit', 0.01, 'NumTiles', [8 8]);

% Denoise (median handles salt/pepper, gaussian handles sensor noise)
Imed = medfilt2(Iclahe, [3 3], 'symmetric');
Iblur = imgaussfilt(Imed, 1.0);

% Sharpen edges for better circle detection
Ifind = imsharpen(Iblur, 'Radius', 2, 'Amount', 1.2, 'Threshold', 0.01);
IgrayOut = Iclahe;
end