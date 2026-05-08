function [c2, r2, m2] = filterNonCoinCircles(Igray, Irgb, c, r, m)
% Filter circles that are likely NOT coins (e.g., circles detected in blank background
% between touching coins). We keep circles with enough texture/contrast and edge energy.
%
% Igray: preprocessed grayscale (0..1)
% Irgb:  original rgb (0..1)

if isempty(r)
    c2 = c; r2 = r; m2 = m; return;
end

Hh = size(Irgb,1); Ww = size(Irgb,2);
% Edge energy map (helps reject flat areas)
Gmag = imgradient(Igray);
Ihsv = rgb2hsv(Irgb);
S = Ihsv(:,:,2);
V = Ihsv(:,:,3);

stdG = zeros(numel(r),1);
edgeE = zeros(numel(r),1);
satM  = zeros(numel(r),1);

for i = 1:numel(r)
    cc = c(i,:);
    rr = r(i);
    
    % We need to create masks. 
    % Note: ringMask and circleMask were internal logic in original file.
    % We implement the mask logic directly here or you can make separate helper function files.
    [xx,yy] = meshgrid(1:Ww, 1:Hh);
    distSq = (xx - cc(1)).^2 + (yy - cc(2)).^2;
    
    full = distSq >= (0.30*rr)^2 & distSq <= (0.95*rr)^2;
    ring = distSq >= (0.88*rr)^2 & distSq <= (1.02*rr)^2;
    
    valid = (V > 0.10) & (V < 0.98);
    fm = full & valid;
    rm = ring & valid;
    
    if nnz(fm) < 60
        fm = full;
        rm = ring;
    end
    
    gvals = Igray(fm);
    stdG(i) = std(gvals(:));
    edgeE(i) = mean(Gmag(rm));
    satM(i) = median(S(fm));
end

% Adaptive thresholds (relative to medians)
medStd  = median(stdG);
medEdge = median(edgeE);

% A circle is likely background if it's both low-texture and low-edge.
keep = (stdG > max(0.010, 0.40*medStd)) | (edgeE > max(0.015, 0.45*medEdge));

% Extra safety: if both texture and edge are extremely low, drop it.
keep = keep & ~((stdG < 0.008) & (edgeE < 0.010) & (satM < 0.08));

c2 = c(keep,:);
r2 = r(keep);
m2 = m(keep);
end