import GdkPixbuf from 'gi://GdkPixbuf';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';

import {resolveTheme} from '../gnome/plaintop@s1dd1.org/core/theme.js';
import {
    decodeFileUri,
    normalizePixelsToRgba,
    parseBackgroundXml,
    pickBackgroundUri,
    regionBoundsForWidget,
    synthesizeColorField,
} from '../gnome/plaintop@s1dd1.org/core/wallpaper_math.js';
import * as AdaptiveColors from '../gnome/plaintop@s1dd1.org/shared/adaptive_colors.js';

const log = typeof print === 'function' ? print : console.log;
function check(condition, message) {
    if (!condition) throw new Error(message);
}

// ── URI & XML background parsing ───────────────────────────────────────────────
check(decodeFileUri('file:///home/user/Wallpapers/my%20bg.png') === '/home/user/Wallpapers/my bg.png', 'decodeFileUri decodes file URI');
check(decodeFileUri('file://localhost/usr/share/wall.jpg') === '/usr/share/wall.jpg', 'decodeFileUri strips localhost');
check(decodeFileUri('/usr/share/direct.png') === '/usr/share/direct.png', 'decodeFileUri keeps POSIX paths');
check(decodeFileUri('https://example.com/bg.png') === '', 'decodeFileUri ignores remote URLs');

check(pickBackgroundUri({
    pictureUri: 'file:///light.png',
    pictureUriDark: 'file:///dark.png',
    pictureOptions: 'zoom',
    preferDark: true,
}) === 'file:///dark.png', 'preferDark selects picture-uri-dark');

check(pickBackgroundUri({
    pictureUri: 'file:///light.png',
    pictureUriDark: 'file:///dark.png',
    pictureOptions: 'zoom',
    preferDark: false,
}) === 'file:///light.png', 'light scheme selects picture-uri');

check(pickBackgroundUri({
    pictureUri: 'file:///light.png',
    pictureUriDark: 'file:///dark.png',
    pictureOptions: 'none',
    preferDark: true,
}) === '', 'picture-options=none suppresses wallpaper image');

const xml = `<background><static><duration>600</duration><file>/usr/share/backgrounds/bg&amp;1.jpg</file></static></background>`;
check(parseBackgroundXml(xml) === '/usr/share/backgrounds/bg&1.jpg', 'parseBackgroundXml extracts and unescapes <file>');
check(parseBackgroundXml('<background><transition><to>file:///a%20b.png</to></transition></background>') === '/a b.png', 'parseBackgroundXml falls back to <to>');

// ── Pixel normalization & synthetic fallback fields ────────────────────────────
const rgbPadded = new Uint8Array([
    10, 20, 30, 40, 50, 60, 0, 0,
    70, 80, 90, 100, 110, 120, 0, 0,
]);
const rgbaFromRgb = normalizePixelsToRgba(rgbPadded, 2, 2, 3, 8);
check(rgbaFromRgb.length === 16 && rgbaFromRgb[3] === 255 && rgbaFromRgb[12] === 100 && rgbaFromRgb[15] === 255, 'normalizePixelsToRgba handles 3ch + stride padding');

const rgbaPadded = new Uint8Array([
    1, 2, 3, 128, 4, 5, 6, 200, 0, 0, 0, 0,
    7, 8, 9, 64, 10, 11, 12, 255, 0, 0, 0, 0,
]);
const rgbaFromRgba = normalizePixelsToRgba(rgbaPadded, 2, 2, 4, 12);
check(rgbaFromRgba[3] === 128 && rgbaFromRgba[7] === 200 && rgbaFromRgba[11] === 64, 'normalizePixelsToRgba preserves 4ch alpha across stride');

const grad = synthesizeColorField({
    primaryColor: '#000000',
    secondaryColor: '#FFFFFF',
    shadingType: 'horizontal',
    width: 4,
    height: 2,
});
check(grad[0] === 0 && grad[12] === 255 && grad[15] === 255, 'synthesizeColorField horizontal gradient spans endpoints');

// ── Local region mapping & contrast-protected split-wallpaper resolution ───────
const mon0 = {x: 0, y: 0, width: 1920, height: 1080};
const bLeft = regionBoundsForWidget(mon0, {x: 40, y: 80, width: 420, height: 600}, 96, 54);
const bRight = regionBoundsForWidget(mon0, {x: 1300, y: 200, width: 500, height: 600}, 96, 54);
check(bLeft.x0 >= 0 && bLeft.x1 <= 30 && bRight.x0 >= 60 && bRight.x1 <= 96, 'regionBoundsForWidget separates left vs right monitor regions');

