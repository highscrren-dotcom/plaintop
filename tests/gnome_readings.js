import {
    cpuCounters,
    cpuPercent,
    formatBytes,
    formatClock,
    memory,
    networkCounters,
    networkRates,
    parseDiskMounts,
    parseHwmonTemp,
    processSample,
    rate,
    sparkline,
    topProcesses,
} from '../gnome/plaintop@s1dd1.org/core/readings.js';

const log = typeof print === 'function' ? print : console.log;
function check(condition, message) {
    if (!condition) throw new Error(message);
}

// CPU counters & guest-time guard
const a = cpuCounters('cpu  100 0 50 850 10 0 0 0 20 0\n');
const b = cpuCounters('cpu  120 0 60 920 10 0 0 0 22 0\n');
check(a.total === 1010 && b.total === 1110, 'guest counters included without double counting');
check(Math.abs(cpuPercent(a, b) - 30) < 0.001, 'CPU delta');
check(cpuPercent(null, b) === null && cpuPercent(b, a) === null, 'invalid CPU delta');

// Memory & swap
const m = memory('MemTotal: 1048576 kB\nMemAvailable: 262144 kB\nSwapTotal: 524288 kB\nSwapFree: 262144 kB\n');
check(m.used === 786432 && m.swapTotal === 524288 && m.swapUsed === 262144, 'memory and swap');
let failed = false;
try {
    memory('bad');
} catch (_) {
    failed = true;
}
check(failed, 'invalid memory rejected');

// Network interface priority & rates
const dev = 'Inter-| Receive | Transmit\n lo: 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0\n wlan0: 1024 0 0 0 0 0 0 0 2048 0 0 0 0 0 0 0\n eth0: 2000 0 0 0 0 0 0 0 3000 0 0 0 0 0 0 0\n';
const route = 'Iface Destination Gateway Flags RefCnt Use Metric Mask\nwlan0 00000000 01000000 0003 0 0 10 00000000\n';
const net = networkCounters(dev, route);
check(net.name === 'wlan0' && net.rx === 1024, 'default IPv4 route network');
check(networkCounters(dev, '').name === 'eth0', 'highest traffic network fallback');
const speeds = networkRates(net, {name: 'wlan0', rx: 3072, tx: 4096}, 2);
check(speeds.rx === 1024 && speeds.tx === 1024 && rate(speeds.rx) === '1.0 KiB/s', 'network rate');
check(networkRates(net, {name: 'eth0', rx: 0, tx: 0}, 2) === null, 'network interface switch resets rate');
check(networkRates(net, {name: 'wlan0', rx: 0, tx: 0}, 2) === null, 'counter reset');

// TiB / GiB storage formatting & mount parsing
check(formatBytes(512 * 1073741824) === '512.0 GiB', 'formats below 1024 GiB as GiB');
check(formatBytes(2048 * 1073741824) === '2.00 TiB', 'formats >= 1024 GiB as TiB');
check(JSON.stringify(parseDiskMounts('/, /home/ , /,  /mnt/data')) === '["/","/home","/mnt/data"]', 'deduplicates disk mounts');
check(JSON.stringify(parseDiskMounts('invalid')) === '["/"]', 'falls back to root mount');

// Hwmon temperatures (CPU, NVMe, GPU, bogus filtering)
const cpuT = parseHwmonTemp('k10temp', 'Tctl', '61250\n');
check(cpuT.kind === 'cpu' && cpuT.primary && cpuT.celsius === 61, 'parses k10temp Tctl');
const nvmeT = parseHwmonTemp('nvme', 'Composite', '42800');
check(nvmeT.kind === 'nvme' && nvmeT.celsius === 43, 'parses nvme temp');
check(parseHwmonTemp('coretemp', 'bad', '999000') === null, 'rejects out-of-range temp');

// Sparklines & 12h/24h clock formatting
const sp = sparkline([0, 50, 100], undefined, 100);
check(sp.length === 3 && sp[0] === '▁' && sp[2] === '█', 'sparkline scaling: ' + sp);
const clkMid = formatClock(new Date(2026, 0, 1, 0, 5, 9), true);
check(clkMid.main === '12:05' && clkMid.tail === ':09 AM', '12h midnight formats as 12:05 AM');
const clkNoon = formatClock(new Date(2026, 0, 1, 12, 30, 0), true);
check(clkNoon.main === '12:30' && clkNoon.tail === ':00 PM', '12h noon formats as 12:30 PM');
const clk24 = formatClock(new Date(2026, 0, 1, 7, 4, 2), false);
check(clk24.main === '07:04' && clk24.tail === ':02', '24h pads hours');

// Process sample & topProcesses (CPU, RAM, write I/O)
const pPrev = [processSample('10', '10 (worker) R 1 1 1 0 -1 0 0 0 0 0 100 50 0 0 20 0 1 0 999 0 0', 'VmRSS:\t20480 kB\n', 'write_bytes: 1024\n')];
const pCurr = [processSample('10', '10 (worker) R 1 1 1 0 -1 0 0 0 0 0 130 50 0 0 20 0 1 0 999 0 0', 'VmRSS:\t20480 kB\n', 'write_bytes: 5120\n')];
const top = topProcesses(pPrev, pCurr, 100, 2);
check(top.cpu.length === 1 && Math.abs(top.cpu[0].cpu - 30) < 0.001, 'top cpu process');
check(top.ram.length === 1 && top.ram[0].ram === 20480, 'top ram process');
check(top.write.length === 1 && top.write[0].write === 2048, 'top write I/O process');

log('GNOME readings: OK');
