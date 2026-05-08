function [centers2, radii2, metric2] = suppressOverlaps(centers, radii, metric, overlapFrac)
% Non‑Maximum Suppression for overlapping circles.
% Keep strongest (highest metric) and remove circles that overlap too much.
if isempty(radii)
    centers2 = centers; radii2 = radii; metric2 = metric; return;
end

% sort by strength
[~, order] = sort(metric, 'descend');
keep = false(size(radii));
pickedCenters = zeros(0,2);
pickedRadii   = zeros(0,1);

for k = 1:numel(order)
    i = order(k);
    c = centers(i,:);
    r = radii(i);
    
    if isempty(pickedRadii)
        keep(i) = true;
        pickedCenters(end+1,:) = c; %#ok<AGROW>
        pickedRadii(end+1,1)   = r; %#ok<AGROW>
        continue;
    end
    
    d = sqrt(sum((pickedCenters - c).^2, 2));
    rSum = pickedRadii + r;
    
    % overlap test: if centers are too close compared to radii sum => overlapping detections
    isOverlap = any(d < overlapFrac * rSum);
    
    if ~isOverlap
        keep(i) = true;
        pickedCenters(end+1,:) = c; %#ok<AGROW>
        pickedRadii(end+1,1)   = r; %#ok<AGROW>
    end
end

centers2 = centers(keep,:);
radii2   = radii(keep);
metric2  = metric(keep);
end