function [labels, values, dbg] = classifyILSCoins_Advanced(Irgb, centers, radii, px_per_mm)
% Classification using:
%   - physical diameter (mm) from px_per_mm (if calibration is good)
%   - gold vs silver (HSV saturation + Lab b*)
%   - 10₪ bi-metal (inner vs outer saturation difference)
%   - IMPORTANT: gold coins (0.5₪ vs 10ag) are additionally separated using a
%     1D size split (multithresh) on gold-like radii in pixels (robust even if calibration drifts).

n = numel(radii);
labels = strings(n,1);
values = zeros(n,1);

Ihsv = rgb2hsv(Irgb);
H = Ihsv(:,:,1); S = Ihsv(:,:,2); V = Ihsv(:,:,3);
Ilab = rgb2lab(Irgb);
B = Ilab(:,:,3);  % b*: yellow-blue (gold tends to higher b*)

Hh = size(Irgb,1); Ww = size(Irgb,2);
diam_mm = (2*radii) / px_per_mm;

goldScore    = zeros(n,1);
bimetalScore = zeros(n,1);
isGoldLike   = false(n,1);
isSilverLike = false(n,1);
isBimetal    = false(n,1);

% Meshgrid for masks
[xx,yy] = meshgrid(1:Ww, 1:Hh);

% ===== PASS 1: compute color/bi-metal features =====
for i = 1:n
    c = centers(i,:);
    r = radii(i);
    
    % Masks
    distSq = (xx - c(1)).^2 + (yy - c(2)).^2;
    inner = distSq <= (0.45*r)^2;
    ring  = distSq >= (0.70*r)^2 & distSq <= (0.95*r)^2;
    full  = distSq >= (0.25*r)^2 & distSq <= (0.95*r)^2;
    
    % Valid pixels: avoid very dark shadow and specular highlights
    valid = (V > 0.10) & (V < 0.98);
    inM  = inner & valid;
    outM = ring  & valid;
    fM   = full  & valid;
    
    if nnz(fM) < 50
        inM  = inner;
        outM = ring;
        fM   = full;
    end
    
    s_in  = median(S(inM));
    s_out = median(S(outM));
    b_in  = median(B(inM));
    b_out = median(B(outM));
    s_f   = median(S(fM));
    b_f   = median(B(fM));
    h_f   = median(H(fM));
    
    % ---- Gold vs Silver ----
    isHueGold = (h_f > 0.06 && h_f < 0.20);
    goldScore(i) = 0.55*clamp01((b_f - 6) / 18) + 0.35*clamp01((s_f - 0.08) / 0.22) + 0.10*double(isHueGold);
    isGoldLike(i)   = (goldScore(i) > 0.45);
    isSilverLike(i) = (goldScore(i) < 0.30) || (s_f < 0.12);
    
    % ---- Bi-metal detection for 10₪ ----
    satDiff = s_in - s_out;
    bDiff   = b_in - b_out;
    bimetalScore(i) = 0.60*clamp01((satDiff - 0.05) / 0.12) + ...
                      0.30*clamp01((bDiff   - 4.0) / 10.0) + ...
                      0.10*clamp01((0.18 - s_out) / 0.18);
    isBimetal(i) = (bimetalScore(i) > 0.55) && (satDiff > 0.06);
end

% ===== Gold size split in PIXELS (robust vs calibration) =====
goldIdx = find(isGoldLike & ~isBimetal);
useGoldSplit = false;
goldTh = NaN;
if numel(goldIdx) >= 6
    rGold = radii(goldIdx);
    if (max(rGold) / min(rGold)) > 1.10
        % Use multi-level thresholding (Otsu) on radii to separate two gold sizes
        goldTh = multithresh(rGold, 1);
        useGoldSplit = true;
    end
end

% ===== PASS 2: assign labels =====
Rmax = max(radii);
for i = 1:n
    d = diam_mm(i);
    % 10₪: bi-metal and ~23mm
    if isBimetal(i) && isInRange(d, 21.8, 24.2)
        labels(i) = "10 ₪";
        values(i) = 10;
        continue;
    end
    % Gold coins: 0.5₪ (26mm) or 10ag (22mm)
    if isGoldLike(i) && ~isBimetal(i)
        rpx = radii(i);
        if useGoldSplit
            % Larger gold cluster => 0.5₪, smaller => 10ag
            if rpx > goldTh
                labels(i) = "0.5 ₪";
                values(i) = 0.5;
            else
                labels(i) = "10 אג'";
                values(i) = 0.10;
            end
            continue;
        end
        % Fallback: combine mm window + ratio safeguard
        rr = rpx / Rmax; % ratio to largest detected coin (px), helps when calibration drifts
        if isInRange(d, 24.5, 28.0)
            % If it's clearly smaller than the largest coin, it's almost surely 10ag (22/26 ≈ 0.846).
            if rr < 0.92
                labels(i) = "10 אג'";
                values(i) = 0.10;
            else
                labels(i) = "0.5 ₪";
                values(i) = 0.5;
            end
        elseif isInRange(d, 20.6, 23.4)
            labels(i) = "10 אג'";
            values(i) = 0.10;
        else
            % last fallback by size ratio if calibration is messy
            if rr > 0.92
                labels(i) = "0.5 ₪";
                values(i) = 0.5;
            else
                labels(i) = "10 אג'";
                values(i) = 0.10;
            end
        end
        continue;
    end
    % Silver coins: 5₪ (24mm), 2₪ (21.6mm), 1₪ (18mm)
    if isSilverLike(i)
        if isInRange(d, 22.8, 25.8)
            labels(i) = "5 ₪";
            values(i) = 5;
        elseif isInRange(d, 20.2, 22.8)
            labels(i) = "2 ₪";
            values(i) = 2;
        elseif isInRange(d, 16.5, 19.6)
            labels(i) = "1 ₪";
            values(i) = 1;
        else
            [labels(i), values(i)] = nearestByDiameter(d);
        end
        continue;
    end
    % Mixed/uncertain fallback: do NOT guess 10₪ without bi-metal
    if isInRange(d, 24.5, 28.0)
        labels(i) = "0.5 ₪"; values(i) = 0.5;
    elseif isInRange(d, 22.8, 25.8)
        labels(i) = "5 ₪"; values(i) = 5;
    elseif isInRange(d, 20.2, 23.4)
        if goldScore(i) > 0.40
            labels(i) = "10 אג'"; values(i) = 0.10;
        else
            labels(i) = "2 ₪"; values(i) = 2;
        end
    elseif isInRange(d, 16.5, 19.6)
        labels(i) = "1 ₪"; values(i) = 1;
    else
        [labels(i), values(i)] = nearestByDiameter(d);
    end
end
dbg.diam_mm = diam_mm;
dbg.goldScore = goldScore;
dbg.bimetalScore = bimetalScore;
dbg.useGoldSplit = useGoldSplit;
dbg.goldRadiusThresholdPx = goldTh;
end

% Helpers inside the classification file
function [label, value] = nearestByDiameter(d)
diamList  = [26.0, 24.0, 22.0, 21.6, 18.0];
valueList = [0.5,  5.0,  0.10, 2.0,  1.0];
labelList = ["0.5 ₪","5 ₪","10 אג'","2 ₪","1 ₪"];
[~, idx] = min(abs(diamList - d));
label = labelList(idx);
value = valueList(idx);
end

function tf = isInRange(x, a, b)
tf = (x >= a) && (x <= b);
end

function y = clamp01(x)
y = min(1, max(0, x));
end