function [bw, dbg] = pickBestObjectMaskHybrid(Irgb, Ieq)
[h,w] = size(Ieq);

bw1 = imbinarize(Ieq, graythresh(Ieq));
bw1 = cleanMask(bw1, h, w);

bw2 = cleanMask(~bw1, h, w);

bw3 = imbinarize(Ieq, 'adaptive', 'Sensitivity', 0.50);
bw3 = cleanMask(bw3, h, w);

Ihsv = rgb2hsv(Irgb);
S = Ihsv(:,:,2); V = Ihsv(:,:,3);
bw4 = (S > 0.08) | (V < 0.92);
bw4 = cleanMask(bw4, h, w);

s1 = hybridMaskScore(bw1, h, w);
s2 = hybridMaskScore(bw2, h, w);
s3 = hybridMaskScore(bw3, h, w);
s4 = hybridMaskScore(bw4, h, w);

[~, best] = max([s1 s2 s3 s4]);
bws = {bw1,bw2,bw3,bw4};
bw = bws{best};

dbg.s1=s1; dbg.s2=s2; dbg.s3=s3; dbg.s4=s4; dbg.best=best;
end

function score = hybridMaskScore(bw, h, w)
cc = bwconncomp(bw);
if cc.NumObjects == 0
    score = -999; return;
end

st = regionprops(cc, 'Area','Eccentricity','Solidity','Extent','Perimeter','BoundingBox');
areas = [st.Area];

minCoinA = 0.0004*h*w;
maxCoinA = 0.12*h*w;

minBillA = 0.010*h*w;
maxBillA = 0.80*h*w;

coinLike = 0;
billLike = 0;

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

    isCoin = (A>=minCoinA && A<=maxCoinA) && (ecc<0.82) && (circ>0.70) && (sol>0.85);
    isBill = (A>=minBillA && A<=maxBillA) && (ecc>0.85) && (circ<0.70) && (ext>0.55) && (sol>0.85) && (ar>1.2);

    coinLike = coinLike + isCoin;
    billLike = billLike + isBill;
end

largestRatio = max(areas)/(h*w);
penalty = 0;
if largestRatio > 0.55
    penalty = 8;
end

score = 2.0*billLike + 1.0*coinLike - penalty;
end

function bw = cleanMask(bw, h, w)
bw = imclose(bw, strel('disk', 6));
bw = imfill(bw, 'holes');
bw = bwareaopen(bw, round(0.0004*h*w));
bw = imopen(bw, strel('disk', 3));
end