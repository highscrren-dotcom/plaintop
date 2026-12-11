// Calendar widget backed asynchronously by bundled tools/notes.py via Gio.Subprocess.
import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import St from 'gi://St';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';

import {
    buildNotesSyncArgs,
    buildNotesWriteArgs,
    dayKey,
    formatCalendar,
} from '../core/calendar_format.js';
import {
    applyBoxAndLabelTheme,
    connectThemeSource,
    positionBox,
    resolveWidgetTheme,
} from '../core/ui_helpers.js';

export class CalendarWidget {
    constructor(settings, gettextFn, extPath = '', themeService = null) {
        this._settings = settings;
        this._ = gettextFn || (s => s);
        this._themeService = themeService;
        this._notesScript = extPath ? GLib.build_filenamev([extPath, 'tools', 'notes.py']) : '';

        this._cancel = null;
        this._box = null;
        this._label = null;
        this._bar = null;
        this._btnAdd = null;
        this._btnSync = null;
        this._entry = null;

        this._tickTimer = 0;
        this._killTimer = 0;
        this._settingsId = 0;
        this._monitorsId = 0;
        this._themeWatcher = null;
        this._theme = null;

        this._locale = '';
        this._todayKey = dayKey(new Date());
        this._lastSyncMin = 0;
        this._notesDoc = {days: {}, upcoming: [], accounts: []};
        this._activeProc = null;
        this._inFlight = false;
    }

    enable() {
        this._cancel = new Gio.Cancellable();
        const langs = GLib.get_language_names();
        this._locale = (langs && langs[0] && langs[0] !== 'C') ? langs[0].replace(/_/g, '-').split('.')[0] : '';
        this._todayKey = dayKey(new Date());
        this._lastSyncMin = 0;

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

        this._bar = new St.BoxLayout({
            style_class: 'plaintop-calendar-bar',
            vertical: false,
            reactive: false,
        });
        this._btnAdd = new St.Button({
            label: `+ ${this._('Note')}`,
            style_class: 'plaintop-calendar-btn',
            can_focus: false,
            reactive: true,
        });
        this._btnAdd.connect('clicked', () => this._toggleEntry());
        this._btnSync = new St.Button({
            label: '↻',
            style_class: 'plaintop-calendar-btn',
            can_focus: false,
            reactive: true,
        });
        this._btnSync.connect('clicked', () => this._syncNotes(true));
        this._bar.add_child(this._btnAdd);
        this._bar.add_child(this._btnSync);
        this._box.add_child(this._bar);

        this._entry = new St.Entry({
            style_class: 'plaintop-calendar-entry',
            hint_text: this._('Note for today (e.g. 14:30 Standup)…'),
            can_focus: true,
            visible: false,
        });
        this._entry.clutter_text.connect('activate', () => this._submitEntry());
        this._entry.connect('key-press-event', (_actor, event) => {
            if (event.get_key_symbol() === Clutter.KEY_Escape) {
                this._entry.visible = false;
                this._entry.set_text('');
                return Clutter.EVENT_STOP;
            }
            return Clutter.EVENT_PROPAGATE;
        });
        this._box.add_child(this._entry);

        Main.layoutManager._backgroundGroup.add_child(this._box);

        this._monitorsId = Main.layoutManager.connect('monitors-changed', () => this.reposition());
        this._themeWatcher = connectThemeSource(this._themeService, () => {
            this.applyStyle();
            this._render();
        });

        this._settingsId = this._settings.connect('changed', (_s, key) => {
            this.applyStyle();
            if (['calendar-notes-enabled', 'calendar-sync-minutes', 'calendar-upcoming'].includes(key)) {
                this._syncNotes(false);
            }
            this._render();
        });

        this._tickTimer = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 60, () => {
            const nowKey = dayKey(new Date());
            const minNow = Math.floor(GLib.get_monotonic_time() / 60000000);
            const syncMin = Math.max(1, this._settings.get_int('calendar-sync-minutes'));
            let needRender = false;
            if (nowKey !== this._todayKey) {
                this._todayKey = nowKey;
                needRender = true;
                this._syncNotes(false);
            } else if ((minNow - this._lastSyncMin) >= syncMin) {
                this._syncNotes(false);
            }
            if (needRender) this._render();
            return GLib.SOURCE_CONTINUE;
        });

