// Cairo St.DrawingArea audio spectrum widget backed by spectrum/relay.py HTTP endpoint.
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Soup from 'gi://Soup';
import St from 'gi://St';

import {
    bandRatio,
    blendRgb,
    computeBarGeometry,
    parseBandsResponse,
    pollIntervalMs,
    smoothLevels,
    spectrumCanvasSize,
} from '../core/spectrum_math.js';
import {hexToRgba} from '../core/theme.js';
import {
    attachToDesktopBackground,
    connectThemeSource,
    positionBox,
    resolveWidgetTheme,
} from '../core/ui_helpers.js';

export class SpectrumWidget {
    constructor(settings, themeService = null) {
        this._settings = settings;
        this._themeService = themeService;
        this._cancel = null;
        this._session = null;
        this._area = null;
        this._repaintId = 0;
        this._pollTimer = 0;
        this._quietTimer = 0;
        this._smoothTimer = 0;
        this._settingsId = 0;
        this._mount = null;
        this._themeWatcher = null;
        this._theme = null;

        this._opts = null;
        this._geom = null;
        this._targetLevels = [];
        this._levels = [];
        this._sounding = false;
        this._relayUp = false;
        this._failCount = 0;
        this._inFlight = false;
        this._lastFrameUs = 0;
    }

    _readOpts() {
        const s = this._settings;
        return {
            port: s.get_int('spectrum-relay-port'),
            layout: s.get_int('spectrum-layout'),
            element: s.get_int('spectrum-element'),
            growth: s.get_int('spectrum-growth'),
            bars: s.get_int('spectrum-bars'),
            radius: s.get_int('spectrum-radius'),
            span: s.get_int('spectrum-span'),
            startAngle: s.get_int('spectrum-start-angle'),
            thickness: s.get_int('spectrum-thickness'),
            spacing: s.get_int('spectrum-spacing'),
            minLength: s.get_int('spectrum-min-length'),
            maxLength: s.get_int('spectrum-max-length'),
            blockSize: s.get_int('spectrum-block-size'),
            blockGap: s.get_int('spectrum-block-gap'),
            rounded: s.get_boolean('spectrum-rounded'),
            guide: s.get_boolean('spectrum-guide'),
            mono: s.get_boolean('spectrum-mono'),
            mirror: s.get_boolean('spectrum-mirror'),
            reverse: s.get_boolean('spectrum-reverse'),
            hideWhenQuiet: s.get_boolean('spectrum-hide-when-quiet'),
            dataRate: s.get_int('spectrum-data-rate'),
            idleRate: s.get_int('spectrum-idle-rate'),
            smoothMs: s.get_int('spectrum-smooth-ms'),
        };
    }

    enable() {
        this._cancel = new Gio.Cancellable();
        this._session = new Soup.Session({timeout: 2});
        this._opts = this._readOpts();
        this._syncArrays();

        this._area = new St.DrawingArea({
            style_class: 'plaintop-spectrum',
            reactive: false,
            can_focus: false,
        });
        this._repaintId = this._area.connect('repaint', area => this._onRepaint(area));
        this._mount = attachToDesktopBackground(this._area, () => this.reposition());

        this._themeWatcher = connectThemeSource(this._themeService, () => {
            this.applyStyle();
            this._queueRepaint();
        });

        this._settingsId = this._settings.connect('changed', (_s, key) => {
            const isTheme = ['design-style', 'palette', 'color-mode', 'paper-opacity', 'opacity'].includes(key);
            if (!key.startsWith('spectrum-') && !isTheme) return;
            this._opts = this._readOpts();
            this._syncArrays();
            this.applyStyle();
            this._syncFade();
            this._queueRepaint();
            if ([
                'spectrum-data-rate',
                'spectrum-idle-rate',
                'spectrum-relay-port',
                'spectrum-hide-when-quiet',
            ].includes(key)) {
                this._scheduleNextPoll(20);
            }
        });

        this.applyStyle();
        this._syncFade();
        this._queueRepaint();
        this._poll();
    }

    _syncArrays() {
        const count = Math.max(2, this._opts ? this._opts.bars : 96);
        if (this._targetLevels.length !== count) {
            this._targetLevels = new Array(count).fill(0);
            this._levels = new Array(count).fill(0);
        }
    }

