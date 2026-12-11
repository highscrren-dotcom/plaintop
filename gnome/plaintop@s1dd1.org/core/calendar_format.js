// Pure JS calendar grid, notes.py argv helpers, and Pango markup formatter (GJS and Node safe).
import {escapeMarkup, fitParts, span} from './format.js';

const B64_ALPHA = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
const SUNDAY_FIRST_COUNTRIES = new Set(['US', 'CA', 'MX', 'BR', 'CO', 'PE', 'VE', 'JP', 'TW', 'IL', 'SA', 'AE', 'PH']);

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

export function encodeBase64Utf8(text) {
    const bytes = new TextEncoder().encode(String(text ?? ''));
    let out = '';
    for (let i = 0; i < bytes.length; i += 3) {
        const b0 = bytes[i];
        const has1 = i + 1 < bytes.length;
        const has2 = i + 2 < bytes.length;
        const b1 = has1 ? bytes[i + 1] : 0;
        const b2 = has2 ? bytes[i + 2] : 0;
        const n = (b0 << 16) | (b1 << 8) | b2;
        out += B64_ALPHA[(n >> 18) & 63];
        out += B64_ALPHA[(n >> 12) & 63];
        out += has1 ? B64_ALPHA[(n >> 6) & 63] : '=';
        out += has2 ? B64_ALPHA[n & 63] : '=';
    }
    return out;
}

export function buildNotesSyncArgs({syncMinutes = 15, upcoming = 3, force = false} = {}) {
    const args = [
        'sync',
        '--every',
        String(Math.max(1, Number(syncMinutes) || 15)),
        '--upcoming',
        String(Math.max(1, Number(upcoming) || 3)),
    ];
    if (force) args.push('--force');
    return args;
}

export function buildNotesWriteArgs({account = 'local', dateKey, text, uid = 'new', upcoming = 3} = {}) {
    const acc = String(account || '').trim() || 'local';
    const up = String(Math.max(1, Number(upcoming) || 3));
    const body = String(text ?? '');
    if (!body.trim()) {
        const args = ['delete', acc, String(dateKey)];
        if (uid) args.push('--uid', String(uid));
        args.push('--upcoming', up);
        return args;
    }
    const args = ['set', acc, String(dateKey), encodeBase64Utf8(body)];
    if (uid) args.push('--uid', String(uid));
    args.push('--upcoming', up);
    return args;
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
