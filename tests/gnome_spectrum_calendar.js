import Gio from 'gi://Gio';
import GLib from 'gi://GLib';

import {
    buildNotesDoc,
    dayKey,
    formatCalendar,
    isoWeek,
    parseIcsText,
    parseNoteHead,
    resolveFirstDay,
    serializeNoteIcs,
} from '../gnome/plaintop@s1dd1.org/core/calendar_format.js';
import {loadLocalNotes, writeLocalNote} from '../gnome/plaintop@s1dd1.org/core/local_notes.js';
import {
    bandRatio,
    blendRgb,
    computeBarGeometry,
    parseBandsResponse,
    pollIntervalMs,
    smoothLevels,
    spectrumCanvasSize,
} from '../gnome/plaintop@s1dd1.org/core/spectrum_math.js';
import {hexToRgba, resolveTheme} from '../gnome/plaintop@s1dd1.org/core/theme.js';

const log = typeof print === 'function' ? print : console.log;
function check(condition, message) {
    if (!condition) throw new Error(message);
}

// ── Spectrum math ──────────────────────────────────────────────────────────────
const parsed = parseBandsResponse('0,250,500,1000', 4);
check(parsed !== null && parsed.levels.length === 4 && parsed.peak === 1, 'parseBandsResponse basic');
check(Math.abs(parsed.levels[1] - 0.25) < 1e-6 && parsed.levels[3] === 1, 'parseBandsResponse scales 0..1000');
check(parseBandsResponse('100,200', 4) === null, 'parseBandsResponse rejects short responses');
check(parseBandsResponse('100,abc,300,400', 4) === null, 'parseBandsResponse rejects non-numbers');

const rev = parseBandsResponse('100,200,300,400', 4, {reverse: true});
check(Math.abs(rev.levels[0] - 0.4) < 1e-6 && Math.abs(rev.levels[3] - 0.1) < 1e-6, 'reverse flips bands');

const mir = parseBandsResponse('100,200,300,400,500,600', 6, {mirror: true});
check(Math.abs(mir.levels[0] - mir.levels[5]) < 1e-6 && Math.abs(mir.levels[1] - mir.levels[4]) < 1e-6, 'mirror is symmetric');

check(bandRatio(0, 6, true, false) === 0 && bandRatio(2, 6, true, false) === 1, 'mirror bandRatio peaks at center');

const sm1 = smoothLevels([0, 1], [1, 0], 50, 50);
check(sm1[0] > 0.5 && sm1[0] < 0.8 && sm1[1] > 0.2 && sm1[1] < 0.5, 'EMA moves partially toward target');
const smSnap = smoothLevels([0.1, 0.2], [0.9, 0.4], 16, 0);
check(Math.abs(smSnap[0] - 0.9) < 1e-6 && Math.abs(smSnap[1] - 0.4) < 1e-6, 'smoothMs=0 snaps immediately');
const smZero = smoothLevels([1e-6], [0], 100, 70);
check(smZero[0] === 0, 'tiny decaying tail snaps to exact zero');

const ringSize = spectrumCanvasSize({layout: 0, bars: 64, radius: 100, minLength: 10, maxLength: 50, thickness: 4});
check(ringSize.isRing && ringSize.width === ringSize.height && ringSize.width === 328, 'ring canvas size matches diameter');
const lineSize = spectrumCanvasSize({layout: 1, bars: 10, thickness: 4, spacing: 2, minLength: 6, maxLength: 100});
check(!lineSize.isRing && lineSize.width === 60 && lineSize.height === 110, 'line canvas size matches bar span');

// Solid bars across all 3 growth modes
const barOut = computeBarGeometry(0.5, {layout: 0, radius: 100, minLength: 10, maxLength: 90, thickness: 4, element: 0, growth: 0});
check(barOut.length === 1 && Math.abs(barOut[0].h - 55) < 1e-6 && Math.abs(barOut[0].y - -155) < 1e-6, 'solid bar outward/up geometry');
const barIn = computeBarGeometry(0.5, {layout: 0, radius: 100, minLength: 10, maxLength: 90, thickness: 4, element: 0, growth: 1});
check(barIn.length === 1 && Math.abs(barIn[0].y - -100) < 1e-6, 'solid bar inward/down geometry');
const barBoth = computeBarGeometry(0.5, {layout: 0, radius: 100, minLength: 10, maxLength: 90, thickness: 4, element: 0, growth: 2});
check(barBoth.length === 1 && Math.abs(barBoth[0].y - -(100 + 27.5)) < 1e-6, 'solid bar both-ways geometry');

