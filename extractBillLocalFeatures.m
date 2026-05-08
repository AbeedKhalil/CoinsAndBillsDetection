function [features, points, detectorName, Iproc] = extractBillLocalFeatures(Iin)
% Extract local invariant features from a bill patch.
% Detector priority: KAZE -> ORB -> BRISK -> SURF.

if size(Iin,3) == 3
    Igray = rgb2gray(im2double(Iin));
else
    Igray = im2double(Iin);
end

Igray = imgaussfilt(Igray, 0.6);
Igray = adapthisteq(Igray, 'ClipLimit', 0.01);
Igray = imsharpen(Igray, 'Radius', 1.5, 'Amount', 0.8);
Iproc = im2uint8(mat2gray(Igray));

features = [];
points = [];
detectorName = "none";

try
    if exist('detectKAZEFeatures', 'file') == 2
        pts = detectKAZEFeatures(Iproc);
        pts = selectStrongest(pts, 300);
        detectorName = "KAZE";
    elseif exist('detectORBFeatures', 'file') == 2
        pts = detectORBFeatures(Iproc);
        pts = selectStrongest(pts, 350);
        detectorName = "ORB";
    elseif exist('detectBRISKFeatures', 'file') == 2
        pts = detectBRISKFeatures(Iproc);
        pts = selectStrongest(pts, 350);
        detectorName = "BRISK";
    elseif exist('detectSURFFeatures', 'file') == 2
        pts = detectSURFFeatures(Iproc);
        pts = selectStrongest(pts, 250);
        detectorName = "SURF";
    else
        pts = [];
    end

    if ~isempty(pts) && size(pts,1) >= 4
        [features, points] = extractFeatures(Iproc, pts);
    end
catch
    features = [];
    points = [];
    detectorName = "none";
end
end
