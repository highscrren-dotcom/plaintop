import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
const source = Gio.SettingsSchemaSource.new_from_directory(
    GLib.build_filenamev([GLib.get_current_dir(), 'gnome/plaintop@plaintop/schemas']),
    Gio.SettingsSchemaSource.get_default(), false);
const schema = source.lookup('org.gnome.shell.extensions.plaintop', false);
const settings = new Gio.Settings({settings_schema: schema});
function check(value, message) { if (!value) throw new Error(message); }
check(settings.get_int('refresh-seconds') === 2, 'default interval');
check(!schema.get_key('refresh-seconds').range_check(new GLib.Variant('i', 0)), 'reject zero interval');
check(!schema.get_key('font-size').range_check(new GLib.Variant('i', 100)), 'reject huge font');
let changed = false;
settings.connect('changed::show-cpu', () => { changed = true; });
settings.set_boolean('show-cpu', false);
check(changed && !settings.get_boolean('show-cpu'), 'live visibility changes');
settings.reset('show-cpu');
check(settings.get_boolean('show-cpu'), 'reset visibility');
print('GNOME settings: OK');
