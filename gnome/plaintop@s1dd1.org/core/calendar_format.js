// Pure JS calendar grid, RFC 5545 local .ics helpers, and Pango markup formatter (GJS and Node safe).
import {escapeMarkup, fitParts, span} from './format.js';

const SUNDAY_FIRST_COUNTRIES = new Set(['US', 'CA', 'MX', 'BR', 'CO', 'PE', 'VE', 'JP', 'TW', 'IL', 'SA', 'AE', 'PH']);
const NOTE_HEAD_RE = /^(!?)\s*(\d{1,2})[:.](\d{2})(?:\s*[-\u2013\u2014]\s*(\d{1,2})[:.](\d{2}))?(?:\s+(.*))?$/;
const ICS_PRODID = '-//s1dd1//plaintop-gnome//EN';
const UTF8_ENCODER = new TextEncoder();

export function dayKey(d) {
    const dt = d instanceof Date ? d : new Date(d);
    return `${dt.getFullYear()}-${String(dt.getMonth() + 1).padStart(2, '0')}-${String(dt.getDate()).padStart(2, '0')}`;
}

// ISO 8601 week number calculated in UTC so DST transitions never skew day counts.
export function isoWeek(d) {
    const t = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()));
    const day = t.getUTCDay() || 7;
    t.setUTCDate(t.getUTCDate() + 4 - day);
    const jan1 = Date.UTC(t.getUTCFullYear(), 0, 1);
    return Math.ceil(((t.getTime() - jan1) / 86400000 + 1) / 7);
}

// Returns 1..7 (Monday..Sunday), respecting explicit 1..7 setting or locale region fallback.
export function resolveFirstDay(firstDaySetting = 0, locale = '') {
    const explicit = Math.trunc(Number(firstDaySetting) || 0);
    if (explicit >= 1 && explicit <= 7) return explicit;
    const norm = String(locale || '').split('.')[0].replace('_', '-');
    const parts = norm.split('-').filter(Boolean);
    const region = (parts.length > 1 ? parts[parts.length - 1] : '').toUpperCase();
    return SUNDAY_FIRST_COUNTRIES.has(region) ? 7 : 1;
}

export function weekendSet() {
    return [6, 0];
}

export function parseNoteHead(line) {
    const clean = String(line ?? '').trim();
    const m = NOTE_HEAD_RE.exec(clean);
    if (m) {
        const [, bang, h1, m1, h2, m2, rest] = m;
        const start = [Number(h1), Number(m1)];
        const end = h2 !== undefined ? [Number(h2), Number(m2)] : null;
        if (start[0] < 24 && start[1] < 60 && (!end || (end[0] < 24 && end[1] < 60))) {
            return {bang, start, end, summary: (rest || '').trim()};
        }
    }
    if (clean.startsWith('!')) {
        return {bang: '!', start: null, end: null, summary: clean.slice(1).trim()};
    }
    return {bang: '', start: null, end: null, summary: clean};
}

function escapeIcsText(text) {
    return String(text ?? '')
        .replace(/\r/g, '')
        .replace(/\\/g, '\\\\')
        .replace(/\n/g, '\\n')
        .replace(/,/g, '\\,')
        .replace(/;/g, '\\;');
}

function unescapeIcsText(text) {
    return String(text ?? '').replace(/\\([\\nN,;])/g, (_m, ch) => {
        if (ch === 'n' || ch === 'N') return '\n';
        return ch;
    });
}

function foldIcsLine(line) {
    const out = [];
    let cur = '';
    for (const ch of String(line ?? '')) {
        if (UTF8_ENCODER.encode(cur + ch).length > 74) {
            out.push(cur);
            cur = ` ${ch}`;
        } else {
            cur += ch;
        }
    }
    out.push(cur);
    return out.join('\r\n');
}

function formatUtcStamp(dateObj) {
    const d = dateObj instanceof Date ? dateObj : new Date();
    const p = n => String(n).padStart(2, '0');
    return `${d.getUTCFullYear()}${p(d.getUTCMonth() + 1)}${p(d.getUTCDate())}` +
        `T${p(d.getUTCHours())}${p(d.getUTCMinutes())}${p(d.getUTCSeconds())}Z`;
}

function formatDateCompact(dateObj) {
    const p = n => String(n).padStart(2, '0');
    return `${dateObj.getFullYear()}${p(dateObj.getMonth() + 1)}${p(dateObj.getDate())}`;
}