// Segmented blocks across all 3 growth modes
const blkOpts = {layout: 1, minLength: 0, maxLength: 40, thickness: 4, element: 1, blockSize: 6, blockGap: 4};
// reach=40, stepH=10 => 4 slots; level=0.5 => lit=2
const blkUp = computeBarGeometry(0.5, {...blkOpts, growth: 0});
const blkDn = computeBarGeometry(0.5, {...blkOpts, growth: 1});
const blkSym = computeBarGeometry(0.5, {...blkOpts, growth: 2});
check(blkUp.length === 2 && blkDn.length === 2 && blkSym.length === 2, 'segmented ladder counts lit blocks');
check(blkUp[0].y > blkUp[1].y, 'growth=0 blocks climb upward (-y)');
check(blkDn[0].y < blkDn[1].y, 'growth=1 blocks grow downward (+y)');
// growth=2: slots=4, spanH=4*6+3*4=36, (reach-spanH)/2=2, centerStart=1 => k=1,2 at y=-8 and y=+2
check(Math.abs(blkSym[0].y + 8) < 1e-6 && Math.abs(blkSym[1].y - 2) < 1e-6, 'growth=2 blocks illuminate symmetrically from center');

const [rLo, gLo, bLo] = blendRgb('#FF0000', '', 0.5);
check(Math.abs(rLo - 1) < 1e-6 && gLo === 0 && bLo === 0, 'empty spectrumHigh keeps spectrumLow');
const [rMid, , bMid] = blendRgb('#FF0000', '#0000FF', 0.5);
check(rMid > 0.45 && rMid < 0.55 && bMid > 0.45 && bMid < 0.55, 'blendRgb interpolates low..high');

check(pollIntervalMs({relayUp: false, failCount: 3}) === 2000, 'relay backoff exponential');
check(pollIntervalMs({relayUp: false, failCount: 8}) === 5000, 'relay backoff caps at 5000 ms');
check(pollIntervalMs({relayUp: true, sounding: true, dataRate: 25}) === 40, 'active dataRate interval');
check(pollIntervalMs({relayUp: true, sounding: false, hideWhenQuiet: true, idleRate: 4}) === 250, 'idle idleRate interval');

// ── Theme palette integration for spectrum & calendar ──────────────────────────
const sTheme = resolveTheme({pluginId: 'org.s1dd1.plainspectrum', paletteId: 'amber', designStyle: 'glass'});
check(Boolean(sTheme.colors.spectrumLow) && Boolean(sTheme.colors.spectrumHigh), 'amber palette sets spectrum gradient');
const [hR, hG, hB, hA] = hexToRgba('#112233', 0.5);
check(hR > 0 && hG > 0 && hB > 0 && Math.abs(hA - 0.5) < 1e-6, 'hexToRgba converts hex + alpha');

const cTheme = resolveTheme({pluginId: 'org.s1dd1.plaincalendar', paletteId: 'catppuccin-mocha', designStyle: 'card'});
check(Boolean(cTheme.colors.today) && Boolean(cTheme.colors.note) && Boolean(cTheme.colors.holiday), 'calendar theme resolves special roles');

// ── Calendar formatter & RFC 5545 pure-JS .ics helpers ─────────────────────────
const sampleDate = new Date(2026, 11, 11); // 2026-12-11
check(dayKey(sampleDate) === '2026-12-11', 'dayKey zero-pads date');
check(isoWeek(new Date(2026, 0, 1)) === 1 && isoWeek(new Date(2026, 11, 28)) === 53, 'isoWeek handles year boundaries');
check(resolveFirstDay(0, 'en-US') === 7 && resolveFirstDay(0, 'ru-RU') === 1 && resolveFirstDay(6, 'en-US') === 6, 'resolveFirstDay follows locale or explicit setting');

const headTimed = parseNoteHead('14:30-15:15 Dentist');
check(headTimed.start?.[0] === 14 && headTimed.start?.[1] === 30 && headTimed.end?.[0] === 15 && headTimed.summary === 'Dentist', 'parseNoteHead timed range');
const headBang = parseNoteHead('!Buy milk');
check(headBang.bang === '!' && headBang.start === null && headBang.summary === 'Buy milk', 'parseNoteHead exclamation reminder');

const icsTimed = serializeNoteIcs('2026-12-11', '14:30 Standup, daily; team\\ops\nBring notes', {
    uid: 'plaincalendar-2026-12-11-abc123@test',
    hostname: 'test',
    nowDate: new Date('2026-12-11T10:00:00Z'),
});
check(icsTimed.includes('BEGIN:VEVENT') && icsTimed.includes('TRIGGER:-PT10M') && icsTimed.includes('Standup\\, daily\\; team\\\\ops'), 'serializeNoteIcs escapes and adds VALARM');
const parsedTimed = parseIcsText(icsTimed);
check(parsedTimed.length === 1 && parsedTimed[0].summary === 'Standup, daily; team\\ops' && parsedTimed[0].own === true, 'parseIcsText roundtrips escaped UTF-8 timed note');

