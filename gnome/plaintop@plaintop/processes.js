import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import {processSample, topProcesses} from './readings.js';

export async function collectProcesses(read, cancel) {
    const directory = Gio.File.new_for_path('/proc');
    const entries = await new Promise((resolve, reject) => directory.enumerate_children_async(
        'standard::name', Gio.FileQueryInfoFlags.NONE, GLib.PRIORITY_DEFAULT, cancel,
        (source, result) => {
            try { resolve(source.enumerate_children_finish(result)); } catch (e) { reject(e); }
        }));
    const pids = [];
    try {
        while (true) {
            const batch = await new Promise((resolve, reject) => entries.next_files_async(
                256, GLib.PRIORITY_DEFAULT, cancel, (source, result) => {
                    try { resolve(source.next_files_finish(result)); } catch (e) { reject(e); }
                }));
            if (!batch.length) break;
            for (const entry of batch) if (/^\d+$/.test(entry.get_name())) pids.push(entry.get_name());
        }
    } finally { entries.close(null); }
    const samples = [];
    let index = 0;
    await Promise.all(Array.from({length: 8}, async () => {
        while (index < pids.length && !cancel.is_cancelled()) {
            const pid = pids[index++];
            try {
                const [stat, status, io] = await Promise.all([
                    read(`/proc/${pid}/stat`, cancel), read(`/proc/${pid}/status`, cancel),
                    read(`/proc/${pid}/io`, cancel).catch(() => ''),
                ]);
                samples.push(processSample(pid, stat, status, io));
            } catch (_) { /* Processes may exit or be inaccessible while sampling. */ }
        }
    }));
    return samples;
}

export {topProcesses};
