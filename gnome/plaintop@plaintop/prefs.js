import Adw from 'gi://Adw';
import Gio from 'gi://Gio';
import Gtk from 'gi://Gtk';
import {ExtensionPreferences} from 'resource:///org/gnome/Shell/Extensions/js/extensions/prefs.js';

export default class PlaintopPreferences extends ExtensionPreferences {
    fillPreferencesWindow(window) {
        const settings = this.getSettings();
        window._settings = settings;
        const page = new Adw.PreferencesPage({title: 'Plaintop', icon_name: 'preferences-system-symbolic'});
        window.add(page);
        const appearance = new Adw.PreferencesGroup({title: 'Aspecto y posición',
            description: 'Los cambios se aplican al escritorio automáticamente. Posición relativa al monitor principal.'});
        page.add(appearance);
        for (const [key, title, lower, upper] of [
            ['font-size', 'Tamaño del texto (px)', 8, 48],
            ['opacity', 'Opacidad (%)', 10, 100],
            ['offset-x', 'Distancia desde la izquierda (px)', 0, 10000],
            ['offset-y', 'Distancia desde arriba (px)', 0, 10000],
            ['refresh-seconds', 'Intervalo de actualización (segundos)', 1, 60],
        ]) {
            const row = new Adw.SpinRow({title,
                adjustment: new Gtk.Adjustment({lower, upper, step_increment: 1, page_increment: 10})});
            appearance.add(row);
            settings.bind(key, row, 'value', Gio.SettingsBindFlags.DEFAULT);
        }
        const content = new Adw.PreferencesGroup({title: 'Información visible'});
        page.add(content);
        for (const [key, title] of [
            ['date', 'Fecha y hora'], ['system', 'Equipo, distribución y kernel'],
            ['cpu', 'Procesador'], ['ram', 'Memoria RAM'], ['swap', 'Memoria de intercambio'],
            ['load', 'Carga del sistema'], ['disk', 'Disco raíz'], ['net', 'Tráfico de red'],
            ['bat', 'Batería (si está disponible)'], ['up', 'Tiempo encendido'],
        ]) {
            const row = new Adw.SwitchRow({title});
            content.add(row);
            settings.bind(`show-${key}`, row, 'active', Gio.SettingsBindFlags.DEFAULT);
        }
        const reset = new Gtk.Button({label: 'Restablecer valores predeterminados',
            halign: Gtk.Align.CENTER, margin_top: 12, margin_bottom: 12});
        reset.connect('clicked', () => {
            for (const key of settings.settings_schema.list_keys()) settings.reset(key);
        });
        content.add(reset);
    }
}