    applyStyle() {
        if (!this._area) return;
        this._opts = this._readOpts();
        this._geom = spectrumCanvasSize(this._opts);
        this._area.set_size(this._geom.width, this._geom.height);
        this.reposition();
        this._theme = resolveWidgetTheme(
            this._settings,
            this._themeService || this._themeWatcher,
            'org.s1dd1.plainspectrum',
            this._area,
            this._settings.get_int('spectrum-monitor-index')
        );

        if (this._theme.styleSpec?.spectrumPlate && this._theme.styleSpec?.surface) {
            this._area.set_style(this._theme.boxCss);
        } else {
            this._area.set_style('background-color: transparent; border: none; border-radius: 0px;');
        }
        this._syncFade();
    }

    reposition() {
        positionBox(
            this._area,
            this._settings.get_int('spectrum-monitor-index'),
            this._settings.get_int('spectrum-offset-x'),
            this._settings.get_int('spectrum-offset-y'),
            this._settings.get_string('spectrum-anchor')
        );
    }

    _syncFade() {
        if (!this._area || !this._opts) return;
        const hidden = this._opts.hideWhenQuiet && !this._sounding;
        this._area.opacity = hidden ? 0 : Math.round(this._settings.get_int('opacity') * 255 / 100);
    }

    _queueRepaint() {
        if (this._area) this._area.queue_repaint();
    }

