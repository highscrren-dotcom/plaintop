// Weather widget powered by shared/weather_sources.js, shared/weather_icons.js, and Soup 3.
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Soup from 'gi://Soup';
import St from 'gi://St';

import {
    applyBoxAndLabelTheme,
    attachToDesktopBackground,
    connectThemeSource,
    positionBox,
    resolveWidgetTheme,
} from '../core/ui_helpers.js';
import {formatWeather} from '../core/weather_format.js';
import * as Sources from '../shared/weather_sources.js';

const GEOCODER_URL = 'https://geocoding-api.open-meteo.com/v1/search';

export class WeatherWidget {
    constructor(settings, gettextFn, themeService = null) {
        this._settings = settings;
        this._ = gettextFn || (s => s);
        this._themeService = themeService;
        this._cancel = null;
        this._session = null;
        this._box = null;
        this._iconLabel = null;
        this._textLabel = null;
        this._refreshTimer = 0;
        this._debounceTimer = 0;
        this._settingsId = 0;
        this._mount = null;
        this._themeWatcher = null;
        this._theme = null;

        this._weather = null;
        this._guess = null;
        this._guessDone = false;
        this._lastBody = null;
        this._lastModified = '';
        this._expiresAtMs = 0;
        this._offline = false;
        this._badKey = false;
        this._failures = 0;
        this._locale = '';
    }

    enable() {
        this._cancel = new Gio.Cancellable();
        this._session = new Soup.Session({timeout: 15});
        const langs = GLib.get_language_names();
        this._locale = (langs && langs[0] && langs[0] !== 'C') ? langs[0].replace(/_/g, '-').split('.')[0] : '';

        this._box = new St.BoxLayout({
            style_class: 'plaintop-box',
            vertical: false,
            reactive: false,
            can_focus: false,
        });
        this._iconLabel = new St.Label({
            style_class: 'plaintop-weather-icon',
            reactive: false,
            can_focus: false,
        });
        this._textLabel = new St.Label({
            style_class: 'plaintop-monitor',
            reactive: false,
            can_focus: false,
        });
        this._box.add_child(this._iconLabel);
        this._box.add_child(this._textLabel);
        this._mount = attachToDesktopBackground(this._box, () => this.reposition());

        this._themeWatcher = connectThemeSource(this._themeService, () => {
            this.applyStyle();
            this._render();
        });

        this._settingsId = this._settings.connect('changed', (_s, key) => {
            this.applyStyle();
            if (['weather-source', 'weather-api-key', 'weather-latitude', 'weather-longitude'].includes(key)) {
                this._resetState();
                this._scheduleRefetchSoon();
            } else if (key === 'weather-days') {
                const days = this._settings.get_int('weather-days');
                if (!this._weather || days > (this._weather.daily?.length || 0)) {
                    this._scheduleRefetchSoon();
                }
            }
            this._render();
        });

        this.applyStyle();
        this._render();
        this._fetch();
    }

    _resetState() {
        if (this._session) this._session.abort();
        this._weather = null;
        this._lastBody = null;
        this._lastModified = '';
        this._expiresAtMs = 0;
        this._offline = false;
        this._badKey = false;
        this._failures = 0;
    }

