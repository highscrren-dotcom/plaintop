// Asynchronous /proc and /sys probes for GNOME Shell (never blocks main loop).
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';

import {parseHwmonTemp, processSample} from './readings.js';

export function readText(path, cancel = null) {
    return new Promise((resolve, reject) => {
        Gio.File.new_for_path(path).load_contents_async(cancel, (file, result) => {
            try {
                const [, bytes] = file.load_contents_finish(result);
                resolve(new TextDecoder().decode(bytes));
            } catch (error) {
                reject(error);
            }
        });
    });
}

async function listChildNames(dirPath, cancel = null) {
    const dir = Gio.File.new_for_path(dirPath);
    const enumerator = await new Promise((resolve, reject) => {
        dir.enumerate_children_async(
            'standard::name',
            Gio.FileQueryInfoFlags.NONE,
            GLib.PRIORITY_DEFAULT,
            cancel,
            (source, result) => {
                try {
                    resolve(source.enumerate_children_finish(result));
                } catch (e) {
                    reject(e);
                }
            }
        );
    });
    const names = [];
    try {
        while (!cancel?.is_cancelled()) {
            const batch = await new Promise((resolve, reject) => {
                enumerator.next_files_async(256, GLib.PRIORITY_DEFAULT, cancel, (source, result) => {
                    try {
                        resolve(source.next_files_finish(result));
                    } catch (e) {
                        reject(e);
                    }
                });
            });
            if (!batch.length) break;
            for (const info of batch) names.push(info.get_name());
        }
    } finally {
        try {
            enumerator.close_async(GLib.PRIORITY_DEFAULT, null, null);
        } catch (_) {}
    }
    return names;
}

export function queryFilesystem(mountPath, cancel = null) {
    return new Promise((resolve, reject) => {
        const file = Gio.File.new_for_path(mountPath);
        file.query_filesystem_info_async(
            'filesystem::size,filesystem::free',
            GLib.PRIORITY_DEFAULT,
            cancel,
            (source, result) => {
                try {
                    const info = source.query_filesystem_info_finish(result);
                    resolve({
                        mount: mountPath,
                        size: info.get_attribute_uint64('filesystem::size') || 0,
                        free: info.get_attribute_uint64('filesystem::free') || 0,
                    });
                } catch (error) {
                    reject(error);
                }
            }
        );
    });
}

export async function collectDisks(mounts, cancel = null) {
    const list = Array.isArray(mounts) && mounts.length ? mounts : ['/'];
    const settled = await Promise.all(
        list.map(m => queryFilesystem(m, cancel).catch(() => null))
    );
    return settled.filter(Boolean);
}

export async function collectBatteries(cancel = null) {
    let entries;
    try {
        entries = await listChildNames('/sys/class/power_supply', cancel);
    } catch (_) {
        return [];
    }
    const result = [];
    for (const name of entries) {
        if (cancel?.is_cancelled()) break;
        const base = `/sys/class/power_supply/${name}`;
        try {
            const kind = (await readText(`${base}/type`, cancel)).trim();
            if (kind !== 'Battery') continue;
            const cap = (await readText(`${base}/capacity`, cancel)).trim();
            if (!/^\d+$/.test(cap)) continue;
            const status = await readText(`${base}/status`, cancel).then(s => s.trim()).catch(() => '');
            result.push({name, percent: Number(cap), status});
        } catch (_) {
            // Skip unreadable power_supply entries cleanly.
        }
    }
    return result;
}

export async function collectTemperatures(cancel = null) {
    let hwmons;
    try {
        hwmons = await listChildNames('/sys/class/hwmon', cancel);
    } catch (_) {
        return {cpu: null, gpu: null, nvme: []};
    }

    let cpuTemp = null;
    let gpuTemp = null;
    const nvmeTemps = [];

    for (const dev of hwmons.sort()) {
        if (cancel?.is_cancelled()) break;
        const base = `/sys/class/hwmon/${dev}`;
        let driver;
        try {
            driver = (await readText(`${base}/name`, cancel)).trim();
        } catch (_) {
            continue;
        }
        for (let idx = 1; idx <= 4; idx++) {
            try {
                const raw = await readText(`${base}/temp${idx}_input`, cancel);
                const label = await readText(`${base}/temp${idx}_label`, cancel).catch(() => '');
                const parsed = parseHwmonTemp(driver, label, raw);
                if (!parsed) continue;
                if (parsed.kind === 'cpu' && (cpuTemp === null || parsed.primary)) {
                    cpuTemp = parsed.celsius;
                } else if (parsed.kind === 'gpu' && (gpuTemp === null || parsed.primary)) {
                    gpuTemp = parsed.celsius;
                } else if (parsed.kind === 'nvme' && idx === 1) {
                    nvmeTemps.push(parsed.celsius);
                }
            } catch (_) {
                // Most hwmon nodes stop after 1–2 channels.
            }
        }
    }

    return {cpu: cpuTemp, gpu: gpuTemp, nvme: nvmeTemps};
}

export async function collectProcesses(cancel = null, includeIo = false) {
    const names = await listChildNames('/proc', cancel);
    const pids = names.filter(n => /^\d+$/.test(n));
    const samples = [];
    let index = 0;
    const workers = Math.min(6, Math.max(1, pids.length));

    await Promise.all(Array.from({length: workers}, async () => {
        while (index < pids.length && !cancel?.is_cancelled()) {
            const pid = pids[index++];
            try {
                const reads = [
                    readText(`/proc/${pid}/stat`, cancel),
                    readText(`/proc/${pid}/status`, cancel),
                ];
                if (includeIo) {
                    reads.push(readText(`/proc/${pid}/io`, cancel).catch(() => ''));
                }
                const [stat, status, io = ''] = await Promise.all(reads);
                samples.push(processSample(pid, stat, status, io));
            } catch (_) {
                // Process exited or lacks permissions during sampling.
            }
        }
    }));

    return samples;
}
