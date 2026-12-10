import {escapeMarkup, formatMonitor} from '../gnome/plaintop@s1dd1.org/core/format.js';
import {resolveTheme} from '../gnome/plaintop@s1dd1.org/core/theme.js';
import * as AdaptiveColors from '../gnome/plaintop@s1dd1.org/shared/adaptive_colors.js';
import {BLOCKS} from '../gnome/plaintop@s1dd1.org/shared/blocks.js';
import * as Palettes from '../gnome/plaintop@s1dd1.org/shared/palettes.js';
import * as Styles from '../gnome/plaintop@s1dd1.org/shared/styles.js';

const log = typeof print === 'function' ? print : console.log;
function check(condition, message) {
    if (!condition) throw new Error(message);
}

// Verify generated ESM wrappers expose all unified styles, palettes, color modes, and blocks
check(Styles.LIST.length === 11, '11 shared styles loaded');
check(Palettes.LIST.length === 25, '25 shared palettes loaded');
check(AdaptiveColors.MODES.length === 4, '4 color modes loaded');
check(BLOCKS.length >= 20, 'schema blocks loaded');

// Theme resolution across modes & styles
const plainTheme = resolveTheme({paletteId: 'stock', designStyle: 'plainext', colorMode: 'static'});
check(plainTheme.boxCss.includes('background-color: transparent'), 'plainext has transparent boxCss');

const cardLightTheme = resolveTheme({
    paletteId: 'stock',
    designStyle: 'card',
    colorMode: 'accent',
    gnomeAccent: 'orange',
    preferDark: false,
});
check(cardLightTheme.boxCss.includes('rgba(') && !cardLightTheme.boxCss.includes('transparent'), 'card style paints backdrop surface');
check(cardLightTheme.colors.accent !== cardLightTheme.colors.fg, 'accent mode separates accent and fg');

// Pango markup formatting, escaping, multi-disk TiB, sparklines, and section visibility
check(escapeMarkup('<tag attr="1">&\'') === '&lt;tag attr=&quot;1&quot;&gt;&amp;&apos;', 'XML entity escaping');
const theme = resolveTheme({paletteId: 'nord', designStyle: 'terminal', colorMode: 'static'});
const data = {
    hostname: '<host>',
    os: 'Arch Linux',
    kernel: '6.14',
    clock: '13:29',
    clockSeconds: ':47',
    date: 'Thursday, 10 December',
    cpu: 42,
    cpuHistory: [10, 42],
    temps: {cpu: 58, nvme: [39, 41]},
    mem: {used: 512 * 1024, total: 1024 * 1024, swapUsed: 0, swapTotal: 0},
    load: '1.10  0.90  0.50',
    disks: [
        {mount: '/', size: 500 * 1073741824, free: 25 * 1073741824},
        {mount: '/data', size: 2048 * 1073741824, free: 1024 * 1073741824},
    ],
    network: {name: 'wlan0'},
    netHistory: [100, 500],
    rx: '1.2 MiB/s',
    tx: '240 KiB/s',
    batteries: [{name: 'BAT0', percent: 87, status: 'Discharging'}],
    top: {cpu: [{pid: '42', name: 'gnome-shell', cpu: 12.3}], ram: [], write: []},
    uptime: '1d 2h',
};

const result = formatMonitor(data, {
    colors: theme.colors,
    styleSpec: theme.styleSpec,
    fontSize: 13,
    visible: k => k !== 'disk-io',
});
check(result.includes('&lt;host&gt;'), 'escapes hostname');
check(result.includes('13:29') && result.includes('58°C'), 'renders clock and CPU temp');
check(result.includes('95%') && result.includes('/data') && result.includes('2.00 TiB') && result.includes('41°C'), 'renders multi-disk TiB and NVMe temp');
check(result.includes('BAT0') && result.includes('87%'), 'renders battery');
check(result.includes('gnome-shell'), 'renders top process');
check(!result.includes('Disk write by process'), 'respects hidden disk-io toggle');
check(formatMonitor(data, {colors: theme.colors, styleSpec: theme.styleSpec, visible: () => false}) === '', 'hidden sections return empty string');

log('GNOME format & theme: OK');
