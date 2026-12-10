// Shared GNOME Shell layout, styling, and desktop theme listeners for Plaintop widgets.
import Gio from 'gi://Gio';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';

import {resolveTheme} from './theme.js';

export function readDesktopThemeHints(ifaceSettings) {
    let preferDark = true;
    let gnomeAccent = 'blue';
    if (!ifaceSettings) return {preferDark, gnomeAccent};
    const schema = ifaceSettings.settings_schema;
    if (schema?.has_key('color-scheme')) {
        const scheme = ifaceSettings.get_string('color-scheme');
        if (scheme === 'prefer-light' || scheme === 'default') {
            preferDark = scheme !== 'prefer-light';
        }
    }
    if (schema?.has_key('accent-color')) {
        gnomeAccent = ifaceSettings.get_string('accent-color') || 'blue';
    }
    return {preferDark, gnomeAccent};
}

export function createInterfaceThemeWatcher(onChange) {
    let iface = null;
    let sigId = 0;
    try {
        iface = new Gio.Settings({schema_id: 'org.gnome.desktop.interface'});
        sigId = iface.connect('changed', (_s, key) => {
            if (key === 'color-scheme' || key === 'accent-color') onChange();
        });
    } catch (_) {
        iface = null;
    }
    return {
        hints: () => readDesktopThemeHints(iface),
        destroy: () => {
            if (sigId && iface) {
                iface.disconnect(sigId);
                sigId = 0;
            }
            iface = null;
        },
    };
}

export function resolveWidgetTheme(settings, themeWatcher, pluginId) {
    const {preferDark, gnomeAccent} = themeWatcher
        ? themeWatcher.hints()
        : {preferDark: true, gnomeAccent: 'blue'};
    return resolveTheme({
        pluginId,
        paletteId: settings.get_string('palette'),
        designStyle: settings.get_string('design-style'),
        colorMode: settings.get_string('color-mode'),
        paperOpacity: settings.get_int('paper-opacity'),
        gnomeAccent,
        preferDark,
    });
}

export function applyBoxAndLabelTheme(box, label, settings, theme, sizeOverride = null) {
    if (!box || !label) return;
    box.set_style(theme.boxCss);
    box.opacity = Math.round(settings.get_int('opacity') * 255 / 100);

    const fontFamily = settings.get_string('font-family') || 'monospace';
    const safeFamily = fontFamily.replace(/["\\;]/g, '');
    const fontSize = sizeOverride !== null ? sizeOverride : settings.get_int('font-size');
    const textShadow = theme.styleSpec?.surface
        ? 'none'
        : '0 1px 2px rgba(0, 0, 0, 0.55)';
    label.set_style(
        `font-family: "${safeFamily}", monospace; font-size: ${fontSize}px; ` +
        `color: ${theme.colors.fg}; text-shadow: ${textShadow};`
    );
}

export function positionBox(box, monitorIndex, offX, offY) {
    if (!box) return;
    const monitors = Main.layoutManager.monitors || [];
    const monitor = (monitorIndex >= 0 && monitorIndex < monitors.length)
        ? monitors[monitorIndex]
        : Main.layoutManager.primaryMonitor;
    if (!monitor) return;
    const x = monitor.x + Math.min(offX, Math.max(0, monitor.width - 32));
    const y = monitor.y + Math.min(offY, Math.max(0, monitor.height - 32));
    box.set_position(x, y);
}
