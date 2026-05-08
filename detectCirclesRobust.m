function [centers, radii, metric] = detectCirclesRobust(Igray, rRange, sensitivity, edgeThr)
% Run imfindcircles with BOTH polarities and merge.
opts = {'Sensitivity', sensitivity, 'EdgeThreshold', edgeThr, 'Method', 'TwoStage'};

% Many setups: coin edges can be bright-on-dark OR dark-on-bright depending on background.
[c1, r1, m1] = imfindcircles(Igray, rRange, 'ObjectPolarity','bright', opts{:});
[c2, r2, m2] = imfindcircles(Igray, rRange, 'ObjectPolarity','dark',   opts{:});

centers = [c1; c2];
radii   = [r1; r2];
metric  = [m1; m2];

% If nothing found, try a softer edge threshold as a fallback
if isempty(radii)
    [c3, r3, m3] = imfindcircles(Igray, rRange, 'ObjectPolarity','bright', 'Sensitivity', max(0.96, sensitivity), 'EdgeThreshold', max(0.02, edgeThr/2));
    [c4, r4, m4] = imfindcircles(Igray, rRange, 'ObjectPolarity','dark',   'Sensitivity', max(0.96, sensitivity), 'EdgeThreshold', max(0.02, edgeThr/2));
    centers = [c3; c4];
    radii   = [r3; r4];
    metric  = [m3; m4];
end
end