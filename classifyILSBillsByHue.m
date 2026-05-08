function [billLabels, billValues] = classifyILSBillsByHue(Irgb, billBoxes)
n = size(billBoxes,1);
billLabels = strings(n,1);
billValues = zeros(n,1);

if n == 0
    return;
end

Ihsv = rgb2hsv(Irgb);
H = Ihsv(:,:,1); S = Ihsv(:,:,2); V = Ihsv(:,:,3);

[imgH, imgW, ~] = size(Irgb);

for i = 1:n
    bb = billBoxes(i,:);

    pad = round(0.03 * min(bb(3), bb(4)));

    x1 = max(1, round(bb(1) + pad));
    y1 = max(1, round(bb(2) + pad));
    x2 = min(imgW, round(bb(1)+bb(3)-1 - pad));
    y2 = min(imgH, round(bb(2)+bb(4)-1 - pad));

    if x2 <= x1 || y2 <= y1
        billLabels(i) = "ILS Bill";
        billValues(i) = 0;
        continue;
    end

    roiH = H(y1:y2, x1:x2);
    roiS = S(y1:y2, x1:x2);
    roiV = V(y1:y2, x1:x2);

    m = (roiS > 0.12) & (roiV > 0.25);

    if nnz(m) < 300
        billLabels(i) = "ILS Bill";
        billValues(i) = 0;
        continue;
    end

    hMed = median(roiH(m));

    if (hMed < 0.04) || (hMed > 0.96)
        billLabels(i) = "20 ₪";  billValues(i) = 20;
    elseif (hMed >= 0.05) && (hMed < 0.12)
        billLabels(i) = "100 ₪"; billValues(i) = 100;
    elseif (hMed >= 0.22) && (hMed < 0.40)
        billLabels(i) = "50 ₪";  billValues(i) = 50;
    elseif (hMed >= 0.50) && (hMed < 0.70)
        billLabels(i) = "200 ₪"; billValues(i) = 200;
    else
        billLabels(i) = "ILS Bill"; billValues(i) = 0;
    end
end
end