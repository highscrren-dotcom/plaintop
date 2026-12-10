// Pure JS MPRIS2 state selector and Pango markup formatter (GJS and Node safe).
import {fitParts, progressBar, span} from './format.js';

export function formatIdentity(rawName, mode = 0) {
    const raw = String(rawName || '').trim();
    const m = Number(mode) || 0;
    if (m === 2 || m === 3) return '';
    if (m === 1 && raw.length > 0) {
        const cleaned = raw.replace(/^Mozilla\s+/i, '').replace(/^Google\s+/i, '').trim();
        return cleaned.length > 0 ? cleaned : raw;
    }
    return raw;
}

export function pickPlayer(players, filter = '') {
    if (!Array.isArray(players) || players.length === 0) return null;
    const want = String(filter || '').trim().toLowerCase();
    if (want.length > 0) {
        for (const p of players) {
            const hay = `${p.identity || ''} ${p.desktopEntry || ''} ${p.busName || ''}`.toLowerCase();
            if (hay.includes(want)) return p;
        }
    }
    const playing = players.find(p => p.playbackStatus === 'Playing');
    if (playing) return playing;
    const paused = players.find(p => p.playbackStatus === 'Paused');
    if (paused) return paused;
    return players[0];
}

export function formatDuration(seconds, showHours = false) {
    const s = Math.max(0, Math.round(Number(seconds) || 0));
    const h = Math.floor(s / 3600);
    const m = Math.floor((s % 3600) / 60);
    const sec = s % 60;
    const head = (showHours || h > 0) ? `${h}:${String(m).padStart(2, '0')}` : String(m);
    return `${head}:${String(sec).padStart(2, '0')}`;
}

function renderFitted(parts, columns, colors) {
    return fitParts(parts, columns).map(p => {
        const hex = p.role === 'accent'
            ? colors.accent
            : (p.role === 'dim' ? colors.dim : (p.role === 'value' ? colors.value : colors.fg));
        return span(p.text, hex);
    }).join('');
}

export function formatPlayer(player, options = {}) {
    const _ = options.gettext || (s => s);
    const columns = Math.max(20, Number(options.columns) || 44);
    const playerNameMode = Number(options.playerNameMode) || 0;
    const showAlbum = options.showAlbum !== false;
    const showControls = options.showControls !== false;
    const styleSpec = options.styleSpec || {};
    const c = options.colors || {
        fg: '#C8CCD4',
        accent: '#E05561',
        dim: '#6B7280',
        value: '#8FB6E0',
    };

    const barMode = String(styleSpec.barMode || 'text');
    const isStyledBar = barMode === 'block' || barMode === 'hash';
    const fillCh = isStyledBar ? (styleSpec.barFillChar || '/') : '/';
    const emptyCh = isStyledBar ? (styleSpec.barEmptyChar || ' ') : ' ';

    const header = _('NOW PLAYING');
    if (!player) {
        const noPlayer = _('no player');
        return {
            markup: renderFitted([{text: header, role: 'fg'}, {text: `  ${noPlayer}`, role: 'dim'}], columns, c),
            active: false,
            playing: false,
            paused: false,
            canPrevious: false,
            canNext: false,
            canPlay: false,
            canPause: false,
        };
    }

    const lines = [];
    const identity = formatIdentity(player.identity || player.busName || '', playerNameMode);
    if (playerNameMode !== 3) {
        const hdrParts = identity.length > 0
            ? [{text: header, role: 'fg'}, {text: `  ${identity}`, role: 'dim'}]
            : [{text: header, role: 'fg'}];
        lines.push(renderFitted(hdrParts, columns, c));
    }

    const artist = String(player.artist || '').trim();
    const track = String(player.track || '').trim();
    const album = String(player.album || '').trim();

    if (artist && track) {
        lines.push(renderFitted([{text: `${artist} — `, role: 'fg'}, {text: track, role: 'accent'}], columns, c));
    } else if (track) {
        lines.push(renderFitted([{text: track, role: 'accent'}], columns, c));
    } else if (artist) {
        lines.push(renderFitted([{text: artist, role: 'fg'}], columns, c));
    }

    if (showAlbum && album) {
        lines.push(renderFitted([{text: album, role: 'dim'}], columns, c));
    }

    const status = String(player.playbackStatus || 'Stopped');
    const playing = status === 'Playing';
    const paused = status === 'Paused';

    if (!playing && !paused) {
        lines.push(renderFitted([{text: _('stopped'), role: 'dim'}], columns, c));
        return {
            markup: lines.join('\n'),
            active: true,
            playing: false,
            paused: false,
            canPrevious: Boolean(player.canPrevious),
            canNext: Boolean(player.canNext),
            canPlay: Boolean(player.canPlay),
            canPause: Boolean(player.canPause),
        };
    }

    const lenSec = Math.max(0, Number(player.lengthSec) || 0);
    const posSec = Math.max(0, Math.min(lenSec || Infinity, Number(player.positionSec) || 0));
    const note = (paused && !showControls) ? `  ${_('paused')}` : '';

    const timeParts = [];
    if (lenSec > 0) {
        const hours = Math.round(lenSec) >= 3600;
        const total = formatDuration(lenSec, hours);
        const elapsed = formatDuration(posSec, hours).padStart(total.length, ' ');
        const timeStr = `${elapsed} / ${total}`;
        const barW = columns - 2 - timeStr.length - note.length;
        const pct = Math.max(0, Math.min(100, (posSec * 100) / lenSec));
        const barText = barW > 0 ? `${progressBar(pct, fillCh, emptyCh, barW)}  ` : '';
        timeParts.push({text: barText, role: 'fg'});
        timeParts.push({text: timeStr, role: 'value'});
    } else {
        timeParts.push({text: formatDuration(posSec, Math.round(posSec) >= 3600), role: 'value'});
    }
    if (note.length > 0) {
        timeParts.push({text: note, role: 'dim'});
    }
    lines.push(renderFitted(timeParts, columns, c));

    return {
        markup: lines.join('\n'),
        active: true,
        playing,
        paused,
        canPrevious: Boolean(player.canPrevious),
        canNext: Boolean(player.canNext),
        canPlay: Boolean(player.canPlay),
        canPause: Boolean(player.canPause),
    };
}
