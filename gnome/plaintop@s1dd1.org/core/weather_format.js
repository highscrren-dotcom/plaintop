// Pure JS weather units, WMO descriptions, and Pango markup formatter (GJS and Node safe).
import {ICONS, forCode} from '../shared/weather_icons.js';
import {fitParts, span} from './format.js';

const N_ = s => s;

const WMO_WORDS = {
    0: N_('clear'),
    1: N_('mostly clear'),
    2: N_('partly cloudy'),
    3: N_('overcast'),
    45: N_('fog'),
    48: N_('rime fog'),
    51: N_('light drizzle'),
    53: N_('drizzle'),
    55: N_('heavy drizzle'),
    56: N_('freezing drizzle'),
    57: N_('heavy freezing drizzle'),
    61: N_('light rain'),
    63: N_('rain'),
    65: N_('heavy rain'),
    66: N_('freezing rain'),
    67: N_('heavy freezing rain'),
    71: N_('light snow'),
    73: N_('snow'),
    75: N_('heavy snow'),
    77: N_('snow grains'),
    80: N_('light showers'),
    81: N_('showers'),
    82: N_('heavy showers'),
    85: N_('snow showers'),
    86: N_('heavy snow showers'),
    95: N_('thunderstorm'),
    96: N_('thunderstorm with hail'),
    99: N_('thunderstorm with heavy hail'),
};

const COMPASS = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
const FALLBACK_DAYS = ['sun', 'mon', 'tue', 'wed', 'thu', 'fri', 'sat'];

export function conditionText(code, gettextFn = s => s) {
    if (code === null || code === undefined || code === '') return '—';
    const word = WMO_WORDS[Number(code)];
    return word ? gettextFn(word) : '—';
}

export function windCompass(deg) {
    if (deg === null || deg === undefined || !Number.isFinite(Number(deg))) return '';
    const idx = Math.round((((Number(deg) % 360) + 360) % 360) / 45) % 8;
    return COMPASS[idx];
}

export function formatTemp(tempC, unitMode = 1) {
    if (tempC === null || tempC === undefined || !Number.isFinite(Number(tempC))) return '—';
    const c = Number(tempC);
    if (unitMode === 3) return `${Math.round(c * 9 / 5 + 32)}°F`;
    return `${Math.round(c)}°C`;
}

export function formatWind(kmh, unitMode = 1) {
    if (kmh === null || kmh === undefined || !Number.isFinite(Number(kmh))) return null;
    const k = Number(kmh);
    if (unitMode === 2) return `${Math.round(k / 3.6)} m/s`;
    if (unitMode === 3) return `${Math.round(k * 0.621371)} mph`;
    return `${Math.round(k)} km/h`;
}

export function sourceAttribution(sourceId, _ = s => s) {
    switch (sourceId) {
    case 'met-no':
        return _('Weather data from MET Norway');
    case 'weatherapi':
        return _('Powered by WeatherAPI.com');
    case 'visual-crossing':
        return _('Weather data provided by Visual Crossing');
    default:
        return _('Weather data by Open-Meteo.com');
    }
}

export function weekdayLabel(isoDate, locale) {
    const p = String(isoDate || '').split('-');
    if (p.length !== 3) return String(isoDate || '');
    const d = new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]));
    try {
        return new Intl.DateTimeFormat(locale || undefined, {weekday: 'short'})
            .format(d)
            .toLowerCase();
    } catch (_) {
        return FALLBACK_DAYS[d.getDay()] || String(isoDate);
    }
}

function renderFitted(parts, columns, colors) {
    return fitParts(parts, columns).map(p => {
        const hex = p.role === 'accent'
            ? colors.accent
            : (p.role === 'dim' ? colors.dim : (p.role === 'value' ? colors.value : colors.fg));
        return span(p.text, hex);
    }).join('');
}