export function serializeNoteIcs(dateKeyStr, text, {uid = '', hostname = 'host', nowDate = new Date()} = {}) {
    const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(dateKeyStr || '').trim());
    if (!m) throw new Error(`Invalid note date: ${dateKeyStr}`);
    const year = Number(m[1]);
    const month = Number(m[2]) - 1;
    const day = Number(m[3]);
    const safeHost = String(hostname || 'host').replace(/[^A-Za-z0-9.-]/g, '') || 'host';
    const noteUid = uid || `plaincalendar-${dateKeyStr}-${Math.floor(Math.random() * 0x1000000).toString(16).padStart(6, '0')}@${safeHost}`;

    const lines = String(text ?? '').trim().split('\n').map(l => l.replace(/\s+$/, ''));
    const head = parseNoteHead(lines[0] || '');
    const description = lines.slice(1).join('\n').trim();
    const props = [
        'BEGIN:VCALENDAR',
        'VERSION:2.0',
        `PRODID:${ICS_PRODID}`,
        'BEGIN:VEVENT',
        `UID:${noteUid}`,
        `DTSTAMP:${formatUtcStamp(nowDate)}`,
    ];

    let alarm = '';
    if (head.start) {
        const begins = new Date(year, month, day, head.start[0], head.start[1], 0);
        let ends = head.end
            ? new Date(year, month, day, head.end[0], head.end[1], 0)
            : new Date(begins.getTime() + 3600000);
        if (ends <= begins) ends = new Date(begins.getTime() + 3600000);
        props.push(`DTSTART:${formatUtcStamp(begins)}`);
        props.push(`DTEND:${formatUtcStamp(ends)}`);
        alarm = 'TRIGGER:-PT10M';
    } else {
        const startDay = new Date(year, month, day);
        const nextDay = new Date(year, month, day + 1);
        props.push(`DTSTART;VALUE=DATE:${formatDateCompact(startDay)}`);
        props.push(`DTEND;VALUE=DATE:${formatDateCompact(nextDay)}`);
        if (head.bang) {
            alarm = `TRIGGER;VALUE=DATE-TIME:${formatUtcStamp(new Date(year, month, day, 9, 0, 0))}`;
        }
    }

    props.push(`SUMMARY:${escapeIcsText(head.summary)}`);
    if (description) {
        props.push(`DESCRIPTION:${escapeIcsText(description)}`);
    }
    if (alarm) {
        props.push(
            'BEGIN:VALARM',
            'ACTION:DISPLAY',
            `DESCRIPTION:${escapeIcsText(head.summary || 'plaintop')}`,
            alarm,
            'END:VALARM'
        );
    }
    props.push('END:VEVENT', 'END:VCALENDAR');
    return `${props.map(foldIcsLine).join('\r\n')}\r\n`;
}

function parseIcsDateProp(params, value) {
    const raw = String(value || '').trim();
    const isDateOnly = /(?:^|;)VALUE=DATE(?:;|$)/i.test(params) || /^\d{8}$/.test(raw);
    if (isDateOnly) {
        const dm = /^(\d{4})(\d{2})(\d{2})/.exec(raw);
        if (!dm) return null;
        return {date: `${dm[1]}-${dm[2]}-${dm[3]}`, time: ''};
    }
    const tm = /^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})?(Z)?$/i.exec(raw);
    if (!tm) return null;
    const [, y, mo, d, h, mi, s = '00', z] = tm;
    const dt = z
        ? new Date(Date.UTC(Number(y), Number(mo) - 1, Number(d), Number(h), Number(mi), Number(s)))
        : new Date(Number(y), Number(mo) - 1, Number(d), Number(h), Number(mi), Number(s));
    const p = n => String(n).padStart(2, '0');
    return {
        date: dayKey(dt),
        time: `${p(dt.getHours())}:${p(dt.getMinutes())}`,
    };
}

