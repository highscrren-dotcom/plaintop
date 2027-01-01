// Shared GNOME Shell layout, styling, and desktop theme listeners for Plaintop widgets.
import Gio from 'gi://Gio';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';

import * as AdaptiveColors from '../shared/adaptive_colors.js';
import {colorSchemePrefersDark, computeAnchorPosition, textShadowForTheme} from './layout_math.js';
import {resolveTheme} from './theme.js';

export function readDesktopThemeHints(ifaceSettings) {
    let preferDark = true;
    let gnomeAccent = 'blue';
    if (!ifaceSettings) return {preferDark, gnomeAccent};
    const schema = ifaceSettings.settings_schema;
    if (schema?.has_key('color-scheme')) {
        preferDark = colorSchemePrefersDark(ifaceSettings.get_string('color-scheme'), true);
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

export function connectThemeSource(themeService, onChange) {
    if (themeService && typeof themeService.subscribe === 'function') {
        return {destroy: themeService.subscribe(onChange)};
    }
    return createInterfaceThemeWatcher(onChange);
}

export function getMonitorIndex(monitorIndex = -1) {
    const monitors = Main.layoutManager.monitors || [];
    if (monitorIndex >= 0 && monitorIndex < monitors.length) {
        return monitorIndex;
    }
    return Main.layoutManager.primaryIndex ?? 0;
}

export function getMonitorRect(monitorIndex = -1) {
    const monitors = Main.layoutManager.monitors || [];
    const m = (monitorIndex >= 0 && monitorIndex < monitors.length)
        ? monitors[monitorIndex]
        : Main.layoutManager.primaryMonitor;
    if (!m) return null;
    return {x: m.x, y: m.y, width: m.width, height: m.height};
}

export function getWorkAreaRect(monitorIndex = -1) {
    const idx = getMonitorIndex(monitorIndex);
    try {
        if (typeof Main.layoutManager.getWorkAreaForMonitor === 'function') {
            const wa = Main.layoutManager.getWorkAreaForMonitor(idx);
            if (wa && wa.width > 0 && wa.height > 0) {
                return {x: wa.x, y: wa.y, width: wa.width, height: wa.height};
            }
        }
    } catch (_) {}
    return getMonitorRect(monitorIndex);
}

export function getActorRect(actor) {
    if (!actor) return null;
    const w = Math.max(1, actor.width || actor.get_width?.() || 1);
    const h = Math.max(1, actor.height || actor.get_height?.() || 1);
    return {x: actor.x || 0, y: actor.y || 0, width: w, height: h};
}

export function resolveWidgetTheme(settings, themeServiceOrWatcher, pluginId, actor = null, monitorIndex = -1) {
    if (themeServiceOrWatcher && typeof themeServiceOrWatcher.resolveForWidget === 'function') {
        return themeServiceOrWatcher.resolveForWidget(
            pluginId,
            getMonitorRect(monitorIndex),
            getActorRect(actor)
        );
    }
    const {preferDark, gnomeAccent} = themeServiceOrWatcher
        ? themeServiceOrWatcher.hints()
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
    const textShadow = textShadowForTheme(
        theme.styleSpec,
        theme.colors.fg,
        AdaptiveColors.relLum,
        AdaptiveColors.parseHex
    );
    label.set_style(
        `font-family: "${safeFamily}", monospace; font-size: ${fontSize}px; ` +
        `color: ${theme.colors.fg}; text-shadow: ${textShadow};`
    );
}

export function positionBox(box, monitorIndex, offX, offY, anchor = 'top-left') {
    if (!box) return;
    const wa = getWorkAreaRect(monitorIndex);
    if (!wa) return;
    const pos = computeAnchorPosition(wa, getActorRect(box), anchor, offX, offY);
    if (Math.round(box.x || 0) !== pos.x || Math.round(box.y || 0) !== pos.y) {
        box.set_position(pos.x, pos.y);
    }
}

export function attachToDesktopBackground(actor, onRelayout) {
    const bgGroup = Main.layoutManager._backgroundGroup;
    bgGroup.add_child(actor);

    let destroyed = false;
    let raising = false;
    const raise = () => {
        if (destroyed || raising) return;
        if (actor.get_parent() !== bgGroup) return;
        if (typeof bgGroup.set_child_above_sibling !== 'function') return;
        raising = true;
        try {
            bgGroup.set_child_above_sibling(actor, null);
        } finally {
            raising = false;
        }
    };

    raise();

    let destroySig = actor.connect('destroy', () => {
        destroyed = true;
    });
    let childAddedSig = bgGroup.connect('child-added', (_parent, child) => {
        if (child && child !== actor && !String(child.style_class || '').startsWith('plaintop-')) {
            raise();
        }
    });
    let widthSig = actor.connect('notify::width', () => {
        if (!destroyed) onRelayout?.();
    });
    let heightSig = actor.connect('notify::height', () => {
        if (!destroyed) onRelayout?.();
    });
    let monitorsSig = Main.layoutManager.connect('monitors-changed', () => {
        if (destroyed) return;
        raise();
        onRelayout?.();
    });
    let workareasSig = 0;
    try {
        if (typeof global !== 'undefined' && global.display && typeof global.display.connect === 'function') {
            workareasSig = global.display.connect('workareas-changed', () => {
                if (!destroyed) onRelayout?.();
            });
        }
    } catch (_) {
        workareasSig = 0;
    }

    return {
        raise,
        destroy() {
            if (childAddedSig) {
                bgGroup.disconnect(childAddedSig);
                childAddedSig = 0;
            }
            if (monitorsSig) {
                Main.layoutManager.disconnect(monitorsSig);
                monitorsSig = 0;
            }
            if (workareasSig) {
                try {
                    global.display.disconnect(workareasSig);
                } catch (_) {}
                workareasSig = 0;
            }
            if (!destroyed) {
                if (widthSig) {
                    actor.disconnect(widthSig);
                    widthSig = 0;
                }
                if (heightSig) {
                    actor.disconnect(heightSig);
                    heightSig = 0;
                }
                if (destroySig) {
                    actor.disconnect(destroySig);
                    destroySig = 0;
                }
                destroyed = true;
                actor.destroy();
            } else {
                widthSig = 0;
                heightSig = 0;
                destroySig = 0;
            }
        },
    };
}