export function formatWeather(weather, options = {}) {
    const _ = options.gettext || (s => s);
    const columns = Math.max(24, Number(options.columns) || 48);
    const unitMode = Number(options.unitMode) > 0 ? Number(options.unitMode) : 1;
    const days = Math.max(1, Number(options.days) || 3);
    const showIcon = options.showIcon !== false;
    const showAttribution = options.showAttribution !== false;
    const sourceId = options.sourceId || 'open-meteo';
    const place = String(options.place || '').trim();
    const guessed = Boolean(options.guessed);
    const offline = Boolean(options.offline);
    const badKey = Boolean(options.badKey);
    const styleSpec = options.styleSpec || {};
    const c = options.colors || {
        fg: '#C8CCD4',
        accent: '#E05561',
        dim: '#6B7280',
        value: '#8FB6E0',
    };

    if (options.missingLocation) {
        return {
            textMarkup: renderFitted([{text: _('set a location in extension settings'), role: 'dim'}], columns, c),
            iconText: '',
        };
    }
    if (options.missingKey) {
        return {
            textMarkup: renderFitted([{text: _('set the API key in extension settings'), role: 'dim'}], columns, c),
            iconText: '',
        };
    }

    const lines = [];
    let tail = place ? `  ${place}` : '';
    if (guessed && place) tail += ` · ${_('time zone')}`;
    if (offline) tail += ` · ${_('offline')}`;
    if (badKey) tail += ` · ${_('bad key')}`;

    lines.push(renderFitted([
        {text: _('WEATHER'), role: 'fg'},
        {text: tail, role: 'dim'},
    ], columns, c));

    if (!weather || !weather.current) {
        lines.push(renderFitted([{text: _('no data yet'), role: 'dim'}], columns, c));
        return {textMarkup: lines.join('\n'), iconText: ''};
    }

    const cur = weather.current;
    const tempStr = formatTemp(cur.temp, unitMode);
    const condStr = conditionText(cur.code, _);
    const headLen = Array.from(`${tempStr} ${condStr}`).length;

    const details = [];
    if (cur.feels !== null && cur.feels !== undefined) {
        details.push(`${_('feels')} ${formatTemp(cur.feels, unitMode)}`);
    }
    const windStr = formatWind(cur.wind, unitMode);
    if (windStr) {
        const dir = windCompass(cur.windDir);
        details.push(`${_('wind')} ${windStr}${dir ? ' ' + dir : ''}`);
    }
    if (cur.humidity !== null && cur.humidity !== undefined) {
        details.push(`${Math.round(Number(cur.humidity))}%`);
    }

    let detailText = details.join('  ');
    if (detailText.length > 0 && headLen + 2 + Array.from(detailText).length > columns) {
        const compact = [];
        if (windStr) {
            const dir = windCompass(cur.windDir);
            compact.push(`${windStr}${dir ? ' ' + dir : ''}`);
        }
        if (cur.humidity !== null && cur.humidity !== undefined) {
            compact.push(`${Math.round(Number(cur.humidity))}%`);
        }
        detailText = compact.join(' ');
    }

    const curParts = [
        {text: tempStr, role: 'accent'},
        {text: ` ${condStr}`, role: 'fg'},
    ];
    if (detailText.length > 0) {
        curParts.push({text: `  ${detailText}`, role: 'dim'});
    }
    lines.push(renderFitted(curParts, columns, c));

    const ruleChar = Array.from(String(styleSpec.ruleChar || '-'))[0] || '-';
    lines.push(span(ruleChar.repeat(Math.min(columns, 36)), c.dim));

    const daily = Array.isArray(weather.daily) ? weather.daily.slice(0, days) : [];
    const rows = daily.map(d => ({
        day: weekdayLabel(d.date, options.locale),
        lo: formatTemp(d.min, unitMode),
        hi: formatTemp(d.max, unitMode),
        cond: conditionText(d.code, _),
        pop: (d.pop === null || d.pop === undefined) ? '' : `${Math.round(Number(d.pop))}%`,
    }));

    const dayW = Math.max(0, ...rows.map(r => Array.from(r.day).length));
    const loW = Math.max(0, ...rows.map(r => Array.from(r.lo).length));
    const hiW = Math.max(0, ...rows.map(r => Array.from(r.hi).length));

    for (const r of rows) {
        const rowParts = [
            {text: `${r.day.padEnd(dayW, ' ')}  `, role: 'dim'},
            {text: r.lo.padStart(loW, ' '), role: 'value'},
            {text: '..', role: 'dim'},
            {text: `${r.hi.padStart(hiW, ' ')}  `, role: 'accent'},
            {text: r.cond, role: 'fg'},
        ];
        if (r.pop) {
            rowParts.push({text: `  ${r.pop}`, role: 'dim'});
        }
        lines.push(renderFitted(rowParts, columns, c));
    }

    if (showAttribution) {
        lines.push(renderFitted([{text: sourceAttribution(sourceId, _), role: 'dim'}], columns, c));
    }

    let iconText = '';
    if (showIcon) {
        const iconId = forCode(cur.code);
        if (iconId && Array.isArray(ICONS[iconId])) {
            iconText = ICONS[iconId].join('\n');
        }
    }

    return {
        textMarkup: lines.join('\n'),
        iconText,
    };
}
