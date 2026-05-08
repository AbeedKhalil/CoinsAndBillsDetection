function [billBoxes, billLabels, billValues, billMask, dbg] = detectILSBills_First(Irgb, SHOW)
Igray = rgb2gray(Irgb);
Igray = imgaussfilt(Igray, 1.2);
Ieq   = adapthisteq(Igray, 'ClipLimit', 0.01);

[h, w] = size(Ieq);

[bw, dbgMask] = pickBestObjectMaskHybrid(Irgb, Ieq);

if SHOW
    figure; imshow(bw); title(sprintf('Chosen object mask (hybrid) | best=%d | s=[%.1f %.1f %.1f %.1f]', ...
        dbgMask.best, dbgMask.s1, dbgMask.s2, dbgMask.s3, dbgMask.s4));
end

cc = bwconncomp(bw);
billBoxes  = zeros(0,4);
billMask   = false(h,w);

if cc.NumObjects == 0
    billLabels = strings(0,1);
    billValues = zeros(0,1);
    dbg = struct('maskDbg',dbgMask,'numObjects',0,'numBills',0);
    return;
end

st = regionprops(cc, 'Area','Centroid','Eccentricity','Solidity','Extent','Perimeter','BoundingBox','PixelIdxList');

minCoinArea = 0.0004*h*w;
maxCoinArea = 0.12*h*w;

minBillArea = 0.010*h*w;
maxBillArea = 0.80*h*w;

for i = 1:numel(st)
    A   = st(i).Area;
    ecc = st(i).Eccentricity;
    sol = st(i).Solidity;
    ext = st(i).Extent;
    P   = st(i).Perimeter;
    bb  = st(i).BoundingBox;

    if P <= 0, continue; end
    circ = 4*pi*A/(P^2);
    ar   = bb(3)/max(bb(4),1);

    isCoin = (A >= minCoinArea && A <= maxCoinArea) && ...
             (ecc < 0.82) && (circ > 0.70) && (sol > 0.85);

    isBill = (A >= minBillArea && A <= maxBillArea) && ...
             (ecc > 0.85) && (circ < 0.70) && ...
             (ext > 0.55) && (sol > 0.85) && ...
             (ar  > 1.20);

    if isCoin
        continue;
    end

    if isBill
        billBoxes(end+1,:) = bb; %#ok<AGROW>
        billMask(st(i).PixelIdxList) = true;
    end
end

if any(billMask(:))
    billMask = imdilate(billMask, strel('disk', 6));
end

[billLabels, billValues] = classifyILSBillsByHue(Irgb, billBoxes);

dbg = struct('maskDbg',dbgMask,'numObjects',cc.NumObjects,'numBills',size(billBoxes,1));
end