    _restartQuietTimer() {
        if (this._quietTimer) {
            GLib.source_remove(this._quietTimer);
            this._quietTimer = 0;
        }
        this._quietTimer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 900, () => {
            this._quietTimer = 0;
            this._sounding = false;
            this._targetLevels.fill(0);
            this._syncFade();
            this._ensureSmoothTimer();
            this._queueRepaint();
            return GLib.SOURCE_REMOVE;
        });
    }

    _ensureSmoothTimer() {
        if (!this._opts || this._opts.smoothMs <= 0) {
            this._levels = this._targetLevels.slice();
            return;
        }
        if (this._smoothTimer) return;
        this._lastFrameUs = GLib.get_monotonic_time();
        const fps = Math.min(60, Math.max(24, this._opts.dataRate));
        const intervalMs = Math.max(16, Math.round(1000 / fps));
        this._smoothTimer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, intervalMs, () => {
            if (!this._area || !this._opts) {
                this._smoothTimer = 0;
                return GLib.SOURCE_REMOVE;
            }
            const nowUs = GLib.get_monotonic_time();
            const dtMs = Math.max(1, (nowUs - this._lastFrameUs) / 1000);
            this._lastFrameUs = nowUs;
            this._levels = smoothLevels(this._levels, this._targetLevels, dtMs, this._opts.smoothMs);
            this._queueRepaint();

            const activeTarget = this._targetLevels.some(v => v > 0.001);
            const nonZero = this._levels.some(v => v > 0);
            if (!activeTarget && !nonZero) {
                this._smoothTimer = 0;
                return GLib.SOURCE_REMOVE;
            }
            return GLib.SOURCE_CONTINUE;
        });
    }

    _scheduleNextPoll(delayOverrideMs = null) {
        if (this._pollTimer) {
            GLib.source_remove(this._pollTimer);
            this._pollTimer = 0;
        }
        if (!this._cancel || this._cancel.is_cancelled() || !this._opts) return;
        const delayMs = delayOverrideMs !== null
            ? delayOverrideMs
            : pollIntervalMs({
                relayUp: this._relayUp,
                failCount: this._failCount,
                sounding: this._sounding,
                hideWhenQuiet: this._opts.hideWhenQuiet,
                dataRate: this._opts.dataRate,
                idleRate: this._opts.idleRate,
            });
        this._pollTimer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, delayMs, () => {
            this._pollTimer = 0;
            this._poll();
            return GLib.SOURCE_REMOVE;
        });
    }

    _poll() {
        const cancel = this._cancel;
        if (!cancel || cancel.is_cancelled() || !this._session || !this._opts) return;
        if (this._inFlight) return;
        this._inFlight = true;

        const opts = this._opts;
        const count = Math.max(2, opts.bars);
        const url = `http://127.0.0.1:${opts.port}/bands?bars=${count}${opts.mono ? '&mono=1' : ''}`;
        const msg = Soup.Message.new('GET', url);
        if (!msg) {
            this._inFlight = false;
            this._handlePollFailure();
            this._scheduleNextPoll();
            return;
        }

        this._session.send_and_read_async(msg, GLib.PRIORITY_DEFAULT, cancel, (sess, res) => {
            if (!cancel || cancel !== this._cancel || cancel.is_cancelled()) return;
            this._inFlight = false;

            try {
                const bytes = sess.send_and_read_finish(res);
                if (msg.get_status() !== 200) {
                    this._handlePollFailure();
                    this._scheduleNextPoll();
                    return;
                }
                const text = bytes ? new TextDecoder().decode(bytes.toArray()) : '';
                const parsed = parseBandsResponse(text, count, {
                    mirror: opts.mirror,
                    reverse: opts.reverse,
                });
                if (!parsed) {
                    this._handlePollFailure();
                    this._scheduleNextPoll();
                    return;
                }

                this._relayUp = true;
                this._failCount = 0;
                this._targetLevels = parsed.levels;
                if (parsed.peak > 0.02) {
                    this._sounding = true;
                    this._restartQuietTimer();
                    this._syncFade();
                }
                const anyMovement = this._sounding || !opts.hideWhenQuiet
                    ? (parsed.peak > 0.001 || this._levels.some(v => v > 0))
                    : false;
                if (anyMovement) {
                    if (opts.smoothMs <= 0) {
                        this._levels = parsed.levels.slice();
                        this._queueRepaint();
                    } else {
                        this._ensureSmoothTimer();
                    }
                }
            } catch (_) {
                if (!cancel || cancel !== this._cancel || cancel.is_cancelled()) return;
                this._handlePollFailure();
            }
            this._scheduleNextPoll();
        });
    }

    _handlePollFailure() {
        this._relayUp = false;
        this._failCount = Math.min(this._failCount + 1, 10);
        if (this._sounding) {
            this._sounding = false;
            this._targetLevels.fill(0);
            this._syncFade();
            this._ensureSmoothTimer();
            this._queueRepaint();
        }
    }

    _roundedRectPath(cr, x, y, w, h, r) {
        const rr = Math.min(r, w / 2, h / 2);
        if (rr <= 0.25) {
            cr.rectangle(x, y, w, h);
            return;
        }
        cr.newSubPath();
        cr.arc(x + w - rr, y + rr, rr, -Math.PI / 2, 0);
        cr.arc(x + w - rr, y + h - rr, rr, 0, Math.PI / 2);
        cr.arc(x + rr, y + h - rr, rr, Math.PI / 2, Math.PI);
        cr.arc(x + rr, y + rr, rr, Math.PI, 3 * Math.PI / 2);
        cr.closePath();
    }

    _onRepaint(area) {
        const cr = area.get_context();
        try {
            const [w, h] = area.get_surface_size();
            const opts = this._opts || this._readOpts();
            const theme = this._theme || resolveWidgetTheme(
                this._settings,
                this._themeService || this._themeWatcher,
                'org.s1dd1.plainspectrum',
                this._area,
                this._settings.get_int('spectrum-monitor-index')
            );
            const c = theme.colors;
            const spec = theme.styleSpec || {};

            const isRing = Number(opts.layout) !== 1;
            const count = Math.max(2, Number(opts.bars) || 96);
            const styled = (this._settings.get_string('design-style') || 'plainext') !== 'plainext';
            const showGuide = Boolean(opts.guide) || (styled && Boolean(spec.spectrumGuide));
            const showDoubleGuide = styled && Boolean(spec.spectrumDoubleGuide);
            const showHalo = styled && Boolean(spec.spectrumHalo);
            const effRounded = Boolean(opts.rounded) || (styled && Boolean(spec.spectrumRounded));
            const effElement = (styled && Boolean(spec.spectrumBlocks)) ? 1 : Number(opts.element);

            const [fgR, fgG, fgB] = hexToRgba(c.spectrumLow || c.fg, 1);
            const highHex = c.spectrumHigh || '';

            if (isRing) {
                const cx = w / 2;
                const cy = h / 2;
                if (showHalo) {
                    const [hr, hg, hb] = hexToRgba(highHex || c.accent || c.fg, 0.16);
                    cr.setSourceRGBA(hr, hg, hb, 0.16);
                    cr.setLineWidth(4);
                    cr.arc(cx, cy, opts.radius + 4, 0, Math.PI * 2);
                    cr.stroke();
                }
                if (showGuide) {
                    cr.setSourceRGBA(fgR, fgG, fgB, 0.35);
                    cr.setLineWidth(1);
                    cr.arc(cx, cy, opts.radius, 0, Math.PI * 2);
                    cr.stroke();
                }
                if (showDoubleGuide) {
                    const [dr, dg, db] = hexToRgba(highHex || c.fg, 0.22);
                    const outerR = opts.radius + Math.max(16, Math.round(opts.maxLength * 0.45));
                    cr.setSourceRGBA(dr, dg, db, 0.22);
                    cr.setLineWidth(1);
                    cr.arc(cx, cy, outerR, 0, Math.PI * 2);
                    cr.stroke();
                }
            } else if (showGuide || showDoubleGuide) {
                const baseY = opts.growth === 1
                    ? 0.5
                    : (opts.growth === 2 ? Math.round(h / 2) + 0.5 : Math.max(0.5, h - 0.5));
                cr.setSourceRGBA(fgR, fgG, fgB, 0.28);
                cr.setLineWidth(1);
                cr.moveTo(0, baseY);
                cr.lineTo(w, baseY);
                cr.stroke();
            }

            const geomOpts = {...opts, element: effElement};
            const stepDeg = opts.span / count;
            const stepX = opts.thickness + opts.spacing;
            const linePivotY = opts.growth === 1
                ? opts.thickness / 2
                : (opts.growth === 2 ? h / 2 : h - opts.thickness / 2);

            for (let i = 0; i < count; i++) {
                const lv = this._levels[i] || 0;
                const rects = computeBarGeometry(lv, geomOpts);
                if (rects.length === 0) continue;

                const ratio = bandRatio(i, count, opts.mirror, opts.reverse);
                const [r, g, b] = blendRgb(c.spectrumLow || c.fg, highHex, ratio);
                cr.setSourceRGBA(r, g, b, 1);

                cr.save();
                if (isRing) {
                    const deg = opts.startAngle + i * stepDeg;
                    cr.translate(w / 2, h / 2);
                    cr.rotate(deg * Math.PI / 180);
                } else {
                    cr.translate(i * stepX + opts.thickness / 2, linePivotY);
                }

                for (const rect of rects) {
                    if (effRounded) {
                        this._roundedRectPath(cr, rect.x, rect.y, rect.w, rect.h, Math.min(rect.w, rect.h) / 2);
                    } else {
                        cr.rectangle(rect.x, rect.y, rect.w, rect.h);
                    }
                    cr.fill();
                }
                cr.restore();
            }
        } finally {
            cr.$dispose();
        }
    }

    disable() {
        if (this._pollTimer) {
            GLib.source_remove(this._pollTimer);
            this._pollTimer = 0;
        }
        if (this._quietTimer) {
            GLib.source_remove(this._quietTimer);
            this._quietTimer = 0;
        }
        if (this._smoothTimer) {
            GLib.source_remove(this._smoothTimer);
            this._smoothTimer = 0;
        }
        if (this._repaintId && this._area) {
            this._area.disconnect(this._repaintId);
            this._repaintId = 0;
        }
        if (this._settingsId && this._settings) {
            this._settings.disconnect(this._settingsId);
            this._settingsId = 0;
        }
        if (this._themeWatcher) {
            this._themeWatcher.destroy();
            this._themeWatcher = null;
        }
        if (this._session) {
            this._session.abort();
            this._session = null;
        }
        if (this._cancel) {
            this._cancel.cancel();
            this._cancel = null;
        }
        if (this._mount) {
            this._mount.destroy();
            this._mount = null;
        } else if (this._area) {
            this._area.destroy();
        }
        this._area = null;
        this._opts = null;
        this._geom = null;
        this._targetLevels = [];
        this._levels = [];
        this._sounding = false;
        this._relayUp = false;
        this._failCount = 0;
        this._inFlight = false;
        this._theme = null;
        this._themeService = null;
        this._settings = null;
    }
}
