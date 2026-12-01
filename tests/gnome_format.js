import {formatMonitor} from '../gnome/plaintop@plaintop/format.js';
const data = {hostname: '<host>', os: 'Linux', kernel: '6', clock: '13:29', clockSeconds: ':47', date: 'Monday', cpu: 42, mem: {used: 512, total: 1024, swapUsed: 0, swapTotal: 0}, load: '1 2 3', size: 100, free: 5, network: null, batteries: [], uptime: '1d', rx: '—', tx: '—'};
const result = formatMonitor(data, () => true, 13);
if (!result.includes('&lt;host&gt;') || !result.includes('13:29') || !result.includes('95%') || result.includes('NET')) throw new Error('format or escaping');
if (formatMonitor(data, () => false, 13) !== '') throw new Error('hidden sections');
print('GNOME format: OK');