const mon2 = {x: 1920, y: 0, width: 1920, height: 1080};
const bMon2 = regionBoundsForWidget(mon2, {x: 2880, y: 0, width: 480, height: 540}, 96, 54);
check(bMon2.x0 === 48 && bMon2.x1 === 72 && bMon2.y0 === 0 && bMon2.y1 === 27, 'regionBoundsForWidget shifts coordinates by monitor origin');
check(regionBoundsForWidget(null, {x: 0, y: 0, width: 100, height: 100}, 96, 54).key === 'full', 'missing monitor falls back to full frame');

// Split canvas: bright left half (#F2F4F8), dark right half (#10141C)
const split = new Uint8ClampedArray(96 * 54 * 4);
for (let y = 0; y < 54; y++) {
    for (let x = 0; x < 96; x++) {
        const i = (y * 96 + x) * 4;
        if (x < 48) {
            split[i] = 242; split[i + 1] = 244; split[i + 2] = 248; split[i + 3] = 255;
        } else {
            split[i] = 16; split[i + 1] = 20; split[i + 2] = 28; split[i + 3] = 255;
        }
    }
}
const globalSample = AdaptiveColors.analyzePixels(split, 96, 54);
const leftSample = AdaptiveColors.analyzeRegion(split, 96, 54, bLeft.x0, bLeft.y0, bLeft.x1, bLeft.y1);
const rightSample = AdaptiveColors.analyzeRegion(split, 96, 54, bRight.x0, bRight.y0, bRight.x1, bRight.y1);
check(leftSample.isBright === true && rightSample.isBright === false, 'local analysis distinguishes bright vs dark wallpaper halves');

const leftTheme = resolveTheme({
    pluginId: 'org.s1dd1.plaintop',
    designStyle: 'plainext',
    colorMode: 'wallpaper',
    sample: leftSample,
    globalSample,
});
const rightTheme = resolveTheme({
    pluginId: 'org.s1dd1.plaintop',
    designStyle: 'plainext',
    colorMode: 'wallpaper',
    sample: rightSample,
    globalSample,
});
check(
    AdaptiveColors.relLum(AdaptiveColors.parseHex(leftTheme.colors.fg)) < 0.25,
    'wallpaper mode picks dark ink over bright left region'
);
check(
    AdaptiveColors.relLum(AdaptiveColors.parseHex(rightTheme.colors.fg)) > 0.65,
    'wallpaper mode picks light ink over dark right region'
);

const adaptLeft = resolveTheme({
    pluginId: 'org.s1dd1.plaintop',
    paletteId: 'nord',
    designStyle: 'glass',
    colorMode: 'adaptive',
    sample: leftSample,
    globalSample,
});
check(Boolean(adaptLeft.colors.fg) && Boolean(adaptLeft.colors.accent), 'adaptive mode resolves with pixel sample');

// ── Real GdkPixbuf scale + decode check in GJS ─────────────────────────────────
const hdr = new TextEncoder().encode('P6\n4 4\n255\n');
const ppm = new Uint8Array(hdr.length + 16 * 3);
ppm.set(hdr, 0);
for (let i = 0; i < 16; i++) {
    ppm[hdr.length + i * 3] = 220;
    ppm[hdr.length + i * 3 + 1] = 40;
    ppm[hdr.length + i * 3 + 2] = 40;
}
const stream = Gio.MemoryInputStream.new_from_bytes(new GLib.Bytes(ppm));
let pb;
try {
    pb = GdkPixbuf.Pixbuf.new_from_stream_at_scale(stream, 96, 54, false, null);
} finally {
    stream.close(null);
}
check(pb && pb.get_width() === 96 && pb.get_height() === 54, 'GdkPixbuf scales in-memory image to 96x54');
const rawPx = typeof pb.read_pixel_bytes === 'function' ? pb.read_pixel_bytes().toArray() : pb.get_pixels();
const denseRgba = normalizePixelsToRgba(rawPx, pb.get_width(), pb.get_height(), pb.get_n_channels(), pb.get_rowstride());
const pixSample = AdaptiveColors.analyzePixels(denseRgba, 96, 54);
check(pixSample && !pixSample.isAchromatic && pixSample.dominant.rgb[0] > 180, 'GdkPixbuf pixel sample preserves crimson dominant color');

log('GNOME wallpaper sampler: OK');