const icsTodo = [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'BEGIN:VTODO',
    'UID:todo-1',
    'DUE;VALUE=DATE:20261212',
    'SUMMARY:Submit EGO v2',
    'STATUS:NEEDS-ACTION',
    'END:VTODO',
    'BEGIN:VTODO',
    'UID:todo-2',
    'DUE;VALUE=DATE:20261212',
    'SUMMARY:Old done task',
    'STATUS:COMPLETED',
    'END:VTODO',
    'END:VCALENDAR',
].join('\r\n');
const docTodo = buildNotesDoc(parseIcsText(icsTodo), sampleDate, 3);
check(docTodo.upcoming.length === 1 && docTodo.upcoming[0].summary === 'Submit EGO v2', 'buildNotesDoc excludes completed todos from upcoming');

const cal1 = formatCalendar(sampleDate, null, {
    months: 1,
    locale: 'en-US',
    firstDay: 1,
    styleSpec: {todayMode: 'brackets'},
    colors: cTheme.colors,
});
check(cal1.shownMonths.length === 1 && cal1.shownMonths[0][1] === 12, '1-month view targets December');
check(cal1.plainLines[0].includes('DECEMBER') && cal1.plainLines[0].includes('2026'), '1-month header prints DECEMBER 2026');
check(cal1.plainLines.some(l => l.includes('[11]')), 'brackets todayMode wraps day 11');
check(cal1.plainLines[1].trimStart().startsWith('mon'), 'firstDay=1 starts week on Monday');

const calInvert = formatCalendar(sampleDate, null, {
    months: 3,
    locale: 'en-US',
    styleSpec: {todayMode: 'invert'},
    colors: cTheme.colors,
});
check(calInvert.shownMonths.length === 3, '3-month view shows prev/cur/next');
check(calInvert.markup.includes('background='), 'invert todayMode renders Pango background badge');

const calUnderline = formatCalendar(sampleDate, null, {
    months: 1,
    locale: 'en-US',
    styleSpec: {todayMode: 'underline'},
    colors: cTheme.colors,
});
check(calUnderline.markup.includes('underline="single"'), 'underline todayMode renders Pango underline');

// ── End-to-end pure-GJS async local .ics roundtrip ────────────────────────────
function removeTree(dirFile) {
    try {
        const iter = dirFile.enumerate_children('standard::name,standard::type', Gio.FileQueryInfoFlags.NONE, null);
        let info;
        while ((info = iter.next_file(null)) !== null) {
            const child = dirFile.get_child(info.get_name());
            if (info.get_file_type() === Gio.FileType.DIRECTORY) removeTree(child);
            else child.delete(null);
        }
        iter.close(null);
        dirFile.delete(null);
    } catch (_) {}
}

function runAsync(promise) {
    const loop = new GLib.MainLoop(null, false);
    let result;
    let failure = null;
    promise.then(
        val => {
            result = val;
            loop.quit();
        },
        err => {
            failure = err;
            loop.quit();
        }
    );
    loop.run();
    if (failure) throw failure;
    return result;
}

const tmpRoot = GLib.dir_make_tmp('plaintop-gnome-cal-XXXXXX');
try {
    const notesDir = GLib.build_filenamev([tmpRoot, 'plaincalendar', 'notes']);
    const missing = runAsync(loadLocalNotes(null, {upcoming: 3, dirPath: notesDir}));
    check(missing.upcoming.length === 0 && Object.keys(missing.days).length === 0, 'missing notes dir returns empty doc');

    const todayStr = dayKey(new Date());
    const written = runAsync(writeLocalNote(todayStr, '!Встреча команды\nОбсудить релиз', null, {
        upcoming: 3,
        dirPath: notesDir,
    }));
    check(Boolean(written.days[todayStr]?.length), 'local_notes stores UTF-8 note for today');
    check(written.upcoming.some(u => u.summary === 'Встреча команды'), 'local_notes exposes upcoming event');

    const reloaded = runAsync(loadLocalNotes(null, {upcoming: 3, dirPath: notesDir}));
    check(reloaded.upcoming.some(u => u.summary === 'Встреча команды'), 'local_notes reloads saved .ics file');

    const withNotes = formatCalendar(new Date(), reloaded, {
        months: 1,
        locale: 'en-US',
        notesOn: true,
        upcoming: 3,
        colors: cTheme.colors,
    });
    check(withNotes.upcomingCount >= 1 && withNotes.plainLines.some(l => l.includes('Встреча команды')), 'calendar renders UTF-8 note from local_notes.js');
} finally {
    removeTree(Gio.File.new_for_path(tmpRoot));
}

log('GNOME spectrum & calendar: OK');
