function [c2, r2, m2] = removeBorderCircles(c, r, m, H, W, marginPx)
% Remove circles that touch the border (partial coins / false circles).
if isempty(r), c2=c; r2=r; m2=m; return; end
x = c(:,1); y = c(:,2);
ok = (x - r > 1+marginPx) & (x + r < W-marginPx) & ...
     (y - r > 1+marginPx) & (y + r < H-marginPx);
c2 = c(ok,:); r2 = r(ok); m2 = m(ok);
end