// Pure async GJS reader/writer for local RFC 5545 .ics notes compatible with plaincalendar.
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';

import {buildNotesDoc, parseIcsText, serializeNoteIcs} from './calendar_format.js';

const TEXT_DECODER = new TextDecoder();
const TEXT_ENCODER = new TextEncoder();

export function getLocalNotesDir() {
    return GLib.build_filenamev([GLib.get_user_data_dir(), 'plaincalendar', 'notes']);
}

function readFileTextAsync(file, cancel) {
    return new Promise((resolve, reject) => {
        file.load_contents_async(cancel, (source, res) => {
            try {
                const [ok, bytes] = source.load_contents_finish(res);
                if (!ok) reject(new Error('Failed to read .ics note'));
                else resolve(TEXT_DECODER.decode(bytes));
            } catch (error) {
                reject(error);
            }
        });
    });
}

function enumerateIcsNamesAsync(dirPath, cancel) {
    const dir = Gio.File.new_for_path(dirPath);
    return new Promise((resolve, reject) => {
        dir.enumerate_children_async(
            'standard::name,standard::type',
            Gio.FileQueryInfoFlags.NONE,
            GLib.PRIORITY_DEFAULT,
            cancel,
            (source, res) => {
                let enumerator;
                try {
                    enumerator = source.enumerate_children_finish(res);
                } catch (error) {
                    if (error.matches?.(Gio.IOErrorEnum, Gio.IOErrorEnum.NOT_FOUND)) {
                        resolve([]);
                        return;
                    }
                    reject(error);
                    return;
                }

                const names = [];
                const pump = () => {
                    if (cancel?.is_cancelled()) {
                        enumerator.close_async(GLib.PRIORITY_DEFAULT, null, null);
                        reject(new Error('cancelled'));
                        return;
                    }
                    enumerator.next_files_async(128, GLib.PRIORITY_DEFAULT, cancel, (en, nextRes) => {
                        let batch;
                        try {
                            batch = en.next_files_finish(nextRes);
                        } catch (error) {
                            en.close_async(GLib.PRIORITY_DEFAULT, null, null);
                            reject(error);
                            return;
                        }
                        if (!batch.length) {
                            en.close_async(GLib.PRIORITY_DEFAULT, null, null);
                            resolve(names.sort());
                            return;
                        }
                        for (const info of batch) {
                            const name = info.get_name();
                            if (info.get_file_type() !== Gio.FileType.DIRECTORY && name.toLowerCase().endsWith('.ics')) {
                                names.push(name);
                            }
                        }
                        pump();
                    });
                };
                pump();
            }
        );
    });
}

function makeSingleDirAsync(dirFile, cancel) {
    return new Promise((resolve, reject) => {
        dirFile.make_directory_async(GLib.PRIORITY_DEFAULT, cancel, (source, res) => {
            try {
                source.make_directory_finish(res);
                resolve();
            } catch (error) {
                if (error.matches?.(Gio.IOErrorEnum, Gio.IOErrorEnum.EXISTS)) {
                    resolve();
                } else {
                    reject(error);
                }
            }
        });
    });
}

async function ensureDirAsync(dirPath, cancel) {
    const dirFile = Gio.File.new_for_path(dirPath);
    try {
        await makeSingleDirAsync(dirFile, cancel);
    } catch (error) {
        if (error.matches?.(Gio.IOErrorEnum, Gio.IOErrorEnum.NOT_FOUND)) {
            const parent = dirFile.get_parent();
            const parentPath = parent?.get_path();
            if (!parentPath || parentPath === dirPath) throw error;
            await ensureDirAsync(parentPath, cancel);
            await makeSingleDirAsync(dirFile, cancel);
        } else {
            throw error;
        }
    }
}

export async function loadLocalNotes(cancel = null, {upcoming = 3, dirPath = null, nowDate = new Date()} = {}) {
    const root = dirPath || getLocalNotesDir();
    if (cancel?.is_cancelled()) return buildNotesDoc([], nowDate, upcoming);

    const names = await enumerateIcsNamesAsync(root, cancel);
    const entries = [];
    for (const name of names) {
        if (cancel?.is_cancelled()) break;
        const file = Gio.File.new_for_path(GLib.build_filenamev([root, name]));
        try {
            const content = await readFileTextAsync(file, cancel);
            for (const entry of parseIcsText(content)) {
                entry.href = name;
                entries.push(entry);
            }
        } catch (error) {
            if (cancel?.is_cancelled()) break;
            if (!error.matches?.(Gio.IOErrorEnum, Gio.IOErrorEnum.NOT_FOUND)) {
                console.warn(`plaintop calendar: skipped ${name}: ${error.message}`);
            }
        }
    }
    return buildNotesDoc(entries, nowDate, upcoming);
}

export async function writeLocalNote(dateKey, text, cancel = null, {upcoming = 3, dirPath = null, nowDate = new Date()} = {}) {
    const root = dirPath || getLocalNotesDir();
    const clean = String(text ?? '').trim();
    if (!clean) {
        return loadLocalNotes(cancel, {upcoming, dirPath: root, nowDate});
    }

    await ensureDirAsync(root, cancel);
    const hostname = GLib.get_host_name().replace(/[^A-Za-z0-9.-]/g, '') || 'host';
    const randHex = GLib.random_int_range(0, 0x1000000).toString(16).padStart(6, '0');
    const uid = `plaincalendar-${dateKey}-${randHex}@${hostname}`;
    const ics = serializeNoteIcs(dateKey, clean, {uid, hostname, nowDate});
    const bytes = new GLib.Bytes(TEXT_ENCODER.encode(ics));
    const file = Gio.File.new_for_path(GLib.build_filenamev([root, `${uid}.ics`]));

    await new Promise((resolve, reject) => {
        file.replace_contents_bytes_async(
            bytes,
            null,
            false,
            Gio.FileCreateFlags.PRIVATE,
            cancel,
            (source, res) => {
                try {
                    source.replace_contents_finish(res);
                    resolve();
                } catch (error) {
                    reject(error);
                }
            }
        );
    });

    return loadLocalNotes(cancel, {upcoming, dirPath: root, nowDate});
}
