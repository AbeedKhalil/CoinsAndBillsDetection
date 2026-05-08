function [patch, patchMask, meta] = rectifyBillPatch(Irgb, candidate)
% Crop a bill candidate and rotate it to a roughly horizontal orientation.

[H, W, ~] = size(Irgb);
bb = candidate.BoundingBox;
pad = round(0.08 * max(bb(3), bb(4)));

x1 = max(1, floor(bb(1)) - pad);
y1 = max(1, floor(bb(2)) - pad);
x2 = min(W, ceil(bb(1) + bb(3) - 1) + pad);
y2 = min(H, ceil(bb(2) + bb(4) - 1) + pad);

crop = Irgb(y1:y2, x1:x2, :);
maskLocal = false(y2-y1+1, x2-x1+1);

[yy, xx] = ind2sub([H, W], candidate.PixelIdxList);
xx = xx - x1 + 1;
yy = yy - y1 + 1;
valid = (xx >= 1) & (xx <= size(maskLocal,2)) & (yy >= 1) & (yy <= size(maskLocal,1));
xx = xx(valid);
yy = yy(valid);
maskLocal(sub2ind(size(maskLocal), yy, xx)) = true;

ang = -candidate.Orientation;
patchRot = imrotate(crop, ang, 'bilinear', 'loose');
maskRot  = imrotate(maskLocal, ang, 'nearest', 'loose') > 0;

if any(maskRot(:))
    cc = bwconncomp(maskRot);
    st = regionprops(cc, 'Area', 'BoundingBox');
    [~, idx] = max([st.Area]);
    bb2 = st(idx).BoundingBox;

    rx1 = max(1, floor(bb2(1)));
    ry1 = max(1, floor(bb2(2)));
    rx2 = min(size(patchRot,2), ceil(bb2(1)+bb2(3)-1));
    ry2 = min(size(patchRot,1), ceil(bb2(2)+bb2(4)-1));

    patch = patchRot(ry1:ry2, rx1:rx2, :);
    patchMask = maskRot(ry1:ry2, rx1:rx2);
else
    patch = patchRot;
    patchMask = maskRot;
end

if size(patch,1) > size(patch,2)
    patch = imrotate(patch, 90);
    patchMask = imrotate(patchMask, 90, 'nearest', 'crop') > 0;
end

meta = struct('cropBox',[x1 y1 x2-x1+1 y2-y1+1], 'rotationAppliedDeg', ang);
end
