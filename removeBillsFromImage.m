function Iout = removeBillsFromImage(Iin, billMask)
Iout = Iin;

if isempty(billMask) || ~any(billMask(:))
    return;
end

mask = imdilate(billMask, strel('disk', 6));

try
    for ch = 1:size(Iin,3)
        Iout(:,:,ch) = regionfill(Iin(:,:,ch), mask);
    end
catch
    bg = estimateBackgroundColor(Iin, mask);
    for ch = 1:3
        tmp = Iout(:,:,ch);
        tmp(mask) = bg(ch);
        Iout(:,:,ch) = tmp;
    end
end
end

function bg = estimateBackgroundColor(I, mask)
H = size(I,1); W = size(I,2);
pad = max(5, round(0.02*min(H,W)));

border = false(H,W);
border(1:pad,:) = true;
border(end-pad+1:end,:) = true;
border(:,1:pad) = true;
border(:,end-pad+1:end) = true;

sel = border & ~mask;
if nnz(sel) < 200
    sel = ~mask;
end

bg = zeros(1,3);
for ch = 1:3
    chan = I(:,:,ch);
    bg(ch) = median(chan(sel));
end
end