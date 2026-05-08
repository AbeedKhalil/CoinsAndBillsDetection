function [billBoxes, billMask, candidates, dbg] = detectBillsGeneric(Irgb, SHOW)
% Detect bill-like rectangular objects without assuming a specific currency.
% Intended for USD / EUR / Mixed bill-only modes.

Igray = rgb2gray(Irgb);
Igray = imgaussfilt(Igray, 1.0);
Ieq   = adapthisteq(Igray, 'ClipLimit', 0.01);

[h, w] = size(Ieq);

% Use the same robust hybrid mask selection that works perfectly for ILS
[bw, ~] = pickBestObjectMaskHybrid(Irgb, Ieq);

% If mask somehow still flooded the image, fall back to a conservative edge mask
if nnz(bw) > 0.88*h*w
    edgeMap  = edge(Ieq, 'Canny');
    bw = cleanGenericBillMask(edgeMap, h, w);
end

cc = bwconncomp(bw);
billBoxes = zeros(0,4);
billMask  = false(h,w);

candidates = repmat(struct( ...
    'BoundingBox', [], ...
    'Orientation', 0, ...
    'PixelIdxList', [], ...
    'Area', 0, ...
    'Extent', 0, ...
    'Solidity', 0, ...
    'AspectRatio', 0), 0, 1);

if cc.NumObjects == 0
    dbg = struct('numObjects',0,'numBills',0,'maskFill',0);
    return;
end

st = regionprops(cc, 'Area','Eccentricity','Solidity','Extent','Perimeter', ...
    'BoundingBox','PixelIdxList','Orientation');

minBillArea = 0.010 * h * w;
maxBillArea = 0.85  * h * w;
maxCoinArea = 0.14  * h * w;

for i = 1:numel(st)
    A   = st(i).Area;
    bb  = st(i).BoundingBox;
    ecc = st(i).Eccentricity;
    sol = st(i).Solidity;
    ext = st(i).Extent;
    P   = st(i).Perimeter;

    if P <= 0
        continue;
    end

    circ = 4*pi*A/(P^2);
    ar   = max(bb(3), bb(4)) / max(1, min(bb(3), bb(4)));

    isCoinLike = (A <= maxCoinArea) && (circ > 0.68) && (sol > 0.82) && (ar < 1.25);

    isBillLike = (A >= minBillArea) && (A <= maxBillArea) && ...
                 (ar > 1.18) && ...
                 ((ext > 0.40) || (ecc > 0.72)) && ...
                 (sol > 0.68) && ...
                 (circ < 0.82);

    if isCoinLike
        continue;
    end

    if isBillLike
        billBoxes(end+1,:) = bb; %#ok<AGROW>
        billMask(st(i).PixelIdxList) = true;

        candidates(end+1,1) = struct( ...
            'BoundingBox', bb, ...
            'Orientation', st(i).Orientation, ...
            'PixelIdxList', st(i).PixelIdxList, ...
            'Area', A, ...
            'Extent', ext, ...
            'Solidity', sol, ...
            'AspectRatio', ar); %#ok<AGROW>
    end
end

if any(billMask(:))
    billMask = imdilate(billMask, strel('disk', 5));
end

if SHOW
    figure; imshow(bw); title('Generic bill candidate mask');
end

dbg = struct('numObjects',cc.NumObjects,'numBills',size(billBoxes,1),'maskFill',nnz(bw)/(h*w));
end

function bw = cleanGenericBillMask(bw, h, w)
bw = imclose(bw, strel('disk', 7));
bw = imfill(bw, 'holes');
bw = bwareaopen(bw, round(0.0025*h*w));
bw = imopen(bw, strel('disk', 2));
end
