// MPRIS2 Player widget using native Gio.DBus session signals and optional controls.
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import St from 'gi://St';

import {formatPlayer, pickPlayer} from '../core/player_format.js';
import {
    applyBoxAndLabelTheme,
    attachToDesktopBackground,
    connectThemeSource,
    positionBox,
    resolveWidgetTheme,
} from '../core/ui_helpers.js';

const MPRIS_PREFIX = 'org.mpris.MediaPlayer2.';
const MPRIS_PATH = '/org/mpris/MediaPlayer2';
const MPRIS_ROOT_IFACE = 'org.mpris.MediaPlayer2';
const MPRIS_PLAYER_IFACE = 'org.mpris.MediaPlayer2.Player';

function unpackValue(val) {
    if (!val) return val;
    return typeof val.deepUnpack === 'function' ? val.deepUnpack() : val;
}

function parseMetadata(metaRaw) {
    const meta = unpackValue(metaRaw) || {};
    const getStr = key => {
        const v = unpackValue(meta[key]);
        if (Array.isArray(v)) return v.map(x => String(x || '')).filter(Boolean).join(', ');
        return v ? String(v) : '';
    };
    const lenRaw = unpackValue(meta['mpris:length']);
    const lenUs = Number(lenRaw) || 0;
    return {
        track: getStr('xesam:title'),
        artist: getStr('xesam:artist'),
        album: getStr('xesam:album'),
        lengthSec: lenUs > 0 ? lenUs / 1000000 : 0,
    };
}

export class PlayerWidget {
    constructor(settings, gettextFn, themeService = null) {
        this._settings = settings;
        this._ = gettextFn || (s => s);
        this._themeService = themeService;
        this._cancel = null;
        this._box = null;
        this._label = null;
        this._controlsRow = null;
        this._btnPrev = null;
        this._btnPlay = null;
        this._btnNext = null;

        this._players = new Map();
        this._activeBus = '';
        this._playTimer = 0;
        this._tickCount = 0;
        this._dbusSubs = [];
        this._settingsId = 0;
        this._mount = null;
        this._themeWatcher = null;
        this._theme = null;
    }

    enable() {
        this._cancel = new Gio.Cancellable();
        this._box = new St.BoxLayout({
            style_class: 'plaintop-box',
            vertical: true,
            reactive: false,
            can_focus: false,
        });
        this._label = new St.Label({
            style_class: 'plaintop-monitor',
            reactive: false,
            can_focus: false,
        });
        this._box.add_child(this._label);

        this._controlsRow = new St.BoxLayout({
            style_class: 'plaintop-player-controls',
            vertical: false,
            reactive: false,
        });
        this._btnPrev = this._makeBtn('⏮', () => this._callMethod('Previous'));
        this._btnPlay = this._makeBtn('⏯', () => this._callMethod('PlayPause'));
        this._btnNext = this._makeBtn('⏭', () => this._callMethod('Next'));
        this._controlsRow.add_child(this._btnPrev);
        this._controlsRow.add_child(this._btnPlay);
        this._controlsRow.add_child(this._btnNext);
        this._box.add_child(this._controlsRow);

        this._mount = attachToDesktopBackground(this._box, () => this.reposition());

        this._themeWatcher = connectThemeSource(this._themeService, () => {
            this.applyStyle();
            this._render();
        });
        this._settingsId = this._settings.connect('changed', () => {
            this.applyStyle();
            this._render();
        });

        this._subscribeDbus();
        this._discoverPlayers();
        this.applyStyle();
        this._render();
    }

    _makeBtn(glyph, onClick) {
        const btn = new St.Button({
            label: glyph,
            style_class: 'plaintop-player-btn',
            can_focus: false,
            reactive: true,
        });
        btn.connect('clicked', () => onClick());
        return btn;
    }

