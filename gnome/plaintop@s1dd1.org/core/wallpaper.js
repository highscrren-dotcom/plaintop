// Async GNOME desktop wallpaper sampler & unified theme resolver across all 5 widgets.
import GdkPixbuf from 'gi://GdkPixbuf';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';

import * as AdaptiveColors from '../shared/adaptive_colors.js';
import {colorSchemePrefersDark} from './layout_math.js';
import {resolveTheme} from './theme.js';
import {
    decodeFileUri,
    normalizePixelsToRgba,
    parseBackgroundXml,
    pickBackgroundUri,
    regionBoundsForWidget,
    synthesizeColorField,
} from './wallpaper_math.js';

const SAMPLE_W = 96;
const SAMPLE_H = 54;

function loadFileBytesAsync(path, cancel) {
    return new Promise((resolve, reject) => {
        if (!path || !cancel || cancel.is_cancelled()) {
            reject(new Error('cancelled'));
            return;
        }
        const file = Gio.File.new_for_path(path);
        file.load_contents_async(cancel, (f, res) => {
            try {
                const [ok, bytes] = f.load_contents_finish(res);
                if (!ok) reject(new Error(`failed reading ${path}`));
                else resolve(bytes);
            } catch (err) {
                reject(err);
            }
        });
    });
}

function decodePixbufAsync(bytes, width, height, cancel) {
    return new Promise((resolve, reject) => {
        if (!bytes || !cancel || cancel.is_cancelled()) {
            reject(new Error('cancelled'));
            return;
        }
        const stream = Gio.MemoryInputStream.new_from_bytes(new GLib.Bytes(bytes));
        GdkPixbuf.Pixbuf.new_from_stream_at_scale_async(
            stream,
            width,
            height,
            false,
            cancel,
            (_obj, res) => {
                try {
                    const pb = GdkPixbuf.Pixbuf.new_from_stream_finish(res);
                    resolve(pb);
                } catch (err) {
                    reject(err);
                } finally {
                    try {
                        stream.close_async(GLib.PRIORITY_DEFAULT, null, null);
                    } catch (_) {}
                }
            }
        );
    });
}

export class ThemeService {
    constructor(settings) {
        this._settings = settings;
        this._listeners = new Set();
        this._pixels = null;
        this._globalSample = null;

        this._ifaceSettings = null;
        this._ifaceSig = 0;
        this._bgSettings = null;
        this._bgSig = 0;
        this._extSig = 0;

        this._debounceTimer = 0;
        this._cancel = null;
        this._loadToken = 0;
    }

    enable() {
        try {
            this._ifaceSettings = new Gio.Settings({schema_id: 'org.gnome.desktop.interface'});
            this._ifaceSig = this._ifaceSettings.connect('changed', (_s, key) => {
                if (key === 'color-scheme' || key === 'accent-color') {
                    if (this._needsWallpaper()) this._scheduleRefresh();
                    else this._notify();
                }
            });
        } catch (_) {
            this._ifaceSettings = null;
        }

        try {
            this._bgSettings = new Gio.Settings({schema_id: 'org.gnome.desktop.background'});
            this._bgSig = this._bgSettings.connect('changed', (_s, key) => {
                if ([
                    'picture-uri',
                    'picture-uri-dark',
                    'picture-options',
                    'primary-color',
                    'secondary-color',
                    'color-shading-type',
                ].includes(key)) {
                    if (this._needsWallpaper()) this._scheduleRefresh();
                }
            });
        } catch (_) {
            this._bgSettings = null;
        }

        this._extSig = this._settings.connect('changed', (_s, key) => {
            if (key === 'color-mode') {
                if (this._needsWallpaper()) {
                    this._scheduleRefresh();
                } else {
                    this._cancelActiveLoad();
                    this._pixels = null;
                    this._globalSample = null;
                    this._notify();
                }
            } else if (key === 'adaptive-local') {
                this._notify();
            }
        });

        if (this._needsWallpaper()) {
            this._refreshBackground();
        }
    }

    subscribe(callback) {
        this._listeners.add(callback);
        return () => {
            this._listeners.delete(callback);
        };
    }

    _notify() {
        for (const cb of Array.from(this._listeners)) {
            try {
                cb();
            } catch (_) {}
        }
    }

    _needsWallpaper() {
        return ['adaptive', 'wallpaper', 'accent'].includes(this._settings.get_string('color-mode'));
    }

    hints() {
        let preferDark = true;
        let gnomeAccent = 'blue';
        const schema = this._ifaceSettings?.settings_schema;
        if (schema?.has_key('color-scheme')) {
            preferDark = colorSchemePrefersDark(this._ifaceSettings.get_string('color-scheme'), true);
        }
        if (schema?.has_key('accent-color')) {
            gnomeAccent = this._ifaceSettings.get_string('accent-color') || 'blue';
        }
        return {preferDark, gnomeAccent};
    }

    _readBgString(key, fallback = '') {
        if (!this._bgSettings?.settings_schema?.has_key(key)) return fallback;
        return this._bgSettings.get_string(key) || fallback;
    }

