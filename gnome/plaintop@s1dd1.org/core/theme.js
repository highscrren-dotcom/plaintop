// Theme and dynamic color adapter bridging shared/Styles, shared/Palettes, and shared/AdaptiveColors.
import * as Palettes from '../shared/palettes.js';
import * as Styles from '../shared/styles.js';
import * as AdaptiveColors from '../shared/adaptive_colors.js';

export const GNOME_ACCENTS = {
    blue: '#3584E4',
    teal: '#2190A4',
    green: '#3A944A',
    yellow: '#C88800',
    orange: '#ED5B00',
    red: '#E62D42',
    pink: '#D56199',
    purple: '#9141AC',
    slate: '#6F8396',
};

export function resolveGnomeAccent(name) {
    const clean = String(name || '').trim().toLowerCase();
    return GNOME_ACCENTS[clean] || GNOME_ACCENTS.blue;
}

export function hexToRgba(hex, alpha = 1) {
    const rgb = AdaptiveColors.parseHex(hex, [200, 204, 212]);
    const a = Math.max(0, Math.min(1, Number(alpha) || 0));
    return [rgb[0] / 255, rgb[1] / 255, rgb[2] / 255, a];
}

function rgbaCss(hex, alpha) {
    const rgb = AdaptiveColors.parseHex(hex, [20, 24, 32]);
    const a = Math.max(0, Math.min(1, Number(alpha) || 0)).toFixed(3);
    return `rgba(${rgb[0]}, ${rgb[1]}, ${rgb[2]}, ${a})`;
}

export function buildBoxCss(styleSpec, colors, paperOpacity = 94) {
    if (!styleSpec || !styleSpec.surface) {
        return 'background-color: transparent; border: none; border-radius: 0px; padding: 0px;';
    }
    const alpha = AdaptiveColors.surfaceAlpha(styleSpec, paperOpacity);
    const padY = Number(styleSpec.padY) || 0;
    const padRight = Number(styleSpec.padX) || 0;
    const padLeft = padRight + (Number(styleSpec.padLeftExtra) || 0);
    const radius = Number(styleSpec.radius) || 0;

    const borderRole = styleSpec.borderRole || 'dim';
    const borderHex = borderRole === 'accent' ? colors.accent : (borderRole === 'fg' ? colors.fg : colors.dim);
    const borderW = Number(styleSpec.borderWidth) || 0;
    const borderAlpha = Number(styleSpec.borderAlpha) || 0;

    const parts = [
        `background-color: ${rgbaCss(colors.paper, alpha)};`,
        `border-radius: ${radius}px;`,
        `padding: ${padY}px ${padRight}px ${padY}px ${padLeft}px;`,
    ];

    if (styleSpec.rail) {
        parts.push(`border: ${borderW}px solid ${rgbaCss(borderHex, borderAlpha)};`);
        parts.push(`border-left: 3px solid ${rgbaCss(colors.accent, 0.92)};`);
    } else if (borderW > 0 && borderAlpha > 0) {
        parts.push(`border: ${borderW}px solid ${rgbaCss(borderHex, borderAlpha)};`);
    } else {
        parts.push('border: none;');
    }

    return parts.join(' ');
}

export function resolveTheme({
    pluginId = 'org.s1dd1.plaintop',
    paletteId = 'stock',
    designStyle = 'plainext',
    colorMode = 'static',
    paperOpacity = 94,
    gnomeAccent = 'blue',
    preferDark = true,
    sample = null,
    globalSample = null,
} = {}) {
    const styleSpec = Styles.get(designStyle);
    const wCfg = Palettes.colorsFor(paletteId, pluginId);
    const base = {
        fg: wCfg.colorFg || wCfg.playerColorFg || wCfg.color || '#C8CCD4',
        accent: wCfg.colorAccent || wCfg.playerColorAccent || '#E05561',
        dim: wCfg.colorDim || wCfg.playerColorDim || '#6B7280',
        value: wCfg.colorValue || wCfg.colorToday || wCfg.colorAccent || '#8FB6E0',
        paper: wCfg.colorPaper || '#141820',
        today: wCfg.colorToday || wCfg.colorValue || '#8FB6E0',
        note: wCfg.colorNote || wCfg.colorToday || wCfg.colorValue || '#8FB6E0',
        holiday: wCfg.colorHoliday || '#C8A35A',
        spectrumLow: wCfg.color || wCfg.colorFg || '#C8CCD4',
        spectrumHigh: wCfg.colorHigh !== undefined ? wCfg.colorHigh : '',
    };

    const themeBg = preferDark ? '#1E1E1E' : '#FAFAFA';
    const themeAccent = resolveGnomeAccent(gnomeAccent);

    // Desktop wallpaper pixel sampling is scheduled for Phase 4; until then, synthesize
    // a polarity-aware background descriptor when wallpaper/adaptive mode is chosen without a sample.
    let effSample = sample;
    if (!effSample && (colorMode === 'wallpaper' || colorMode === 'adaptive' || colorMode === 'accent')) {
        const bgRgb = AdaptiveColors.parseHex(themeBg);
        const bgHsl = AdaptiveColors.rgbToHsl(bgRgb);
        effSample = {
            avg: bgRgb,
            luma: preferDark ? 0.08 : 0.88,
            p15: preferDark ? 0.05 : 0.82,
            p85: preferDark ? 0.14 : 0.94,
            spread: 0.09,
            isBright: !preferDark,
            isAchromatic: true,
            dominant: {rgb: bgRgb, hex: themeBg, h: bgHsl.h, s: bgHsl.s, l: bgHsl.l, chroma: 0, weight: 1},
            secondary: null,
            palette: [],
        };
    }

    const colors = AdaptiveColors.resolve({
        mode: colorMode,
        base,
        sample: effSample,
        globalSample: globalSample || effSample,
        styleSpec,
        paperOpacity,
        themeAccent,
        themeBg,
    });

    return {
        styleSpec,
        colors,
        boxCss: buildBoxCss(styleSpec, colors, paperOpacity),
    };
}