    _subscribeDbus() {
        const bus = Gio.DBus.session;
        this._dbusSubs.push(bus.signal_subscribe(
            'org.freedesktop.DBus',
            'org.freedesktop.DBus',
            'NameOwnerChanged',
            '/org/freedesktop/DBus',
            null,
            Gio.DBusSignalFlags.NONE,
            (_conn, _sender, _path, _iface, _signal, params) => {
                const [name, , newOwner] = params.deepUnpack();
                if (!String(name).startsWith(MPRIS_PREFIX)) return;
                if (!newOwner) {
                    this._players.delete(name);
                    this._render();
                } else {
                    this._queryPlayer(name);
                }
            }
        ));

        this._dbusSubs.push(bus.signal_subscribe(
            null,
            'org.freedesktop.DBus.Properties',
            'PropertiesChanged',
            MPRIS_PATH,
            null,
            Gio.DBusSignalFlags.NONE,
            (_conn, sender, _path, _iface, _signal, params) => {
                const [ifaceName, changed] = params.deepUnpack();
                if (ifaceName !== MPRIS_PLAYER_IFACE && ifaceName !== MPRIS_ROOT_IFACE) return;
                // Re-query by bus/owner name safely via targeted lookup or refresh list.
                const owner = sender;
                const entry = this._findByOwner(owner);
                if (entry) {
                    this._applyPropsPatch(entry, ifaceName, changed);
                    this._render();
                } else {
                    this._discoverPlayers();
                }
            }
        ));

        this._dbusSubs.push(bus.signal_subscribe(
            null,
            MPRIS_PLAYER_IFACE,
            'Seeked',
            MPRIS_PATH,
            null,
            Gio.DBusSignalFlags.NONE,
            (_conn, sender, _path, _iface, _signal, params) => {
                const [posUs] = params.deepUnpack();
                const entry = this._findByOwner(sender);
                if (entry) {
                    entry.positionSec = Math.max(0, (Number(posUs) || 0) / 1000000);
                    this._render();
                }
            }
        ));
    }

    _findByOwner(owner) {
        if (!owner) return null;
        if (this._players.has(owner)) return this._players.get(owner);
        for (const p of this._players.values()) {
            if (p.owner === owner || p.busName === owner) return p;
        }
        return null;
    }

    _discoverPlayers() {
        const cancel = this._cancel;
        Gio.DBus.session.call(
            'org.freedesktop.DBus',
            '/org/freedesktop/DBus',
            'org.freedesktop.DBus',
            'ListNames',
            null,
            new GLib.VariantType('(as)'),
            Gio.DBusCallFlags.NONE,
            -1,
            cancel,
            (conn, res) => {
                if (!cancel || cancel !== this._cancel || cancel.is_cancelled()) return;
                try {
                    const [names] = conn.call_finish(res).deepUnpack();
                    const found = new Set(names.filter(n => n.startsWith(MPRIS_PREFIX)));
                    for (const key of Array.from(this._players.keys())) {
                        if (!found.has(key)) this._players.delete(key);
                    }
                    for (const name of found) {
                        this._queryPlayer(name);
                    }
                    if (found.size === 0) this._render();
                } catch (_) {
                    // Cancellable aborted on disable().
                }
            }
        );
    }

    _queryPlayer(busName) {
        const cancel = this._cancel;
        const callGetAll = (iface, cb) => {
            Gio.DBus.session.call(
                busName,
                MPRIS_PATH,
                'org.freedesktop.DBus.Properties',
                'GetAll',
                new GLib.Variant('(s)', [iface]),
                new GLib.VariantType('(a{sv})'),
                Gio.DBusCallFlags.NONE,
                -1,
                cancel,
                (conn, res) => {
                    if (!cancel || cancel !== this._cancel || cancel.is_cancelled()) return;
                    try {
                        const [props] = conn.call_finish(res).deepUnpack();
                        cb(props);
                    } catch (_) {}
                }
            );
        };

        Gio.DBus.session.call(
            'org.freedesktop.DBus',
            '/org/freedesktop/DBus',
            'org.freedesktop.DBus',
            'GetNameOwner',
            new GLib.Variant('(s)', [busName]),
            new GLib.VariantType('(s)'),
            Gio.DBusCallFlags.NONE,
            -1,
            cancel,
            (conn, res) => {
                if (!cancel || cancel !== this._cancel || cancel.is_cancelled()) return;
                let owner = busName;
                try {
                    [owner] = conn.call_finish(res).deepUnpack();
                } catch (_) {}

                const existing = this._players.get(busName) || {
                    busName,
                    owner,
                    identity: busName.slice(MPRIS_PREFIX.length),
                    desktopEntry: '',
                    playbackStatus: 'Stopped',
                    track: '',
                    artist: '',
                    album: '',
                    lengthSec: 0,
                    positionSec: 0,
                    rate: 1,
                    canPrevious: false,
                    canNext: false,
                    canPlay: false,
                    canPause: false,
                };
                existing.owner = owner;
                this._players.set(busName, existing);

                callGetAll(MPRIS_ROOT_IFACE, props => {
                    this._applyPropsPatch(existing, MPRIS_ROOT_IFACE, props);
                    this._render();
                });
                callGetAll(MPRIS_PLAYER_IFACE, props => {
                    this._applyPropsPatch(existing, MPRIS_PLAYER_IFACE, props);
                    this._render();
                });
            }
        );
    }

