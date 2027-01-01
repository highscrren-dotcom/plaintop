// Native Adwaita preferences for the unified Plaintop GNOME Shell extension.
import Adw from 'gi://Adw';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Gtk from 'gi://Gtk';
import {ExtensionPreferences} from 'resource:///org/gnome/Shell/Extensions/js/extensions/prefs.js';

import * as AdaptiveColors from './shared/adaptive_colors.js';
import * as Palettes from './shared/palettes.js';
import * as Styles from './shared/styles.js';
import * as Sources from './shared/weather_sources.js';

// Libadwaita parses group/row titles, subtitles, and descriptions as Pango markup by default.
function esc(text) {
    return GLib.markup_escape_text(String(text ?? ''), -1);
}

function comboRow(settings, key, title, items, asInt = false) {
    const model = new Gtk.StringList();
    items.forEach(item => model.append(item.label));
    const row = new Adw.ComboRow({title: esc(title), model});
    const sync = () => {
        const cur = asInt ? settings.get_int(key) : settings.get_string(key);
        const idx = items.findIndex(item => item.id === cur);
        row.selected = idx >= 0 ? idx : 0;
    };
    sync();
    row.connect('notify::selected', () => {
        const chosen = items[row.selected];
        if (!chosen) return;
        const cur = asInt ? settings.get_int(key) : settings.get_string(key);
        if (cur !== chosen.id) {
            if (asInt) settings.set_int(key, chosen.id);
            else settings.set_string(key, chosen.id);
        }
    });
    const sig = settings.connect(`changed::${key}`, sync);
    row.connect('destroy', () => settings.disconnect(sig));
    return row;
}