        this.applyStyle();
        this._render();
        this._syncNotes(false);
    }

    _toggleEntry() {
        if (!this._entry) return;
        this._entry.visible = !this._entry.visible;
        if (this._entry.visible) {
            this._entry.grab_key_focus();
        } else {
            this._entry.set_text('');
        }
    }

    _submitEntry() {
        if (!this._entry) return;
        const text = this._entry.get_text().trim();
        this._entry.set_text('');
        this._entry.visible = false;
        if (!text) return;

        const args = buildNotesWriteArgs({
            account: this._settings.get_string('calendar-note-account'),
            dateKey: dayKey(new Date()),
            text,
            uid: 'new',
            upcoming: this._settings.get_int('calendar-upcoming'),
        });
        this._runNotes(args);
    }

    _syncNotes(force = false) {
        if (!this._settings.get_boolean('calendar-notes-enabled')) return;
        this._lastSyncMin = Math.floor(GLib.get_monotonic_time() / 60000000);
        const args = buildNotesSyncArgs({
            syncMinutes: this._settings.get_int('calendar-sync-minutes'),
            upcoming: this._settings.get_int('calendar-upcoming'),
            force,
        });
        this._runNotes(args);
    }

    _runNotes(argv) {
        const cancel = this._cancel;
        if (!cancel || cancel.is_cancelled() || !this._notesScript || this._inFlight) return;
        this._inFlight = true;

        try {
            const proc = Gio.Subprocess.new(
                ['python3', this._notesScript, ...argv],
                Gio.SubprocessFlags.STDOUT_PIPE | Gio.SubprocessFlags.STDERR_PIPE
            );
            this._activeProc = proc;

            if (this._killTimer) {
                GLib.source_remove(this._killTimer);
                this._killTimer = 0;
            }
            this._killTimer = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 25, () => {
                this._killTimer = 0;
                if (this._activeProc === proc) {
                    try {
                        proc.force_exit();
                    } catch (_) {}
                }
                return GLib.SOURCE_REMOVE;
            });

            proc.communicate_utf8_async(null, cancel, (p, res) => {
                if (this._killTimer) {
                    GLib.source_remove(this._killTimer);
                    this._killTimer = 0;
                }
                if (this._activeProc === p) this._activeProc = null;
                this._inFlight = false;
                if (!cancel || cancel !== this._cancel || cancel.is_cancelled()) return;

                try {
                    const [ok, stdout] = p.communicate_utf8_finish(res);
                    if (ok && p.get_successful() && stdout) {
                        const doc = JSON.parse(stdout);
                        if (doc && doc.days) {
                            this._notesDoc = doc;
                            this._render();
                        }
                    }
                } catch (_) {}
            });
        } catch (error) {
            this._activeProc = null;
            this._inFlight = false;
            if (cancel && !cancel.is_cancelled()) {
                console.error(`plaintop calendar notes.py: ${error.message}`);
            }
        }
    }

    applyStyle() {
        if (!this._box || !this._label) return;
        this.reposition();
        this._theme = resolveWidgetTheme(
            this._settings,
            this._themeService || this._themeWatcher,
            'org.s1dd1.plaincalendar',
            this._box,
            this._settings.get_int('calendar-monitor-index')
        );
        applyBoxAndLabelTheme(this._box, this._label, this._settings, this._theme);

        const c = this._theme.colors;
        const size = this._settings.get_int('font-size');
        const safeFamily = (this._settings.get_string('font-family') || 'monospace').replace(/["\\;]/g, '');
        const btnCss = `font-family: "${safeFamily}", monospace; font-size: ${Math.max(10, size - 1)}px; color: ${c.dim};`;
        const entryCss = `font-family: "${safeFamily}", monospace; font-size: ${Math.max(10, size - 1)}px; color: ${c.fg};`;
        if (this._btnAdd) this._btnAdd.set_style(btnCss);
        if (this._btnSync) this._btnSync.set_style(btnCss);
        if (this._entry) this._entry.set_style(entryCss);
    }

    reposition() {
        positionBox(
            this._box,
            this._settings.get_int('calendar-monitor-index'),
            this._settings.get_int('calendar-offset-x'),
            this._settings.get_int('calendar-offset-y')
        );
    }

    _render() {
        if (!this._label || !this._box) return;
        const notesOn = this._settings.get_boolean('calendar-notes-enabled');
        const clickThrough = this._settings.get_boolean('calendar-click-through');
        const interactive = notesOn && !clickThrough;
        const theme = this._theme || resolveWidgetTheme(
            this._settings,
            this._themeService || this._themeWatcher,
            'org.s1dd1.plaincalendar',
            this._box,
            this._settings.get_int('calendar-monitor-index')
        );

        const vm = formatCalendar(new Date(), this._notesDoc, {
            months: this._settings.get_int('calendar-months'),
            cellWidth: this._settings.get_int('calendar-cell-width'),
            weekNumbers: this._settings.get_boolean('calendar-week-numbers'),
            firstDay: this._settings.get_int('calendar-first-day'),
            fillDays: this._settings.get_boolean('calendar-fill-days'),
            weekendAccent: this._settings.get_boolean('calendar-weekend-accent'),
            notesOn,
            upcoming: this._settings.get_int('calendar-upcoming'),
            locale: this._locale || undefined,
            styleSpec: theme.styleSpec,
            colors: theme.colors,
        });

        this._label.clutter_text.set_markup(vm.markup);
        if (this._bar) this._bar.visible = interactive;
        if (!interactive && this._entry) this._entry.visible = false;
        this._box.reactive = interactive;
        if (this._bar) this._bar.reactive = interactive;
    }

    disable() {
        if (this._tickTimer) {
            GLib.source_remove(this._tickTimer);
            this._tickTimer = 0;
        }
        if (this._killTimer) {
            GLib.source_remove(this._killTimer);
            this._killTimer = 0;
        }
        if (this._settingsId && this._settings) {
            this._settings.disconnect(this._settingsId);
            this._settingsId = 0;
        }
        if (this._themeWatcher) {
            this._themeWatcher.destroy();
            this._themeWatcher = null;
        }
        if (this._monitorsId) {
            Main.layoutManager.disconnect(this._monitorsId);
            this._monitorsId = 0;
        }
        if (this._cancel) {
            this._cancel.cancel();
            this._cancel = null;
        }
        if (this._activeProc) {
            try {
                this._activeProc.force_exit();
            } catch (_) {}
            this._activeProc = null;
        }
        if (this._box) {
            this._box.destroy();
            this._box = null;
        }
        this._label = null;
        this._bar = null;
        this._btnAdd = null;
        this._btnSync = null;
        this._entry = null;
        this._notesDoc = {days: {}, upcoming: [], accounts: []};
        this._inFlight = false;
        this._theme = null;
    }
}