    _scheduleRefetchSoon() {
        if (this._debounceTimer) GLib.source_remove(this._debounceTimer);
        this._debounceTimer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 400, () => {
            this._debounceTimer = 0;
            this._fetch();
            return GLib.SOURCE_REMOVE;
        });
    }

    _coords() {
        const lat = parseFloat(this._settings.get_string('weather-latitude').trim());
        const lon = parseFloat(this._settings.get_string('weather-longitude').trim());
        if (Number.isFinite(lat) && Number.isFinite(lon)) {
            const p = this._settings.get_string('weather-place-name').trim();
            return {lat, lon, place: p || `${lat.toFixed(2)}, ${lon.toFixed(2)}`, guessed: false};
        }
        if (this._guess) {
            return {lat: this._guess.lat, lon: this._guess.lon, place: this._guess.name, guessed: true};
        }
        return null;
    }

    _httpGet(url, headers = {}) {
        return new Promise((resolve, reject) => {
            const cancel = this._cancel;
            if (!this._session || !cancel || cancel.is_cancelled()) {
                reject(new Error('cancelled'));
                return;
            }
            const msg = Soup.Message.new('GET', url);
            if (!msg) {
                reject(new Error('invalid url'));
                return;
            }
            for (const [k, v] of Object.entries(headers)) {
                if (k.toLowerCase() === 'user-agent') {
                    this._session.user_agent = String(v);
                } else {
                    msg.get_request_headers().append(k, String(v));
                }
            }
            this._session.send_and_read_async(msg, GLib.PRIORITY_DEFAULT, cancel, (sess, res) => {
                if (!cancel || cancel !== this._cancel || cancel.is_cancelled()) {
                    reject(new Error('cancelled'));
                    return;
                }
                try {
                    const bytes = sess.send_and_read_finish(res);
                    const status = msg.get_status();
                    const text = bytes ? new TextDecoder().decode(bytes.toArray()) : '';
                    const respHeaders = msg.get_response_headers();
                    resolve({
                        status,
                        text,
                        expires: respHeaders.get_one('Expires') || '',
                        lastModified: respHeaders.get_one('Last-Modified') || '',
                        date: respHeaders.get_one('Date') || '',
                    });
                } catch (error) {
                    reject(error);
                }
            });
        });
    }

    async _guessLocation() {
        this._guessDone = true;
        try {
            const tz = GLib.TimeZone.new_local().get_identifier() || '';
            const parts = tz.split('/');
            if (parts.length < 2 || parts[0] === 'Etc') return;
            const city = parts[parts.length - 1].replace(/_/g, ' ');
            const res = await this._httpGet(
                `${GEOCODER_URL}?name=${encodeURIComponent(city)}&count=1&format=json`,
                {'User-Agent': 'plaintop-gnome/1.0 (+https://github.com/highscrren-dotcom/plaintop)'}
            );
            if (res.status !== 200) return;
            const doc = JSON.parse(res.text);
            const first = doc?.results?.[0];
            if (first && Number.isFinite(Number(first.latitude)) && Number.isFinite(Number(first.longitude))) {
                this._guess = {
                    lat: Number(first.latitude),
                    lon: Number(first.longitude),
                    name: String(first.name || city),
                };
            }
        } catch (_) {}
    }

    async _fetch() {
        const cancel = this._cancel;
        if (!cancel || cancel.is_cancelled()) return;

        let loc = this._coords();
        if (!loc && !this._guessDone) {
            await this._guessLocation();
            if (!cancel || cancel !== this._cancel || cancel.is_cancelled()) return;
            loc = this._coords();
        }
        if (!loc) {
            this._render();
            return;
        }

        const srcId = this._settings.get_string('weather-source');
        const src = Sources.get(srcId);
        const key = this._settings.get_string('weather-api-key').trim();
        if (src.needsKey && !key) {
            this._render();
            return;
        }

        const days = Math.max(1, Math.min(src.maxDays, this._settings.get_int('weather-days')));
        const tzLocal = GLib.TimeZone.new_local();
        const iv = tzLocal.find_interval(GLib.TimeType.UNIVERSAL, Math.floor(Date.now() / 1000));
        const utcOffsetMin = Math.round(tzLocal.get_offset(iv >= 0 ? iv : 0) / 60);
        const reqSpec = src.build(loc.lat, loc.lon, days, key, {utcOffsetMin});
        const hdrs = {...(reqSpec.headers || {})};
        if (src.id === 'met-no' && this._lastModified && this._lastBody) {
            hdrs['If-Modified-Since'] = this._lastModified;
        }

        try {
            const resp = await this._httpGet(reqSpec.url, hdrs);
            if (!cancel || cancel !== this._cancel || cancel.is_cancelled()) return;

            if (resp.status === 304 && this._lastBody) {
                const parsed = src.parse(this._lastBody, days, {utcOffsetMin});
                if (Sources.valid(parsed)) {
                    this._weather = parsed;
                    this._offline = false;
                    this._badKey = false;
                    this._failures = 0;
                    this._updateExpires(resp);
                    this._scheduleNext(src.refreshMin);
                    this._render();
                    return;
                }
            }

            if (resp.status === 401 || resp.status === 403) {
                this._badKey = true;
                this._failures++;
                this._scheduleNext(src.refreshMin);
                this._render();
                return;
            }

            if (resp.status === 200) {
                const doc = JSON.parse(resp.text);
                const parsed = src.parse(doc, days, {utcOffsetMin});
                if (Sources.valid(parsed)) {
                    this._weather = parsed;
                    this._lastBody = doc;
                    if (resp.lastModified) this._lastModified = resp.lastModified;
                    this._offline = false;
                    this._badKey = false;
                    this._failures = 0;
                    this._updateExpires(resp);
                    this._scheduleNext(src.refreshMin);
                    this._render();
                    return;
                }
            }

            this._offline = true;
            this._failures++;
        } catch (_) {
            if (!cancel || cancel !== this._cancel || cancel.is_cancelled()) return;
            this._offline = true;
            this._failures++;
        }

        this._scheduleNext(src.refreshMin);
        this._render();
    }

    _updateExpires(resp) {
        this._expiresAtMs = 0;
        const expMs = Date.parse(resp.expires || '');
        if (!Number.isFinite(expMs)) return;
        const srvMs = Date.parse(resp.date || '');
        const delta = expMs - (Number.isFinite(srvMs) ? srvMs : Date.now());
        if (delta > 0) this._expiresAtMs = Date.now() + delta;
    }

    _scheduleNext(usualMin) {
        if (this._refreshTimer) {
            GLib.source_remove(this._refreshTimer);
            this._refreshTimer = 0;
        }
        const backoff = [1, 2, 4, 8, usualMin];
        const minWait = this._failures === 0
            ? usualMin
            : backoff[Math.min(this._failures, backoff.length) - 1];
        let secWait = Math.max(60, minWait * 60);
        if (this._failures === 0 && this._expiresAtMs > Date.now()) {
            const expSec = Math.round((this._expiresAtMs - Date.now()) / 1000) + 5;
            if (expSec > secWait) secWait = Math.min(expSec, 3600);
        }
        this._refreshTimer = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, secWait, () => {
            this._refreshTimer = 0;
            this._fetch();
            return GLib.SOURCE_REMOVE;
        });
    }

    applyStyle() {
        if (!this._box || !this._textLabel || !this._iconLabel) return;
        this.reposition();
        this._theme = resolveWidgetTheme(
            this._settings,
            this._themeService || this._themeWatcher,
            'org.s1dd1.plainweather',
            this._box,
            this._settings.get_int('weather-monitor-index')
        );
        applyBoxAndLabelTheme(this._box, this._textLabel, this._settings, this._theme);

        const iconSize = Math.max(4, Math.round(this._settings.get_int('font-size') * 0.36));
        const safeFamily = (this._settings.get_string('font-family') || 'monospace').replace(/["\\;]/g, '');
        this._iconLabel.set_style(
            `font-family: "${safeFamily}", monospace; font-size: ${iconSize}px; ` +
            `color: ${this._theme.colors.dim}; line-height: 1.0;`
        );
    }

    reposition() {
        positionBox(
            this._box,
            this._settings.get_int('weather-monitor-index'),
            this._settings.get_int('weather-offset-x'),
            this._settings.get_int('weather-offset-y'),
            this._settings.get_string('weather-anchor')
        );
    }

    _resolveUnitMode() {
        const u = this._settings.get_int('weather-units');
        if (u > 0) return u;
        return this._locale.startsWith('en-US') ? 3 : 1;
    }

    _render() {
        if (!this._textLabel || !this._iconLabel) return;
        const srcId = this._settings.get_string('weather-source');
        const src = Sources.get(srcId);
        const key = this._settings.get_string('weather-api-key').trim();
        const loc = this._coords();
        const theme = this._theme || resolveWidgetTheme(
            this._settings,
            this._themeService || this._themeWatcher,
            'org.s1dd1.plainweather',
            this._box,
            this._settings.get_int('weather-monitor-index')
        );

        const vm = formatWeather(this._weather, {
            columns: this._settings.get_int('weather-columns'),
            unitMode: this._resolveUnitMode(),
            days: this._settings.get_int('weather-days'),
            showIcon: this._settings.get_boolean('weather-show-icon'),
            showAttribution: this._settings.get_boolean('weather-attribution'),
            sourceId: src.id,
            place: loc ? loc.place : '',
            guessed: loc ? loc.guessed : false,
            missingLocation: !loc && this._guessDone,
            missingKey: src.needsKey && !key,
            offline: this._offline,
            badKey: this._badKey,
            locale: this._locale || undefined,
            styleSpec: theme.styleSpec,
            colors: theme.colors,
            gettext: this._,
        });

        this._textLabel.clutter_text.set_markup(vm.textMarkup);
        this._iconLabel.visible = vm.iconText.length > 0;
        if (this._iconLabel.visible) {
            this._iconLabel.text = vm.iconText;
        }
    }

    disable() {
        if (this._refreshTimer) {
            GLib.source_remove(this._refreshTimer);
            this._refreshTimer = 0;
        }
        if (this._debounceTimer) {
            GLib.source_remove(this._debounceTimer);
            this._debounceTimer = 0;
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
        } else if (this._box) {
            this._box.destroy();
        }
        this._box = null;
        this._iconLabel = null;
        this._textLabel = null;
        this._weather = null;
        this._lastBody = null;
        this._theme = null;
        this._themeService = null;
        this._settings = null;
    }
}
