import {
    formatDuration,
    formatIdentity,
    formatPlayer,
    pickPlayer,
} from '../gnome/plaintop@s1dd1.org/core/player_format.js';
import {resolveTheme} from '../gnome/plaintop@s1dd1.org/core/theme.js';
import {
    conditionText,
    formatTemp,
    formatWeather,
    formatWind,
    sourceAttribution,
    windCompass,
} from '../gnome/plaintop@s1dd1.org/core/weather_format.js';
import * as Icons from '../gnome/plaintop@s1dd1.org/shared/weather_icons.js';
import * as Sources from '../gnome/plaintop@s1dd1.org/shared/weather_sources.js';

const log = typeof print === 'function' ? print : console.log;
function check(condition, message) {
    if (!condition) throw new Error(message);
}

// ── Player formatter & identity modes ──────────────────────────────────────────
check(formatIdentity('Mozilla LibreWolf', 0) === 'Mozilla LibreWolf', 'mode 0 keeps raw identity');
check(formatIdentity('Mozilla LibreWolf', 1) === 'LibreWolf', 'mode 1 strips Mozilla prefix');
check(formatIdentity('Google Chrome', 1) === 'Chrome', 'mode 1 strips Google prefix');
check(formatIdentity('Spotify', 2) === '' && formatIdentity('Spotify', 3) === '', 'modes 2 & 3 hide name');
check(formatDuration(125, false) === '2:05' && formatDuration(3665, true) === '1:01:05', 'duration format');

const players = [
    {busName: 'org.mpris.MediaPlayer2.vlc', identity: 'VLC media player', desktopEntry: 'vlc', playbackStatus: 'Paused'},
    {busName: 'org.mpris.MediaPlayer2.spotify', identity: 'Spotify', desktopEntry: 'spotify', playbackStatus: 'Playing'},
];
check(pickPlayer(players, '').identity === 'Spotify', 'auto picks active Playing player');
check(pickPlayer(players, 'vlc').identity === 'VLC media player', 'filter matches desktopEntry');
check(pickPlayer([], '') === null, 'empty player list returns null');

const pTheme = resolveTheme({pluginId: 'org.s1dd1.plainplayer', paletteId: 'nord', designStyle: 'terminal'});
const idleVm = formatPlayer(null, {colors: pTheme.colors, styleSpec: pTheme.styleSpec});
check(!idleVm.active && idleVm.markup.includes('no player'), 'idle renders no player');

const activeVm = formatPlayer({
    identity: 'Mozilla LibreWolf',
    artist: 'The Pillows',
    track: 'Ride on Shooting Star',
    album: 'FLCL OST',
    playbackStatus: 'Playing',
    lengthSec: 180,
    positionSec: 90,
    canPrevious: true,
    canNext: true,
    canPause: true,
}, {
    playerNameMode: 1,
    columns: 44,
    colors: pTheme.colors,
    styleSpec: pTheme.styleSpec,
});
check(activeVm.active && activeVm.playing, 'active playing flags');
check(activeVm.markup.includes('LibreWolf') && !activeVm.markup.includes('Mozilla'), 'mode 1 cleaned identity in markup');
check(activeVm.markup.includes('Ride on Shooting Star') && activeVm.markup.includes('FLCL OST'), 'renders track & album');
check(activeVm.markup.includes('1:30 / 3:00'), 'renders progress timestamps');

const hdrOff = formatPlayer({
    identity: 'Spotify',
    track: 'Track',
    playbackStatus: 'Paused',
    lengthSec: 60,
    positionSec: 10,
}, {playerNameMode: 3, showControls: false, colors: pTheme.colors});
check(!hdrOff.markup.includes('NOW PLAYING') && hdrOff.markup.includes('paused'), 'mode 3 hides header & shows paused note');

// ── Weather sources, icons, and formatter ──────────────────────────────────────
check(Sources.ids.length === 4, 'generated weather_sources exposes 4 providers');
check(Icons.forCode(0) === 'clear' && Icons.forCode(95) === 'thunder', 'generated weather_icons maps WMO codes');
check(conditionText(96) === 'thunderstorm with hail', 'conditionText translates WMO 96');
check(windCompass(225) === 'SW' && formatTemp(20, 3) === '68°F' && formatWind(36, 2) === '10 m/s', 'units and compass');
check(sourceAttribution('met-no') === 'Weather data from MET Norway', 'MET Norway attribution');

const om = Sources.openMeteo.parse({
    current: {
        temperature_2m: 18.4,
        apparent_temperature: 17.0,
        weather_code: 2,
        wind_speed_10m: 14.4,
        wind_direction_10m: 90,
        relative_humidity_2m: 62,
    },
    daily: {
        time: ['2026-12-10', '2026-12-11'],
        temperature_2m_min: [10, 12],
        temperature_2m_max: [20, 21],
        weather_code: [2, 61],
        precipitation_probability_max: [15, 70],
    },
}, 2, {});
check(Sources.valid(om), 'Open-Meteo sample parses cleanly');

const wTheme = resolveTheme({pluginId: 'org.s1dd1.plainweather', paletteId: 'stock', designStyle: 'card'});
const wVm = formatWeather(om, {
    place: 'Berlin',
    guessed: true,
    unitMode: 1,
    days: 2,
    sourceId: 'open-meteo',
    colors: wTheme.colors,
    styleSpec: wTheme.styleSpec,
});
check(wVm.textMarkup.includes('WEATHER') && wVm.textMarkup.includes('Berlin') && wVm.textMarkup.includes('time zone'), 'weather header');
check(wVm.textMarkup.includes('18°C') && wVm.textMarkup.includes('partly cloudy') && wVm.textMarkup.includes('70%'), 'current & daily weather');
check(wVm.textMarkup.includes('Open-Meteo.com'), 'weather attribution');
check(wVm.iconText.split('\n').length === Icons.HEIGHT, 'ASCII weather icon lines match 24 rows');

const missingKeyVm = formatWeather(null, {missingKey: true, colors: wTheme.colors});
check(missingKeyVm.textMarkup.includes('API key') && missingKeyVm.iconText === '', 'missing key notice');

log('GNOME player & weather: OK');
