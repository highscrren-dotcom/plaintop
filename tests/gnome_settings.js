import Gio from 'gi://Gio';
import GLib from 'gi://GLib';

import * as AdaptiveColors from '../gnome/plaintop@s1dd1.org/shared/adaptive_colors.js';
import {BLOCKS} from '../gnome/plaintop@s1dd1.org/shared/blocks.js';
import * as Palettes from '../gnome/plaintop@s1dd1.org/shared/palettes.js';
import * as Styles from '../gnome/plaintop@s1dd1.org/shared/styles.js';
import * as Icons from '../gnome/plaintop@s1dd1.org/shared/weather_icons.js';
import * as Sources from '../gnome/plaintop@s1dd1.org/shared/weather_sources.js';

function check(value, message) {
    if (!value) throw new Error(message);
}

const schemaDir = GLib.build_filenamev([GLib.get_current_dir(), 'gnome/plaintop@s1dd1.org/schemas']);
const source = Gio.SettingsSchemaSource.new_from_directory(
    schemaDir,
    Gio.SettingsSchemaSource.get_default(),
    false
);
const schema = source.lookup('org.gnome.shell.extensions.plaintop', false);
check(schema !== null, 'GSettings schema org.gnome.shell.extensions.plaintop loads');

const settings = new Gio.Settings({settings_schema: schema});

// Defaults
check(settings.get_string('design-style') === 'plainext', 'default design-style');
check(settings.get_string('palette') === 'stock', 'default palette');
check(settings.get_string('color-mode') === 'adaptive', 'default color-mode is adaptive');
check(settings.get_boolean('adaptive-local') === true, 'adaptive-local enabled by default');
check(settings.get_boolean('enable-monitor') === true, 'monitor enabled by default');
check(settings.get_boolean('enable-player') === false, 'unported widgets disabled by default');
check(settings.get_int('refresh-seconds') === 2, 'default refresh interval');
check(settings.get_int('process-interval') === 8, 'default slower process-walk interval');
check(settings.get_int('monitor-index') === -1, 'default monitor index (-1 primary)');
check(settings.get_string('anchor') === 'top-left', 'default monitor anchor');
check(settings.get_int('offset-x') === 24 && settings.get_int('offset-y') === 24, 'default monitor margins');
check(settings.get_string('player-anchor') === 'bottom-left', 'default player anchor');
check(settings.get_string('weather-anchor') === 'top-right', 'default weather anchor');
check(settings.get_string('spectrum-anchor') === 'center', 'default spectrum anchor');
check(settings.get_int('spectrum-offset-x') === 0, 'default spectrum horizontal margin');
check(settings.get_string('calendar-anchor') === 'bottom-right', 'default calendar anchor');
check(settings.get_string('disk-mounts') === '/', 'default disk mounts');
check(settings.get_boolean('show-disk-io') === false, 'disk-io probe off by default');
check(settings.get_int('player-name-mode') === 0, 'default player-name-mode');
check(settings.get_boolean('player-show-controls') === true, 'player controls enabled by default');
check(settings.get_string('weather-source') === 'open-meteo', 'default weather source');
check(settings.get_int('weather-days') === 3, 'default weather forecast days');
check(settings.get_boolean('enable-spectrum') === false, 'spectrum disabled by default');
check(settings.get_boolean('enable-calendar') === false, 'calendar disabled by default');
check(settings.get_int('spectrum-relay-port') === 8788, 'default spectrum relay port');
check(settings.get_int('spectrum-bars') === 96, 'default spectrum bar count');
check(settings.get_int('calendar-months') === 3, 'default calendar months');
check(settings.get_string('calendar-note-account') === 'local', 'default calendar note account');

// Range validation
check(!schema.get_key('refresh-seconds').range_check(new GLib.Variant('i', 0)), 'reject zero refresh interval');
check(!schema.get_key('process-interval').range_check(new GLib.Variant('i', 1)), 'reject too-fast process interval');
check(!schema.get_key('font-size').range_check(new GLib.Variant('i', 100)), 'reject huge font');
check(!schema.get_key('paper-opacity').range_check(new GLib.Variant('i', 101)), 'reject >100 paper opacity');
check(!schema.get_key('monitor-index').range_check(new GLib.Variant('i', -2)), 'reject <-1 monitor index');
check(!schema.get_key('anchor').range_check(new GLib.Variant('s', 'invalid-corner')), 'reject invalid anchor choice');
check(!schema.get_key('player-name-mode').range_check(new GLib.Variant('i', 4)), 'reject invalid player-name-mode');
check(!schema.get_key('weather-days').range_check(new GLib.Variant('i', 9)), 'reject >7 weather days');
check(!schema.get_key('spectrum-growth').range_check(new GLib.Variant('i', 3)), 'reject invalid spectrum growth');
check(!schema.get_key('spectrum-bars').range_check(new GLib.Variant('i', 4)), 'reject too few spectrum bars');
check(!schema.get_key('calendar-months').range_check(new GLib.Variant('i', 4)), 'reject >3 calendar months');
check(!schema.get_key('calendar-cell-width').range_check(new GLib.Variant('i', 3)), 'reject <4 calendar cell width');

// Live signals & reset
let changed = false;
settings.connect('changed::show-cpu', () => { changed = true; });
settings.set_boolean('show-cpu', false);
check(changed && !settings.get_boolean('show-cpu'), 'live visibility changes');
settings.reset('show-cpu');
check(settings.get_boolean('show-cpu'), 'reset visibility');

// Verify generated ESM shared layers inside GJS runtime
check(Styles.LIST.length === 11, 'GJS sees 11 styles');
check(Palettes.LIST.length === 25, 'GJS sees 25 palettes');
check(AdaptiveColors.MODES.length === 4, 'GJS sees 4 color modes');
check(BLOCKS.length >= 20, 'GJS sees schema blocks');
check(Sources.ids.length === 4, 'GJS sees 4 weather sources');
check(Icons.forCode(0) === 'clear', 'GJS sees ASCII weather icons');

const ruMo = GLib.build_filenamev([
    GLib.get_current_dir(),
    'gnome/plaintop@s1dd1.org/locale/ru/LC_MESSAGES/plaintop-gnome.mo',
]);
check(GLib.file_test(ruMo, GLib.FileTest.IS_REGULAR), 'compiled Russian gettext catalog exists');

print('GNOME settings: OK');
