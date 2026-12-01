import {cpuCounters, cpuPercent, memory, networkCounters, networkRates, rate} from '../gnome/plaintop@plaintop/readings.js';
function check(condition, message) { if (!condition) throw new Error(message); }
const a = cpuCounters('cpu  100 0 50 850 10 0 0 0 20 0\n');
const b = cpuCounters('cpu  120 0 60 920 10 0 0 0 22 0\n');
check(a.total === 1010 && b.total === 1110, 'guest counters double counted');
check(Math.abs(cpuPercent(a, b) - 30) < 0.001, 'CPU delta');
check(cpuPercent(null, b) === null && cpuPercent(b, a) === null, 'invalid CPU delta');
const m = memory('MemTotal: 1048576 kB\nMemAvailable: 262144 kB\nSwapTotal: 0 kB\nSwapFree: 0 kB\n');
check(m.used === 786432 && m.swapTotal === 0, 'memory');
let failed = false;
try { memory('bad'); } catch (_) { failed = true; }
check(failed, 'invalid memory');
const dev = 'Inter-| Receive | Transmit\n lo: 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0\n wlan0: 1024 0 0 0 0 0 0 0 2048 0 0 0 0 0 0 0\n eth0: 2000 0 0 0 0 0 0 0 3000 0 0 0 0 0 0 0\n';
const route = 'Iface Destination Gateway Flags RefCnt Use Metric Mask\nwlan0 00000000 01000000 0003 0 0 10 00000000\n';
const net = networkCounters(dev, route);
check(net.name === 'wlan0' && net.rx === 1024, 'default network');
check(networkCounters(dev, '').name === 'eth0', 'network fallback');
const speeds = networkRates(net, {name: 'wlan0', rx: 3072, tx: 4096}, 2);
check(speeds.rx === 1024 && speeds.tx === 1024 && rate(speeds.rx) === '1.0 KiB/s', 'network rate');
check(networkRates(net, {name: 'eth0', rx: 0, tx: 0}, 2) === null, 'network change');
check(networkRates(net, {name: 'wlan0', rx: 0, tx: 0}, 2) === null, 'counter reset');
print('GNOME readings: OK');