export function parseIcsText(icsText) {
    const unfolded = String(icsText ?? '').replace(/\r?\n[ \t]/g, '');
    const entries = [];
    let current = null;
    let inAlarm = false;

    for (const rawLine of unfolded.split(/\r?\n/)) {
        const line = rawLine.trim();
        if (!line) continue;
        const upper = line.toUpperCase();
        if (upper === 'BEGIN:VALARM') {
            if (current) inAlarm = true;
            continue;
        }
        if (upper === 'END:VALARM') {
            inAlarm = false;
            continue;
        }
        if (upper === 'BEGIN:VEVENT' || upper === 'BEGIN:VTODO') {
            current = {
                kind: upper === 'BEGIN:VTODO' ? 'todo' : 'event',
                uid: '',
                summary: '',
                dtstart: null,
                due: null,
                status: '',
            };
            inAlarm = false;
            continue;
        }
        if (upper === 'END:VEVENT' || upper === 'END:VTODO') {
            if (current) {
                const when = current.kind === 'todo' ? (current.due || current.dtstart) : current.dtstart;
                if (when && when.date) {
                    const uid = current.uid || '';
                    entries.push({
                        uid,
                        date: when.date,
                        time: when.time || '',
                        summary: current.summary || '',
                        kind: current.kind,
                        done: current.status.toUpperCase() === 'COMPLETED',
                        own: uid.startsWith('plaincalendar-'),
                        account: 'local',
                    });
                }
            }
            current = null;
            inAlarm = false;
            continue;
        }
        if (!current || inAlarm) continue;

        const colon = line.indexOf(':');
        if (colon < 0) continue;
        const left = line.slice(0, colon);
        const value = line.slice(colon + 1);
        const semi = left.indexOf(';');
        const name = (semi >= 0 ? left.slice(0, semi) : left).toUpperCase();
        const params = semi >= 0 ? left.slice(semi + 1) : '';

        if (name === 'UID') current.uid = value.trim();
        else if (name === 'SUMMARY') current.summary = unescapeIcsText(value).trim();
        else if (name === 'STATUS') current.status = value.trim();
        else if (name === 'DTSTART') current.dtstart = parseIcsDateProp(params, value);
        else if (name === 'DUE') current.due = parseIcsDateProp(params, value);
    }

    return entries;
}

export function buildNotesDoc(entries, nowDate = new Date(), upcomingLimit = 3) {
    const todayStr = dayKey(nowDate);
    const days = {};
    const future = [];
    const list = Array.isArray(entries) ? entries : [];

    for (const entry of list) {
        if (!entry || !entry.date) continue;
        if (!days[entry.date]) days[entry.date] = [];
        days[entry.date].push(entry);
        if (entry.date >= todayStr && !entry.done) {
            future.push(entry);
        }
    }

    future.sort((a, b) => {
        if (a.date !== b.date) return a.date < b.date ? -1 : 1;
        const ta = a.time || '';
        const tb = b.time || '';
        if (ta !== tb) return ta < tb ? -1 : 1;
        return String(a.summary || '').localeCompare(String(b.summary || ''));
    });

    const limit = Math.max(0, Number(upcomingLimit) || 0);
    return {
        days,
        upcoming: future.slice(0, limit),
        accounts: [],
    };
}

function pushPart(parts, text, role, rawMarkup = '') {
    if (!text && !rawMarkup) return;
    if (rawMarkup) {
        parts.push({text, role, rawMarkup});
        return;
    }
    const last = parts.length > 0 ? parts[parts.length - 1] : null;
    if (last && !last.rawMarkup && last.role === role) {
        last.text += text;
    } else {
        parts.push({text, role, rawMarkup: ''});
    }
}

function roleColor(role, c) {
    switch (role) {
    case 'accent': return c.accent;
    case 'dim': return c.dim;
    case 'today': return c.today;
    case 'note': return c.note;
    case 'paper': return c.paper;
    default: return c.fg;
    }
}

function renderLineParts(parts, c) {
    return parts.map(p => (p.rawMarkup ? p.rawMarkup : span(p.text, roleColor(p.role, c)))).join('');
}

function monthTitleLabel(date, locale) {
    try {
        return new Intl.DateTimeFormat(locale || undefined, {month: 'long'}).format(date).toUpperCase();
    } catch (_) {
        const names = ['JANUARY', 'FEBRUARY', 'MARCH', 'APRIL', 'MAY', 'JUNE',
            'JULY', 'AUGUST', 'SEPTEMBER', 'OCTOBER', 'NOVEMBER', 'DECEMBER'];
        return names[date.getMonth()];
    }
}

