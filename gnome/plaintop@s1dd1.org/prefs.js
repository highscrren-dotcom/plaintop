// Native Adwaita preferences for the unified Plaintop GNOME Shell extension.
import Adw from 'gi://Adw';
import Gio from 'gi://Gio';
import Gtk from 'gi://Gtk';
import {ExtensionPreferences} from 'resource:///org/gnome/Shell/Extensions/js/extensions/prefs.js';

import * as AdaptiveColors from './shared/adaptive_colors.js';
import * as Palettes from './shared/palettes.js';
import * as Styles from './shared/styles.js';

function comboRow(settings, key, title, items) {
    const model = new Gtk.StringList();
    items.forEach(item => model.append(item.label));
    const row = new Adw.ComboRow({title, model});
    const sync = () => {
        const cur = settings.get_string(key);
        const idx = items.findIndex(item => item.id === cur);
        row.selected = idx >= 0 ? idx : 0;
    };
    sync();
    row.connect('notify::selected', () => {
        const chosen = items[row.selected];
        if (chosen && settings.get_string(key) !== chosen.id) {
            settings.set_string(key, chosen.id);
        }
    });
    const sig = settings.connect(`changed::${key}`, sync);
    row.connect('destroy', () => settings.disconnect(sig));
    return row;
}

function bindEntryRow(settings, key, title) {
    const row = new Adw.EntryRow({title});
    row.text = settings.get_string(key);
    row.connect('notify::text', () => {
        if (settings.get_string(key) !== row.text) {
            settings.set_string(key, row.text);
        }
    });
    const sig = settings.connect(`changed::${key}`, () => {
        const cur = settings.get_string(key);
        if (row.text !== cur) row.text = cur;
    });
    row.connect('destroy', () => settings.disconnect(sig));
    return row;
}

export default class PlaintopPreferences extends ExtensionPreferences {
    fillPreferencesWindow(window) {
        const _ = s => this.gettext(s);
        const settings = this.getSettings();
        window._settings = settings;

        // ── Page 1: Shared Appearance & Color Modes ────────────────────────────────
        const appearancePage = new Adw.PreferencesPage({
            title: _('Appearance'),
            icon_name: 'applications-graphics-symbolic',
        });
        window.add(appearancePage);

        const themeGroup = new Adw.PreferencesGroup({
            title: _('Style, Palette & Color Mode'),
            description: _('Shared visual theme across all active Plaintop widgets.'),
        });
        appearancePage.add(themeGroup);

        themeGroup.add(comboRow(
            settings,
            'design-style',
            _('Design Style'),
            Styles.LIST.map(s => ({id: s.id, label: s.name}))
        ));

        themeGroup.add(comboRow(
            settings,
            'palette',
            _('Color Palette'),
            Palettes.LIST.map(p => ({id: p.id, label: p.title}))
        ));

        themeGroup.add(comboRow(
            settings,
            'color-mode',
            _('Color Mode'),
            AdaptiveColors.MODES.map(m => ({id: m.id, label: m.name}))
        ));

        themeGroup.add(bindEntryRow(settings, 'font-family', _('Font Family')));

        for (const [key, title, lower, upper] of [
            ['font-size', _('Text Size (px)'), 8, 48],
            ['opacity', _('Widget Opacity (%)'), 10, 100],
            ['paper-opacity', _('Backdrop Card Opacity (%)'), 0, 100],
        ]) {
            const row = new Adw.SpinRow({
                title,
                adjustment: new Gtk.Adjustment({lower, upper, step_increment: 1, page_increment: 10}),
            });
            themeGroup.add(row);
            settings.bind(key, row, 'value', Gio.SettingsBindFlags.DEFAULT);
        }

        // ── Page 2: Monitor Widget ─────────────────────────────────────────────────
        const monitorPage = new Adw.PreferencesPage({
            title: _('Monitor'),
            icon_name: 'utilities-system-monitor-symbolic',
        });
        window.add(monitorPage);

        const placeGroup = new Adw.PreferencesGroup({
            title: _('Placement & Cadence'),
            description: _('Offsets are relative to the selected monitor (-1 uses the primary display).'),
        });
        monitorPage.add(placeGroup);

        const enableRow = new Adw.SwitchRow({title: _('Enable Monitor Widget')});
        placeGroup.add(enableRow);
        settings.bind('enable-monitor', enableRow, 'active', Gio.SettingsBindFlags.DEFAULT);

        for (const [key, title, lower, upper] of [
            ['monitor-index', _('Monitor Index (-1 = Primary)'), -1, 16],
            ['offset-x', _('Left Offset (px)'), 0, 10000],
            ['offset-y', _('Top Offset (px)'), 0, 10000],
            ['refresh-seconds', _('Refresh Interval (seconds)'), 1, 60],
            ['process-interval', _('Process Walk Interval (seconds)'), 2, 120],
        ]) {
            const row = new Adw.SpinRow({
                title,
                adjustment: new Gtk.Adjustment({lower, upper, step_increment: 1, page_increment: 5}),
            });
            placeGroup.add(row);
            settings.bind(key, row, 'value', Gio.SettingsBindFlags.DEFAULT);
        }

        const clockRow = new Adw.SwitchRow({title: _('12-Hour Clock (AM/PM)')});
        placeGroup.add(clockRow);
        settings.bind('clock-12h', clockRow, 'active', Gio.SettingsBindFlags.DEFAULT);

        placeGroup.add(bindEntryRow(settings, 'disk-mounts', _('Disk Mounts (comma-separated, e.g. /, /home)')));

        const sectionsGroup = new Adw.PreferencesGroup({title: _('Visible Sections')});
        monitorPage.add(sectionsGroup);

        for (const [key, title] of [
            ['date', _('Date & Clock')],
            ['system', _('Hostname, Distro & Kernel')],
            ['cpu', _('CPU Usage')],
            ['temps', _('Hardware Temperatures (CPU / NVMe)')],
            ['ram', _('Memory (RAM)')],
            ['swap', _('Swap Space')],
            ['load', _('Load Averages')],
            ['disk', _('Disk Mounts')],
            ['disk-io', _('Top Processes by Disk Write I/O')],
            ['net', _('Network Throughput')],
            ['bat', _('Battery Status')],
            ['up', _('Uptime')],
            ['processes', _('Top Processes (CPU / RAM)')],
            ['sparklines', _('Inline Sparklines')],
        ]) {
            const row = new Adw.SwitchRow({title});
            sectionsGroup.add(row);
            settings.bind(`show-${key}`, row, 'active', Gio.SettingsBindFlags.DEFAULT);
        }

        const resetBtn = new Gtk.Button({
            label: _('Restore All Defaults'),
            halign: Gtk.Align.CENTER,
            margin_top: 12,
            margin_bottom: 12,
        });
        resetBtn.connect('clicked', () => {
            for (const key of settings.settings_schema.list_keys()) {
                settings.reset(key);
            }
        });
        sectionsGroup.add(resetBtn);
    }
}
