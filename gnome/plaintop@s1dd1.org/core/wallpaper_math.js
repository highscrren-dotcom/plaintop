// Pure JS wallpaper URI parsing, XML extraction, pixel normalization, and region mapping (GJS and Node safe).
import {parseHex} from '../shared/adaptive_colors.js';

export function decodeFileUri(uri) {
    const raw = String(uri || '').trim();
    if (!raw) return '';
    if (raw.startsWith('/')) return raw;
    if (!raw.startsWith('file://')) return '';

    let pathPart = raw.slice(7);
    if (pathPart.startsWith('localhost/')) {
        pathPart = pathPart.slice(9);
    }
    try {
        pathPart = decodeURIComponent(pathPart);
    } catch (_) {}
    return pathPart.startsWith('/') ? pathPart : '';
}

export function pickBackgroundUri({
    pictureUri = '',
    pictureUriDark = '',
    pictureOptions = 'zoom',
    preferDark = true,
} = {}) {
    const opt = String(pictureOptions || 'zoom').trim().toLowerCase();
    if (opt === 'none') return '';
    const light = String(pictureUri || '').trim();
    const dark = String(pictureUriDark || '').trim();
    if (preferDark) return dark || light || '';
    return light || dark || '';
}

function unescapeXml(str) {
    return str
        .replace(/&amp;/g, '&')
        .replace(/&apos;/g, '\'')
        .replace(/&quot;/g, '"')
        .replace(/&lt;/g, '<')
        .replace(/&gt;/g, '>');
}

export function parseBackgroundXml(xmlText) {
    const src = String(xmlText || '');
    for (const tag of ['file', 'to', 'from']) {
        const m = src.match(new RegExp(`<${tag}>([\\s\\S]*?)</${tag}>`, 'i'));
        if (m && m[1]) {
            const cleaned = unescapeXml(m[1]).trim();
            if (!cleaned) continue;
            return cleaned.startsWith('file://') ? decodeFileUri(cleaned) : cleaned;
        }
    }
    return '';
}

export function normalizePixelsToRgba(pixels, width, height, nChannels = 4, rowstride = 0) {
    const w = Math.max(0, Math.trunc(Number(width) || 0));
    const h = Math.max(0, Math.trunc(Number(height) || 0));
    const ch = Math.max(3, Math.trunc(Number(nChannels) || 4));
    const stride = Math.max(w * ch, Math.trunc(Number(rowstride) || w * ch));
    if (!pixels || w <= 0 || h <= 0) return new Uint8ClampedArray(0);

    const out = new Uint8ClampedArray(w * h * 4);
    for (let y = 0; y < h; y++) {
        const srcRow = y * stride;
        const dstRow = y * w * 4;
        for (let x = 0; x < w; x++) {
            const si = srcRow + x * ch;
            const di = dstRow + x * 4;
            out[di] = pixels[si] ?? 0;
            out[di + 1] = pixels[si + 1] ?? 0;
            out[di + 2] = pixels[si + 2] ?? 0;
            out[di + 3] = ch >= 4 ? (pixels[si + 3] ?? 255) : 255;
        }
    }
    return out;
}

export function synthesizeColorField({
    primaryColor = '#141820',
    secondaryColor = '',
    shadingType = 'solid',
    width = 96,
    height = 54,
} = {}) {
    const w = Math.max(1, Math.trunc(Number(width) || 96));
    const h = Math.max(1, Math.trunc(Number(height) || 54));
    const c1 = parseHex(primaryColor, [20, 24, 32]);
    const c2 = String(secondaryColor || '').trim() ? parseHex(secondaryColor, c1) : c1;
    const mode = String(shadingType || 'solid').trim().toLowerCase();

    const out = new Uint8ClampedArray(w * h * 4);
    for (let y = 0; y < h; y++) {
        for (let x = 0; x < w; x++) {
            let t = 0;
            if (mode === 'horizontal') t = w > 1 ? x / (w - 1) : 0;
            else if (mode === 'vertical') t = h > 1 ? y / (h - 1) : 0;

            const di = (y * w + x) * 4;
            out[di] = Math.round(c1[0] + (c2[0] - c1[0]) * t);
            out[di + 1] = Math.round(c1[1] + (c2[1] - c1[1]) * t);
            out[di + 2] = Math.round(c1[2] + (c2[2] - c1[2]) * t);
            out[di + 3] = 255;
        }
    }
    return out;
}

export function regionBoundsForWidget(monitorRect, widgetRect, sampleW = 96, sampleH = 54) {
    const sw = Math.max(1, Math.trunc(Number(sampleW) || 96));
    const sh = Math.max(1, Math.trunc(Number(sampleH) || 54));
    if (!monitorRect || !widgetRect || !(monitorRect.width > 1) || !(monitorRect.height > 1)) {
        return {x0: 0, y0: 0, x1: sw, y1: sh, key: 'full'};
    }

    const relX = Number(widgetRect.x) - Number(monitorRect.x);
    const relY = Number(widgetRect.y) - Number(monitorRect.y);
    if (!Number.isFinite(relX) || !Number.isFinite(relY)) {
        return {x0: 0, y0: 0, x1: sw, y1: sh, key: 'full'};
    }
    const ww = Math.max(1, Number(widgetRect.width) || 1);
    const wh = Math.max(1, Number(widgetRect.height) || 1);

    const rx = Math.max(0, Math.min(monitorRect.width, relX));
    const ry = Math.max(0, Math.min(monitorRect.height, relY));
    const rx2 = Math.max(rx + 1, Math.min(monitorRect.width, relX + ww));
    const ry2 = Math.max(ry + 1, Math.min(monitorRect.height, relY + wh));

    const x0 = Math.max(0, Math.min(sw - 1, Math.floor((rx / monitorRect.width) * sw)));
    const y0 = Math.max(0, Math.min(sh - 1, Math.floor((ry / monitorRect.height) * sh)));
    const x1 = Math.max(x0 + 1, Math.min(sw, Math.ceil((rx2 / monitorRect.width) * sw)));
    const y1 = Math.max(y0 + 1, Math.min(sh, Math.ceil((ry2 / monitorRect.height) * sh)));
    return {x0, y0, x1, y1, key: `${x0},${y0},${x1},${y1}`};
}