    _refreshPosition(busName) {
        if (!busName) return;
        const cancel = this._cancel;
        Gio.DBus.session.call(
            busName,
            MPRIS_PATH,
            'org.freedesktop.DBus.Properties',
            'Get',
            new GLib.Variant('(ss)', [MPRIS_PLAYER_IFACE, 'Position']),
            new GLib.VariantType('(v)'),
            Gio.DBusCallFlags.NONE,
            -1,
            cancel,
            (conn, res) => {
                if (!cancel || cancel !== this._cancel || cancel.is_cancelled()) return;
                try {
                    const [v] = conn.call_finish(res).deepUnpack();
                    const p = this._players.get(busName);
                    if (p) {
                        p.positionSec = Math.max(0, (Number(unpackValue(v)) || 0) / 1000000);
                        this._render();
                    }
                } catch (_) {}
            }
        );
    }

    _applyPropsPatch(target, ifaceName, patch) {
        if (!patch) return;
        if (ifaceName === MPRIS_ROOT_IFACE) {
            if ('Identity' in patch) target.identity = String(unpackValue(patch.Identity) || target.identity);
            if ('DesktopEntry' in patch) target.desktopEntry = String(unpackValue(patch.DesktopEntry) || '');
            return;
        }
        if ('PlaybackStatus' in patch) target.playbackStatus = String(unpackValue(patch.PlaybackStatus) || 'Stopped');
        if ('Rate' in patch) target.rate = Number(unpackValue(patch.Rate)) || 1;
        if ('Position' in patch) target.positionSec = Math.max(0, (Number(unpackValue(patch.Position)) || 0) / 1000000);
        if ('CanGoPrevious' in patch) target.canPrevious = Boolean(unpackValue(patch.CanGoPrevious));
        if ('CanGoNext' in patch) target.canNext = Boolean(unpackValue(patch.CanGoNext));
        if ('CanPlay' in patch) target.canPlay = Boolean(unpackValue(patch.CanPlay));
        if ('CanPause' in patch) target.canPause = Boolean(unpackValue(patch.CanPause));
        if ('Metadata' in patch) {
            Object.assign(target, parseMetadata(patch.Metadata));
        }
    }

    _callMethod(methodName) {
        if (!this._activeBus || !this._cancel) return;
        Gio.DBus.session.call(
            this._activeBus,
            MPRIS_PATH,
            MPRIS_PLAYER_IFACE,
            methodName,
            null,
            null,
            Gio.DBusCallFlags.NONE,
            -1,
            this._cancel,
            (conn, res) => {
                try {
                    conn.call_finish(res);
                } catch (_) {}
            }
        );
    }