function bindEntryRow(settings, key, title, secret = false) {
    const row = secret
        ? new Adw.PasswordEntryRow({title: esc(title)})
        : new Adw.EntryRow({title: esc(title)});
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

function addSpinRows(group, settings, specs) {
    for (const [key, title, lower, upper, step = 1, page = 5] of specs) {
        const row = new Adw.SpinRow({
            title: esc(title),
            adjustment: new Gtk.Adjustment({lower, upper, step_increment: step, page_increment: page}),
        });
        group.add(row);
        settings.bind(key, row, 'value', Gio.SettingsBindFlags.DEFAULT);
    }
}

function anchorChoices(_) {
    return [
        {id: 'top-left', label: _('Top-Left')},
        {id: 'top-right', label: _('Top-Right')},
        {id: 'bottom-left', label: _('Bottom-Left')},
        {id: 'bottom-right', label: _('Bottom-Right')},
        {id: 'center', label: _('Center')},
    ];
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
            title: esc(_('Style, Palette & Color Mode')),
            description: esc(_('Shared visual theme across all active Plaintop widgets.')),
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
        const localSampleRow = new Adw.SwitchRow({
            title: esc(_('Sample Wallpaper Behind Each Widget')),
            subtitle: esc(_('Analyze each widget\'s local desktop area instead of one screen-wide palette.')),
        });
        themeGroup.add(localSampleRow);
        settings.bind('adaptive-local', localSampleRow, 'active', Gio.SettingsBindFlags.DEFAULT);
        themeGroup.add(bindEntryRow(settings, 'font-family', _('Font Family')));
        addSpinRows(themeGroup, settings, [
            ['font-size', _('Text Size (px)'), 8, 48, 1, 5],
            ['opacity', _('Widget Opacity (%)'), 10, 100, 1, 10],
            ['paper-opacity', _('Backdrop Card Opacity (%)'), 0, 100, 1, 10],
        ]);

        const resetGroup = new Adw.PreferencesGroup();
        appearancePage.add(resetGroup);
        const resetBtn = new Gtk.Button({
            label: _('Restore All Defaults'),
            halign: Gtk.Align.CENTER,
            margin_top: 6,
            margin_bottom: 6,
        });
        resetBtn.connect('clicked', () => {
            for (const key of settings.settings_schema.list_keys()) {
                settings.reset(key);
            }
        });
        resetGroup.add(resetBtn);

        // ── Page 2: Monitor Widget ─────────────────────────────────────────────────
        const monitorPage = new Adw.PreferencesPage({
            title: _('Monitor'),
            icon_name: 'utilities-system-monitor-symbolic',
        });
        window.add(monitorPage);

        const placeGroup = new Adw.PreferencesGroup({
            title: esc(_('Placement & Cadence')),
            description: esc(_('Anchored inside the monitor work area, clearing the top bar and dock (-1 = primary).')),
        });
        monitorPage.add(placeGroup);

        const enableMonRow = new Adw.SwitchRow({title: esc(_('Enable Monitor Widget'))});
        placeGroup.add(enableMonRow);
        settings.bind('enable-monitor', enableMonRow, 'active', Gio.SettingsBindFlags.DEFAULT);

        placeGroup.add(comboRow(settings, 'anchor', _('Corner / Anchor'), anchorChoices(_)));
        addSpinRows(placeGroup, settings, [
            ['monitor-index', _('Monitor Index (-1 = Primary)'), -1, 16, 1, 1],
            ['offset-x', _('Horizontal Margin (px)'), 0, 10000, 1, 20],
            ['offset-y', _('Vertical Margin (px)'), 0, 10000, 1, 20],
            ['refresh-seconds', _('Refresh Interval (seconds)'), 1, 60, 1, 5],
            ['process-interval', _('Process Walk Interval (seconds)'), 2, 120, 1, 5],
        ]);

        const clockRow = new Adw.SwitchRow({title: esc(_('12-Hour Clock (AM/PM)'))});
        placeGroup.add(clockRow);
        settings.bind('clock-12h', clockRow, 'active', Gio.SettingsBindFlags.DEFAULT);
        placeGroup.add(bindEntryRow(settings, 'disk-mounts', _('Disk Mounts (comma-separated, e.g. /, /home)')));

        const sectionsGroup = new Adw.PreferencesGroup({title: esc(_('Visible Sections'))});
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
            const row = new Adw.SwitchRow({title: esc(title)});
            sectionsGroup.add(row);
            settings.bind(`show-${key}`, row, 'active', Gio.SettingsBindFlags.DEFAULT);
        }

        // ── Page 3: Player Widget ──────────────────────────────────────────────────
        const playerPage = new Adw.PreferencesPage({
            title: _('Player'),
            icon_name: 'multimedia-player-symbolic',
        });
        window.add(playerPage);

        const playerGroup = new Adw.PreferencesGroup({
            title: esc(_('MPRIS2 Player Widget')),
            description: esc(_('Reads active media players over the session D-Bus.')),
        });
        playerPage.add(playerGroup);

        const enablePlayerRow = new Adw.SwitchRow({title: esc(_('Enable Player Widget'))});
        playerGroup.add(enablePlayerRow);
        settings.bind('enable-player', enablePlayerRow, 'active', Gio.SettingsBindFlags.DEFAULT);

        playerGroup.add(comboRow(settings, 'player-anchor', _('Corner / Anchor'), anchorChoices(_)));
        addSpinRows(playerGroup, settings, [
            ['player-monitor-index', _('Monitor Index (-1 = Primary)'), -1, 16, 1, 1],
            ['player-offset-x', _('Horizontal Margin (px)'), 0, 10000, 1, 20],
            ['player-offset-y', _('Vertical Margin (px)'), 0, 10000, 1, 20],
            ['player-columns', _('Width in Characters'), 20, 100, 1, 4],
        ]);

        playerGroup.add(bindEntryRow(settings, 'player-filter', _('Player Filter (empty = auto)')));
        playerGroup.add(comboRow(
            settings,
            'player-name-mode',
            _('Player Name Formatting'),
            [
                {id: 0, label: _('Full Identity')},
                {id: 1, label: _('Strip Browser Vendor Prefix')},
                {id: 2, label: _('Hide Player Name')},
                {id: 3, label: _('Hide Entire Header')},
            ],
            true
        ));

        for (const [key, title] of [
            ['player-show-album', _('Show Album Line')],
            ['player-show-controls', _('Show Playback Controls')],
            ['player-click-through', _('Click-Through (Pass Clicks to Desktop)')],
        ]) {
            const row = new Adw.SwitchRow({title: esc(title)});
            playerGroup.add(row);
            settings.bind(key, row, 'active', Gio.SettingsBindFlags.DEFAULT);
        }

        // ── Page 4: Weather Widget ─────────────────────────────────────────────────
        const weatherPage = new Adw.PreferencesPage({
            title: _('Weather'),
            icon_name: 'weather-clear-symbolic',
        });
        window.add(weatherPage);

        const weatherPlaceGroup = new Adw.PreferencesGroup({
            title: esc(_('Weather Source & Location')),
            description: esc(_('Leave coordinates empty to auto-detect from your local timezone.')),
        });
        weatherPage.add(weatherPlaceGroup);

        const enableWeatherRow = new Adw.SwitchRow({title: esc(_('Enable Weather Widget'))});
        weatherPlaceGroup.add(enableWeatherRow);
        settings.bind('enable-weather', enableWeatherRow, 'active', Gio.SettingsBindFlags.DEFAULT);

        const sourceLabels = {
            'open-meteo': _('Open-Meteo (No API key)'),
            'met-no': _('MET Norway (No API key)'),
            'weatherapi': _('WeatherAPI.com (API key)'),
            'visual-crossing': _('Visual Crossing (API key)'),
        };
        weatherPlaceGroup.add(comboRow(
            settings,
            'weather-source',
            _('Forecast Provider'),
            Sources.ids.map(id => ({id, label: sourceLabels[id] || id}))
        ));
        weatherPlaceGroup.add(bindEntryRow(settings, 'weather-api-key', _('API Key (if required)'), true));
        weatherPlaceGroup.add(bindEntryRow(settings, 'weather-place-name', _('Place Name Label')));
        weatherPlaceGroup.add(bindEntryRow(settings, 'weather-latitude', _('Latitude')));
        weatherPlaceGroup.add(bindEntryRow(settings, 'weather-longitude', _('Longitude')));

        const weatherOptGroup = new Adw.PreferencesGroup({title: esc(_('Layout & Units'))});
        weatherPage.add(weatherOptGroup);

        weatherOptGroup.add(comboRow(
            settings,
            'weather-units',
            _('Units'),
            [
                {id: 0, label: _('Automatic by Locale')},
                {id: 1, label: _('Metric (°C, km/h)')},
                {id: 2, label: _('Metric (°C, m/s)')},
                {id: 3, label: _('Imperial (°F, mph)')},
            ],
            true
        ));
        weatherOptGroup.add(comboRow(settings, 'weather-anchor', _('Corner / Anchor'), anchorChoices(_)));
        addSpinRows(weatherOptGroup, settings, [
            ['weather-monitor-index', _('Monitor Index (-1 = Primary)'), -1, 16, 1, 1],
            ['weather-offset-x', _('Horizontal Margin (px)'), 0, 10000, 1, 20],
            ['weather-offset-y', _('Vertical Margin (px)'), 0, 10000, 1, 20],
            ['weather-days', _('Forecast Days'), 1, 7, 1, 1],
            ['weather-columns', _('Width in Characters'), 24, 100, 1, 4],
        ]);
        for (const [key, title] of [
            ['weather-show-icon', _('Show ASCII Weather Icon')],
            ['weather-attribution', _('Show Provider Attribution')],
        ]) {
            const row = new Adw.SwitchRow({title: esc(title)});
            weatherOptGroup.add(row);
            settings.bind(key, row, 'active', Gio.SettingsBindFlags.DEFAULT);
        }

        // ── Page 5: Spectrum Widget ────────────────────────────────────────────────
        const spectrumPage = new Adw.PreferencesPage({
            title: _('Spectrum'),
            icon_name: 'audio-x-generic-symbolic',
        });
        window.add(spectrumPage);

        const specGroup = new Adw.PreferencesGroup({
            title: esc(_('Audio Visualizer')),
            description: esc(_('Reads live FFT bands from spectrum/relay.py over local HTTP.')),
        });
        spectrumPage.add(specGroup);

        const enableSpectrumRow = new Adw.SwitchRow({title: esc(_('Enable Spectrum Widget'))});
        specGroup.add(enableSpectrumRow);
        settings.bind('enable-spectrum', enableSpectrumRow, 'active', Gio.SettingsBindFlags.DEFAULT);

        specGroup.add(comboRow(
            settings,
            'spectrum-layout',
            _('Layout'),
            [
                {id: 0, label: _('Ring / Arc')},
                {id: 1, label: _('Horizontal Line')},
            ],
            true
        ));
        specGroup.add(comboRow(
            settings,
            'spectrum-element',
            _('Bar Style'),
            [
                {id: 0, label: _('Solid Bar')},
                {id: 1, label: _('Segmented Blocks')},
            ],
            true
        ));
        specGroup.add(comboRow(
            settings,
            'spectrum-growth',
            _('Growth Direction'),
            [
                {id: 0, label: _('Outward / Up')},
                {id: 1, label: _('Inward / Down')},
                {id: 2, label: _('Both Ways (Centered)')},
            ],
            true
        ));

        specGroup.add(comboRow(settings, 'spectrum-anchor', _('Corner / Anchor'), anchorChoices(_)));
        addSpinRows(specGroup, settings, [
            ['spectrum-monitor-index', _('Monitor Index (-1 = Primary)'), -1, 16, 1, 1],
            ['spectrum-offset-x', _('Horizontal Margin (px)'), 0, 10000, 1, 20],
            ['spectrum-offset-y', _('Vertical Margin (px)'), 0, 10000, 1, 20],
            ['spectrum-relay-port', _('Relay HTTP Port'), 1024, 65535, 1, 10],
            ['spectrum-bars', _('Bar Count'), 8, 256, 2, 16],
            ['spectrum-radius', _('Ring Radius (px)'), 40, 900, 5, 25],
            ['spectrum-span', _('Arc Span (degrees)'), 30, 360, 5, 30],
            ['spectrum-start-angle', _('Start Angle (degrees)'), -360, 360, 5, 30],
            ['spectrum-thickness', _('Bar Thickness (px)'), 1, 32, 1, 2],
            ['spectrum-spacing', _('Line Bar Spacing (px)'), 0, 24, 1, 2],
            ['spectrum-min-length', _('Minimum Length (px)'), 0, 80, 1, 5],
            ['spectrum-max-length', _('Maximum Length (px)'), 16, 500, 5, 20],
            ['spectrum-block-size', _('Segment Block Size (px)'), 2, 32, 1, 2],
            ['spectrum-block-gap', _('Segment Block Gap (px)'), 1, 20, 1, 2],
            ['spectrum-data-rate', _('Active Poll Rate (Hz)'), 5, 60, 1, 5],
            ['spectrum-idle-rate', _('Idle Poll Rate (Hz)'), 1, 15, 1, 2],
            ['spectrum-smooth-ms', _('Smoothing Time Constant (ms)'), 0, 400, 5, 25],
        ]);

        for (const [key, title] of [
            ['spectrum-rounded', _('Rounded Bar Caps')],
            ['spectrum-guide', _('Show Guide Ring / Baseline')],
            ['spectrum-mono', _('Fold Stereo Channels to Mono')],
            ['spectrum-mirror', _('Mirror Frequency Spectrum')],
            ['spectrum-reverse', _('Reverse Band Order')],
            ['spectrum-hide-when-quiet', _('Hide When Silent')],
        ]) {
            const row = new Adw.SwitchRow({title: esc(title)});
            specGroup.add(row);
            settings.bind(key, row, 'active', Gio.SettingsBindFlags.DEFAULT);
        }

        // ── Page 6: Calendar Widget ────────────────────────────────────────────────
        const calendarPage = new Adw.PreferencesPage({
            title: _('Calendar'),
            icon_name: 'x-office-calendar-symbolic',
        });
        window.add(calendarPage);

        const calPlaceGroup = new Adw.PreferencesGroup({
            title: esc(_('Calendar Grid & Notes')),
            description: esc(_('Uses bundled tools/notes.py for local .ics notes and CalDAV/Google sync.')),
        });
        calendarPage.add(calPlaceGroup);

        const enableCalendarRow = new Adw.SwitchRow({title: esc(_('Enable Calendar Widget'))});
        calPlaceGroup.add(enableCalendarRow);
        settings.bind('enable-calendar', enableCalendarRow, 'active', Gio.SettingsBindFlags.DEFAULT);

        calPlaceGroup.add(comboRow(settings, 'calendar-anchor', _('Corner / Anchor'), anchorChoices(_)));
        addSpinRows(calPlaceGroup, settings, [
            ['calendar-monitor-index', _('Monitor Index (-1 = Primary)'), -1, 16, 1, 1],
            ['calendar-offset-x', _('Horizontal Margin (px)'), 0, 10000, 1, 20],
            ['calendar-offset-y', _('Vertical Margin (px)'), 0, 10000, 1, 20],
            ['calendar-months', _('Months Shown'), 1, 3, 1, 1],
            ['calendar-cell-width', _('Cell Width (characters)'), 4, 6, 1, 1],
        ]);

        calPlaceGroup.add(comboRow(
            settings,
            'calendar-first-day',
            _('First Day of Week'),
            [
                {id: 0, label: _('Automatic by Locale')},
                {id: 1, label: _('Monday')},
                {id: 7, label: _('Sunday')},
                {id: 6, label: _('Saturday')},
            ],
            true
        ));

        for (const [key, title] of [
            ['calendar-week-numbers', _('Show ISO Week Numbers')],
            ['calendar-fill-days', _('Fill Adjacent Month Days')],
            ['calendar-weekend-accent', _('Highlight Weekends')],
        ]) {
            const row = new Adw.SwitchRow({title: esc(title)});
            calPlaceGroup.add(row);
            settings.bind(key, row, 'active', Gio.SettingsBindFlags.DEFAULT);
        }

        const calNotesGroup = new Adw.PreferencesGroup({title: esc(_('Notes & Synchronization'))});
        calendarPage.add(calNotesGroup);

        const enableNotesRow = new Adw.SwitchRow({title: esc(_('Enable Notes Integration'))});
        calNotesGroup.add(enableNotesRow);
        settings.bind('calendar-notes-enabled', enableNotesRow, 'active', Gio.SettingsBindFlags.DEFAULT);

        calNotesGroup.add(bindEntryRow(settings, 'calendar-note-account', _('Note Account ID')));
        addSpinRows(calNotesGroup, settings, [
            ['calendar-sync-minutes', _('Sync Interval (minutes)'), 1, 120, 1, 5],
            ['calendar-upcoming', _('Upcoming Lines'), 0, 10, 1, 1],
        ]);
        const calClickThroughRow = new Adw.SwitchRow({title: esc(_('Click-Through (Hide Quick Note Bar)'))});
        calNotesGroup.add(calClickThroughRow);
        settings.bind('calendar-click-through', calClickThroughRow, 'active', Gio.SettingsBindFlags.DEFAULT);
    }
}
