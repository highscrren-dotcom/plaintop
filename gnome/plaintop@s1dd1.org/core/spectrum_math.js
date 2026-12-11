// Pure JS spectrum math, band mapping, EMA smoothing, and bar geometry (GJS and Node safe).
import {parseHex} from '../shared/adaptive_colors.js';

export function clamp01(value) {
    const n = Number(value);
    if (!Number.isFinite(n)) return 0;
    return Math.max(0, Math.min(1, n));
}

export function bandOf(i, count, mirror = false, reverse = false) {
    const c = Math.max(2, Number(count) || 2);
    let k = reverse ? c - 1 - i : i;
    if (mirror) {
        const half = Math.floor(c / 2);
        k = k < half ? k : c - 1 - k;
        return Math.min(k * 2, c - 1);
    }
    return Math.max(0, Math.min(c - 1, k));
}

export function bandRatio(i, count, mirror = false, reverse = false) {
    const c = Math.max(2, Number(count) || 2);
    let k = reverse ? c - 1 - i : i;
    if (mirror) {
        const half = Math.floor(c / 2);
        k = k < half ? k : c - 1 - k;
        return half > 1 ? k / (half - 1) : 0;
    }
    return c > 1 ? k / (c - 1) : 0;
}

export function parseBandsResponse(text, count, {mirror = false, reverse = false} = {}) {
    const rawStr = String(text ?? '').trim();
    if (!rawStr) return null;
    const raw = rawStr.split(',');
    const c = Math.max(2, Number(count) || 2);
    if (raw.length < c) return null;

    const values = new Array(raw.length);
    let peak = 0;
    for (let i = 0; i < raw.length; i++) {
        const num = Number(raw[i]);
        if (!Number.isFinite(num)) return null;
        const v = clamp01(num / 1000);
        values[i] = v;
        if (v > peak) peak = v;
    }

    const levels = new Array(c);
    for (let i = 0; i < c; i++) {
        levels[i] = values[bandOf(i, c, mirror, reverse)];
    }
    return {levels, peak};
}

export function smoothLevels(prev, target, dtMs, smoothMs = 70) {
    const n = Array.isArray(target) ? target.length : 0;
    const out = new Array(n);
    const sm = Math.max(0, Number(smoothMs) || 0);
    const alpha = sm <= 0 ? 1 : (1 - Math.exp(-Math.max(1, Number(dtMs) || 16) / sm));

    for (let i = 0; i < n; i++) {
        const t = clamp01(target[i]);
        const p = (prev && i < prev.length) ? clamp01(prev[i]) : 0;
        if (alpha >= 1) {
            out[i] = t;
        } else {
            const v = p + (t - p) * alpha;
            out[i] = (t === 0 && v < 1e-4) ? 0 : v;
        }
    }
    return out;
}

export function spectrumCanvasSize(opts = {}) {
    const isRing = Number(opts.layout ?? 0) !== 1;
    const count = Math.max(2, Number(opts.bars ?? 96) || 96);
    const radius = Math.max(20, Number(opts.radius ?? 180) || 180);
    const thickness = Math.max(1, Number(opts.thickness ?? 4) || 4);
    const spacing = Math.max(0, Number.isFinite(Number(opts.spacing)) ? Number(opts.spacing) : 2);
    const minLength = Math.max(0, Number.isFinite(Number(opts.minLength)) ? Number(opts.minLength) : 6);
    const maxLength = Math.max(4, Number(opts.maxLength ?? 120) || 120);
    const reach = minLength + maxLength;
    const width = isRing
        ? Math.ceil(2 * (radius + reach + thickness))
        : Math.ceil(count * (thickness + spacing));
    const height = isRing ? width : Math.ceil(reach + thickness);
    return {width, height, isRing, count, reach};
}

// Returns bar rectangle(s) in pivot-local coordinates matching Ring.qml:
// - element 0 (solid bar): single rect of length minLength + level * maxLength
// - element 1 (segmented blocks): array of lit block rects across [minLength + maxLength]
// - growth 0 = outward/up, 1 = inward/down, 2 = both ways centered
export function computeBarGeometry(level, opts = {}) {
    const isRing = Number(opts.layout ?? 0) !== 1;
    const base = isRing ? Math.max(20, Number(opts.radius ?? 180) || 180) : 0;
    const thickness = Math.max(1, Number(opts.thickness ?? 4) || 4);
    const minLength = Math.max(0, Number.isFinite(Number(opts.minLength)) ? Number(opts.minLength) : 6);
    const maxLength = Math.max(4, Number(opts.maxLength ?? 120) || 120);
    const reach = minLength + maxLength;
    const element = Number(opts.element ?? 0) === 1 ? 1 : 0;
    const growth = Math.max(0, Math.min(2, Number(opts.growth ?? 0) || 0));
    const lv = clamp01(level);

    if (element === 0) {
        const len = minLength + lv * maxLength;
        const y = growth === 1
            ? -base
            : (growth === 2 ? -(base + len / 2) : -(base + len));
        return [{x: -thickness / 2, y, w: thickness, h: len}];
    }

    const blockSize = Math.max(1, Number(opts.blockSize) || 6);
    const blockGap = Math.max(1, Number(opts.blockGap) || 3);
    const stepH = blockSize + blockGap;
    const slots = Math.max(1, Math.floor(reach / stepH));
    const lit = Math.round(lv * slots);
    if (lit <= 0) return [];

    const stackY = growth === 1
        ? -base
        : (growth === 2 ? -(base + reach / 2) : -(base + reach));
    const spanH = slots * blockSize + (slots - 1) * blockGap;
    const centerStart = Math.floor((slots - lit) / 2);

    const rects = [];
    for (let k = 0; k < slots; k++) {
        const isLit = growth === 2
            ? (k >= centerStart && k < centerStart + lit)
            : (k < lit);
        if (!isLit) continue;

        let by;
        if (growth === 1) {
            by = stackY + k * stepH;
        } else if (growth === 2) {
            by = stackY + (reach - spanH) / 2 + k * stepH;
        } else {
            by = stackY + reach - (k + 1) * blockSize - k * blockGap;
        }
        rects.push({x: -thickness / 2, y: by, w: thickness, h: blockSize});
    }
    return rects;
}

export function blendRgb(lowHex, highHex, ratio = 0) {
    const lo = parseHex(lowHex, [200, 204, 212]);
    const cleanHigh = String(highHex || '').trim();
    if (!cleanHigh) {
        return [lo[0] / 255, lo[1] / 255, lo[2] / 255];
    }
    const hi = parseHex(cleanHigh, lo);
    const t = clamp01(ratio);
    return [
        (lo[0] + (hi[0] - lo[0]) * t) / 255,
        (lo[1] + (hi[1] - lo[1]) * t) / 255,
        (lo[2] + (hi[2] - lo[2]) * t) / 255,
    ];
}

export function pollIntervalMs({
    relayUp = false,
    failCount = 0,
    sounding = false,
    hideWhenQuiet = true,
    dataRate = 24,
    idleRate = 4,
} = {}) {
    if (!relayUp && failCount > 0) {
        return Math.min(5000, Math.round(500 * Math.pow(2, Math.min(4, failCount - 1))));
    }
    if (sounding || !hideWhenQuiet) {
        return Math.max(8, Math.round(1000 / Math.max(1, Number(dataRate) || 24)));
    }
    return Math.max(100, Math.round(1000 / Math.max(1, Number(idleRate) || 4)));
}