    _cancelActiveLoad() {
        this._loadToken++;
        if (this._cancel) {
            this._cancel.cancel();
            this._cancel = null;
        }
    }

    _scheduleRefresh() {
        if (this._debounceTimer) {
            GLib.source_remove(this._debounceTimer);
            this._debounceTimer = 0;
        }
        this._debounceTimer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 200, () => {
            this._debounceTimer = 0;
            this._refreshBackground();
            return GLib.SOURCE_REMOVE;
        });
    }

    _applySynthetic() {
        const rgba = synthesizeColorField({
            primaryColor: this._readBgString('primary-color', this.hints().preferDark ? '#1E1E1E' : '#FAFAFA'),
            secondaryColor: this._readBgString('secondary-color', ''),
            shadingType: this._readBgString('color-shading-type', 'solid'),
            width: SAMPLE_W,
            height: SAMPLE_H,
        });
        this._pixels = {rgba, width: SAMPLE_W, height: SAMPLE_H};
        this._globalSample = AdaptiveColors.analyzePixels(rgba, SAMPLE_W, SAMPLE_H);
        this._notify();
    }

    async _refreshBackground() {
        if (!this._needsWallpaper()) return;
        this._cancelActiveLoad();
        const token = this._loadToken;
        const cancel = new Gio.Cancellable();
        this._cancel = cancel;

        const {preferDark} = this.hints();
        const uri = pickBackgroundUri({
            pictureUri: this._readBgString('picture-uri', ''),
            pictureUriDark: this._readBgString('picture-uri-dark', ''),
            pictureOptions: this._readBgString('picture-options', 'zoom'),
            preferDark,
        });

        let path = decodeFileUri(uri);
        if (!path) {
            this._applySynthetic();
            return;
        }

        try {
            let bytes = await loadFileBytesAsync(path, cancel);
            if (token !== this._loadToken || cancel.is_cancelled()) return;

            if (path.toLowerCase().endsWith('.xml')) {
                const xmlText = new TextDecoder().decode(bytes);
                const nextPath = parseBackgroundXml(xmlText);
                if (!nextPath || nextPath === path) {
                    this._applySynthetic();
                    return;
                }
                path = nextPath;
                bytes = await loadFileBytesAsync(path, cancel);
                if (token !== this._loadToken || cancel.is_cancelled()) return;
            }

            const pb = await decodePixbufAsync(bytes, SAMPLE_W, SAMPLE_H, cancel);
            if (token !== this._loadToken || cancel.is_cancelled() || !pb) return;

            const w = pb.get_width();
            const h = pb.get_height();
            const rawPixels = typeof pb.read_pixel_bytes === 'function'
                ? pb.read_pixel_bytes().toArray()
                : pb.get_pixels();
            const rgba = normalizePixelsToRgba(rawPixels, w, h, pb.get_n_channels(), pb.get_rowstride());
            if (rgba.length === 0) {
                this._applySynthetic();
                return;
            }

            this._pixels = {rgba, width: w, height: h};
            this._globalSample = AdaptiveColors.analyzePixels(rgba, w, h);
            this._notify();
        } catch (_) {
            if (token !== this._loadToken || cancel.is_cancelled()) return;
            this._applySynthetic();
        }
    }

    resolveForWidget(pluginId, monitorRect = null, widgetRect = null) {
        const {preferDark, gnomeAccent} = this.hints();
        let sample = null;
        let globalSample = null;

        if (this._needsWallpaper() && this._pixels && this._globalSample) {
            globalSample = this._globalSample;
            if (this._settings.get_boolean('adaptive-local') && monitorRect && widgetRect) {
                const b = regionBoundsForWidget(monitorRect, widgetRect, this._pixels.width, this._pixels.height);
                sample = AdaptiveColors.analyzeRegion(
                    this._pixels.rgba,
                    this._pixels.width,
                    this._pixels.height,
                    b.x0,
                    b.y0,
                    b.x1,
                    b.y1
                ) || globalSample;
            } else {
                sample = globalSample;
            }
        }

        return resolveTheme({
            pluginId,
            paletteId: this._settings.get_string('palette'),
            designStyle: this._settings.get_string('design-style'),
            colorMode: this._settings.get_string('color-mode'),
            paperOpacity: this._settings.get_int('paper-opacity'),
            gnomeAccent,
            preferDark,
            sample,
            globalSample,
        });
    }

    disable() {
        if (this._debounceTimer) {
            GLib.source_remove(this._debounceTimer);
            this._debounceTimer = 0;
        }
        this._cancelActiveLoad();
        if (this._extSig && this._settings) {
            this._settings.disconnect(this._extSig);
            this._extSig = 0;
        }
        if (this._bgSig && this._bgSettings) {
            this._bgSettings.disconnect(this._bgSig);
            this._bgSig = 0;
        }
        if (this._ifaceSig && this._ifaceSettings) {
            this._ifaceSettings.disconnect(this._ifaceSig);
            this._ifaceSig = 0;
        }
        this._bgSettings = null;
        this._ifaceSettings = null;
        this._listeners.clear();
        this._pixels = null;
        this._globalSample = null;
        this._settings = null;
    }
}