function shortWeekdayName(qtDay, locale) {
    // 2026-01-04 is Sunday, so adding 1..7 yields Monday..Sunday.
    const d = new Date(2026, 0, 4 + qtDay);
    try {
        return new Intl.DateTimeFormat(locale || undefined, {weekday: 'short'}).format(d).toLowerCase();
    } catch (_) {
        const fallback = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
        return fallback[(qtDay - 1) % 7];
    }
}

function upcomingDateLabel(isoDate, locale) {
    const p = String(isoDate || '').split('-').map(Number);
    if (p.length !== 3) return String(isoDate || '');
    const d = new Date(p[0], p[1] - 1, p[2]);
    try {
        const wd = new Intl.DateTimeFormat(locale || undefined, {weekday: 'short'}).format(d).toLowerCase();
        const mo = new Intl.DateTimeFormat(locale || undefined, {month: 'short'}).format(d).toLowerCase();
        return `${wd} ${d.getDate()} ${mo}`;
    } catch (_) {
        return String(isoDate || '');
    }
}

export function formatCalendar(nowDate, notesDoc = null, options = {}) {
    const now = nowDate instanceof Date ? nowDate : new Date();
    const todayStr = dayKey(now);
    const monthsReq = Math.max(1, Math.min(3, Number(options.months ?? 3) || 3));
    const spanOffsets = monthsReq === 3 ? [-1, 0, 1] : (monthsReq === 2 ? [0, 1] : [0]);

    const cw = Math.max(4, Number(options.cellWidth) || 4);
    const weekNumbers = options.weekNumbers !== false;
    const fillDays = Boolean(options.fillDays);
    const weekendAccent = options.weekendAccent !== false;
    const notesOn = options.notesOn !== false;
    const upcomingMax = Math.max(0, Number(options.upcoming ?? 3));
    const columns = (weekNumbers ? 4 : 0) + 7 * cw;
    const locale = options.locale || undefined;
    const startDay = resolveFirstDay(options.firstDay || 0, locale);
    const wknd = weekendSet(startDay);
    const styleSpec = options.styleSpec || {};
    const todayMode = String(styleSpec.todayMode || 'brackets');

    const c = options.colors || {
        fg: '#C8CCD4',
        accent: '#E05561',
        dim: '#6B7280',
        today: '#8FB6E0',
        note: '#8FB6E0',
        paper: '#141820',
    };

    const daysMap = (notesDoc && notesDoc.days) ? notesDoc.days : {};
    const accounts = (notesDoc && Array.isArray(notesDoc.accounts)) ? notesDoc.accounts : [];
    const hasNote = k => Boolean(notesOn && Array.isArray(daysMap[k]) && daysMap[k].length > 0);
    const accountName = id => {
        const hit = accounts.find(a => a.id === id);
        return (hit && hit.name) ? hit.name : id;
    };

    const markupLines = [];
    const plainLines = [];
    const shownMonths = [];

    for (let s = 0; s < spanOffsets.length; s++) {
        if (s > 0) {
            markupLines.push('');
            plainLines.push('');
        }
        const mDate = new Date(now.getFullYear(), now.getMonth() + spanOffsets[s], 1);
        const year = mDate.getFullYear();
        const month = mDate.getMonth();
        shownMonths.push([year, month + 1]);

        const titleParts = [
            {text: monthTitleLabel(mDate, locale), role: 'fg'},
            {text: ` ${year}`, role: 'dim'},
        ];
        const fittedTitle = fitParts(titleParts, columns);
        markupLines.push(renderLineParts(fittedTitle, c));
        plainLines.push(fittedTitle.map(p => p.text).join(''));

        const headParts = [];
        if (weekNumbers) pushPart(headParts, '    ', 'dim');
        for (let i = 0; i < 7; i++) {
            const q = ((startDay - 1 + i) % 7) + 1;
            const chars = Array.from(shortWeekdayName(q, locale));
            const cellStr = chars.slice(0, cw - 1).join('').padStart(cw - 1, ' ') + ' ';
            const isWknd = weekendAccent && wknd.includes(q % 7);
            pushPart(headParts, cellStr, isWknd ? 'accent' : 'dim');
        }
        markupLines.push(renderLineParts(headParts, c));
        plainLines.push(headParts.map(p => p.text).join(''));

        const daysIn = new Date(year, month + 1, 0).getDate();
        const offset = (new Date(year, month, 1).getDay() - (startDay % 7) + 7) % 7;

        for (let r = 0; r < 6; r++) {
            const rowFirst = r * 7 - offset + 1;
            const inside = rowFirst <= daysIn && rowFirst + 6 >= 1;
            if (!inside && !fillDays) {
                markupLines.push('');
                plainLines.push('');
                continue;
            }

            const rowParts = [];
            if (weekNumbers) {
                const base = new Date(year, month, rowFirst);
                const thursday = new Date(year, month, rowFirst + ((4 - base.getDay() + 7) % 7));
                pushPart(rowParts, `${String(isoWeek(thursday)).padStart(2, ' ')}  `, 'dim');
            }

            for (let i = 0; i < 7; i++) {
                const d = new Date(year, month, rowFirst + i);
                const own = d.getMonth() === month;
                if (!own && !fillDays) {
                    pushPart(rowParts, ' '.repeat(cw), 'dim');
                    continue;
                }
                const body = String(d.getDate()).padStart(cw - 2, ' ');
                const k = dayKey(d);
                const isWknd = weekendAccent && wknd.includes(d.getDay());
                const role = !own ? 'dim' : (hasNote(k) ? 'note' : (isWknd ? 'accent' : 'fg'));

                if (own && k === todayStr) {
                    if (todayMode === 'brackets') {
                        pushPart(rowParts, '[', 'today');
                        pushPart(rowParts, body, role);
                        pushPart(rowParts, ']', 'today');
                    } else if (todayMode === 'invert') {
                        const txt = ` ${body} `;
                        const bg = c.today || '#8FB6E0';
                        const fg = c.paper || '#141820';
                        pushPart(
                            rowParts,
                            txt,
                            'today',
                            `<span background="${bg}" foreground="${fg}" weight="bold">${escapeMarkup(txt)}</span>`
                        );
                    } else if (todayMode === 'underline') {
                        const txt = ` ${body} `;
                        pushPart(
                            rowParts,
                            txt,
                            'today',
                            `<span underline="single" foreground="${c.today}" weight="bold">${escapeMarkup(txt)}</span>`
                        );
                    } else {
                        const txt = ` ${body} `;
                        pushPart(
                            rowParts,
                            txt,
                            'today',
                            `<span foreground="${c.today}" weight="bold">${escapeMarkup(txt)}</span>`
                        );
                    }
                } else {
                    pushPart(rowParts, ` ${body} `, role);
                }
            }

            markupLines.push(renderLineParts(rowParts, c));
            plainLines.push(rowParts.map(p => p.text).join(''));
        }
    }

    const upcomingList = (notesOn && upcomingMax > 0 && notesDoc && Array.isArray(notesDoc.upcoming))
        ? notesDoc.upcoming.slice(0, upcomingMax)
        : [];
    const failedAccounts = notesOn ? accounts.filter(a => a && a.error) : [];

    if (upcomingList.length > 0 || failedAccounts.length > 0) {
        markupLines.push('');
        plainLines.push('');
        for (const e of upcomingList) {
            const when = upcomingDateLabel(e.date, locale);
            let head = '';
            if (e.kind === 'todo') head = e.done ? '[x] ' : '[ ] ';
            else if (e.time) head = `${e.time} `;
            if (e.missed === true) head = `! ${head}`;

            const parts = [
                {text: `${when}  `, role: 'dim'},
                {
                    text: `${head}${e.summary || ''}`,
                    role: e.missed === true ? 'accent' : (e.own ? 'note' : 'fg'),
                },
            ];
            if (e.account && e.account !== 'local') {
                parts.push({text: `  · ${accountName(e.account)}`, role: 'dim'});
            }
            const fitted = fitParts(parts, columns);
            markupLines.push(renderLineParts(fitted, c));
            plainLines.push(fitted.map(p => p.text).join(''));
        }
        for (const a of failedAccounts) {
            const errParts = [{text: `${a.name || a.id}: ${a.error}`, role: 'dim'}];
            const fitted = fitParts(errParts, columns);
            markupLines.push(renderLineParts(fitted, c));
            plainLines.push(fitted.map(p => p.text).join(''));
        }
    }

    return {
        markup: markupLines.join('\n'),
        plainLines,
        shownMonths,
        todayKey: todayStr,
        columns,
        upcomingCount: upcomingList.length,
    };
}
