// Pure JS layout anchoring, GNOME color-scheme polarity, and text-shadow helpers (GJS and Node safe).

export const ANCHORS = ['top-left', 'top-right', 'bottom-left', 'bottom-right', 'center'];

export function normalizeAnchor(anchor) {
    const clean = String(anchor || '').trim().toLowerCase();
    return ANCHORS.includes(clean) ? clean : 'top-left';
}

export function computeAnchorPosition(workArea, actorSize, anchor = 'top-left', offX = 0, offY = 0) {
    const wa = workArea || {x: 0, y: 0, width: 1920, height: 1080};
    const w = Math.max(0, Number(actorSize?.width) || 0);
    const h = Math.max(0, Number(actorSize?.height) || 0);
    const ox = Number(offX) || 0;
    const oy = Number(offY) || 0;
    const a = normalizeAnchor(anchor);

    let x = wa.x + ox;
    let y = wa.y + oy;

    if (a === 'top-right') {
        x = wa.x + wa.width - w - ox;
        y = wa.y + oy;
    } else if (a === 'bottom-left') {
        x = wa.x + ox;
        y = wa.y + wa.height - h - oy;
    } else if (a === 'bottom-right') {
        x = wa.x + wa.width - w - ox;
        y = wa.y + wa.height - h - oy;
    } else if (a === 'center') {
        x = wa.x + Math.round((wa.width - w) / 2) + ox;
        y = wa.y + Math.round((wa.height - h) / 2) + oy;
    }

    const maxX = wa.x + Math.max(0, wa.width - Math.min(Math.max(32, w), wa.width));
    const maxY = wa.y + Math.max(0, wa.height - Math.min(Math.max(32, h), wa.height));
    return {
        x: Math.round(Math.max(wa.x, Math.min(x, maxX))),
        y: Math.round(Math.max(wa.y, Math.min(y, maxY))),
    };
}

export function colorSchemePrefersDark(scheme, fallback = true) {
    const s = String(scheme || '').trim().toLowerCase();
    if (s === 'prefer-dark') return true;
    if (s === 'default' || s === 'prefer-light') return false;
    return Boolean(fallback);
}

export function textShadowForTheme(styleSpec, fgHex, relLumFn, parseHexFn) {
    if (styleSpec?.surface) return 'none';
    if (typeof relLumFn === 'function' && typeof parseHexFn === 'function') {
        const lum = relLumFn(parseHexFn(fgHex));
        if (lum < 0.35) return '0 1px 2px rgba(255, 255, 255, 0.55)';
    }
    return '0 1px 2px rgba(0, 0, 0, 0.55)';
}