    applyStyle() {
        if (!this._box || !this._label) return;
        this.reposition();
        this._theme = resolveWidgetTheme(
            this._settings,
            this._themeService || this._themeWatcher,
            'org.s1dd1.plainplayer',
            this._box,
            this._settings.get_int('player-monitor-index')
        );
        applyBoxAndLabelTheme(this._box, this._label, this._settings, this._theme);

        const c = this._theme.colors;
        const size = this._settings.get_int('font-size');
        const safeFamily = (this._settings.get_string('font-family') || 'monospace').replace(/["\\;]/g, '');
        const btnCss = `font-family: "${safeFamily}", monospace; font-size: ${size}px; color: ${c.fg};`;
        const playCss = `font-family: "${safeFamily}", monospace; font-size: ${size}px; color: ${c.accent};`;
        if (this._btnPrev) this._btnPrev.set_style(btnCss);
        if (this._btnPlay) this._btnPlay.set_style(playCss);
        if (this._btnNext) this._btnNext.set_style(btnCss);
    }

    reposition() {
        positionBox(
            this._box,
            this._settings.get_int('player-monitor-index'),
            this._settings.get_int('player-offset-x'),
            this._settings.get_int('player-offset-y'),
            this._settings.get_string('player-anchor')
        );
    }

    _syncPlayTimer(playing) {
        if (playing && !this._playTimer) {
            this._tickCount = 0;
            this._playTimer = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 1, () => {
                const p = this._players.get(this._activeBus);
                if (!p || p.playbackStatus !== 'Playing') {
                    this._playTimer = 0;
                    return GLib.SOURCE_REMOVE;
                }
                p.positionSec = Math.max(0, p.positionSec + (p.rate || 1));
                if (p.lengthSec > 0 && p.positionSec > p.lengthSec) p.positionSec = p.lengthSec;
                this._render();
                if (++this._tickCount % 10 === 0) {
                    this._refreshPosition(this._activeBus);
                }
                return GLib.SOURCE_CONTINUE;
            });
        } else if (!playing && this._playTimer) {
            GLib.source_remove(this._playTimer);
            this._playTimer = 0;
        }
    }

    _render() {
        if (!this._label || !this._box) return;
        const filter = this._settings.get_string('player-filter');
        const chosen = pickPlayer(Array.from(this._players.values()), filter);
        this._activeBus = chosen ? chosen.busName : '';

        const showControls = this._settings.get_boolean('player-show-controls');
        const clickThrough = this._settings.get_boolean('player-click-through');
        const theme = this._theme || resolveWidgetTheme(
            this._settings,
            this._themeService || this._themeWatcher,
            'org.s1dd1.plainplayer',
            this._box,
            this._settings.get_int('player-monitor-index')
        );

        const vm = formatPlayer(chosen, {
            columns: this._settings.get_int('player-columns'),
            playerNameMode: this._settings.get_int('player-name-mode'),
            showAlbum: this._settings.get_boolean('player-show-album'),
            showControls,
            styleSpec: theme.styleSpec,
            colors: theme.colors,
            gettext: this._,
        });

        this._label.clutter_text.set_markup(vm.markup);

        const wantButtons = vm.active && showControls;
        this._controlsRow.visible = wantButtons;
        const interactive = wantButtons && !clickThrough;
        this._box.reactive = interactive;
        this._controlsRow.reactive = interactive;

        if (wantButtons) {
            this._btnPrev.reactive = interactive && vm.canPrevious;
            this._btnPrev.opacity = vm.canPrevious ? 255 : 95;
            const canToggle = vm.playing ? vm.canPause : vm.canPlay;
            this._btnPlay.label = vm.playing ? '⏸' : '▶';
            this._btnPlay.reactive = interactive && canToggle;
            this._btnPlay.opacity = canToggle ? 255 : 95;
            this._btnNext.reactive = interactive && vm.canNext;
            this._btnNext.opacity = vm.canNext ? 255 : 95;
        }

        this._syncPlayTimer(vm.playing);
    }

    disable() {
        if (this._playTimer) {
            GLib.source_remove(this._playTimer);
            this._playTimer = 0;
        }
        for (const id of this._dbusSubs) {
            Gio.DBus.session.signal_unsubscribe(id);
        }
        this._dbusSubs = [];
        if (this._settingsId && this._settings) {
            this._settings.disconnect(this._settingsId);
            this._settingsId = 0;
        }
        if (this._themeWatcher) {
            this._themeWatcher.destroy();
            this._themeWatcher = null;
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
        this._label = null;
        this._controlsRow = null;
        this._btnPrev = null;
        this._btnPlay = null;
        this._btnNext = null;
        this._players.clear();
        this._activeBus = '';
        this._theme = null;
        this._themeService = null;
        this._settings = null;
    }
}
