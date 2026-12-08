.pragma library

// Shared dynamic color adaptation engine for Plain widgets.
// Supports four modes:
//   - "static":    user-selected palette/colors unchanged
//   - "adaptive":  preserve user palette hues while guaranteeing WCAG contrast against
//                  the composited background behind the widget (or card surface)
//   - "wallpaper": derive cohesive card + ink + accent scheme from dominant/secondary
//                  wallpaper clusters with local contrast polarity & anti-clash guards
//   - "accent":    build an analogous/triadic scheme around KDE's system accent color
//                  with background polarity and contrast guarantees

function trTag(ctx, text) { return text }

var MODES = [
    {
        id: "static",
        name: trTag("color mode name", "Manual Palette"),
        hint: trTag("color mode hint", "Use the chosen palette or custom colors directly without wallpaper sampling.")
    },
    {
        id: "adaptive",
        name: trTag("color mode name", "Adaptive Contrast"),
        hint: trTag("color mode hint", "Keep palette hues while adjusting brightness and contrast to stay readable over the wallpaper.")
    },
    {
        id: "wallpaper",
        name: trTag("color mode name", "Wallpaper Palette"),
        hint: trTag("color mode hint", "Extract harmonious colors from the wallpaper with local light/dark polarity and contrast protection.")
    },
    {
        id: "accent",
        name: trTag("color mode name", "System Accent"),
        hint: trTag("color mode hint", "Derive a balanced palette from the KDE Plasma accent color aligned with the background.")
    }
]

function modeById(id) {
    for (var i = 0; i < MODES.length; i++) {
        if (MODES[i].id === id) return MODES[i]
    }
    return MODES[0]
}

function clamp(v, lo, hi) {
    return v < lo ? lo : (v > hi ? hi : v)
}

function parseHex(input, fallback) {
    var fb = fallback || [200, 204, 212]
    if (input && typeof input === "object" && typeof input.r === "number") {
        return [
            clamp(Math.round(input.r * 255), 0, 255),
            clamp(Math.round(input.g * 255), 0, 255),
            clamp(Math.round(input.b * 255), 0, 255)
        ]
    }
    if (typeof input !== "string") return fb.slice()
    var s = input.trim()
    if (!s.length) return fb.slice()
    if (s.charAt(0) === "#") s = s.slice(1)
    if (s.length === 8) s = s.slice(2)
    if (s.length === 3 || s.length === 4) {
        if (s.length === 4) s = s.slice(1)
        s = s.charAt(0) + s.charAt(0) + s.charAt(1) + s.charAt(1) + s.charAt(2) + s.charAt(2)
    }
    if (s.length !== 6) return fb.slice()
    var n = parseInt(s, 16)
    if (isNaN(n)) return fb.slice()
    return [(n >> 16) & 255, (n >> 8) & 255, n & 255]
}

function _hex2(n) {
    var c = clamp(Math.round(n), 0, 255).toString(16).toUpperCase()
    return c.length < 2 ? "0" + c : c
}

function toHex(rgbOrColor) {
    var rgb = Array.isArray(rgbOrColor) ? rgbOrColor : parseHex(rgbOrColor)
    return "#" + _hex2(rgb[0]) + _hex2(rgb[1]) + _hex2(rgb[2])
}

function blend(bgRgb, fgRgb, alpha) {
    var a = clamp(Number(alpha) || 0, 0, 1)
    var inv = 1 - a
    return [
        Math.round(bgRgb[0] * inv + fgRgb[0] * a),
        Math.round(bgRgb[1] * inv + fgRgb[1] * a),
        Math.round(bgRgb[2] * inv + fgRgb[2] * a)
    ]
}

function rgbToHsl(rgb) {
    var r = clamp(rgb[0], 0, 255) / 255
    var g = clamp(rgb[1], 0, 255) / 255
    var b = clamp(rgb[2], 0, 255) / 255
    var max = Math.max(r, g, b)
    var min = Math.min(r, g, b)
    var l = (max + min) / 2
    var h = 0
    var s = 0
    if (max !== min) {
        var d = max - min
        s = l > 0.5 ? d / (2 - max - min) : d / (max + min)
        if (max === r) h = (g - b) / d + (g < b ? 6 : 0)
        else if (max === g) h = (b - r) / d + 2
        else h = (r - g) / d + 4
        h *= 60
    }
    return { h: (h + 360) % 360, s: s, l: l }
}

function _hue2rgb(p, q, t) {
    var tt = t
    if (tt < 0) tt += 1
    if (tt > 1) tt -= 1
    if (tt < 1 / 6) return p + (q - p) * 6 * tt
    if (tt < 1 / 2) return q
    if (tt < 2 / 3) return p + (q - p) * (2 / 3 - tt) * 6
    return p
}

function hslToRgb(h, s, l) {
    var hh = (((Number(h) || 0) % 360) + 360) % 360 / 360
    var ss = clamp(s, 0, 1)
    var ll = clamp(l, 0, 1)
    if (ss === 0) {
        var v = Math.round(ll * 255)
        return [v, v, v]
    }
    var q = ll < 0.5 ? ll * (1 + ss) : ll + ss - ll * ss
    var p = 2 * ll - q
    return [
        Math.round(_hue2rgb(p, q, hh + 1 / 3) * 255),
        Math.round(_hue2rgb(p, q, hh) * 255),
        Math.round(_hue2rgb(p, q, hh - 1 / 3) * 255)
    ]
}

function hueDist(h1, h2) {
    var d = Math.abs((((h1 - h2) % 360) + 360) % 360)
    return d > 180 ? 360 - d : d
}

function _lin(c) {
    var s = clamp(c, 0, 255) / 255
    return s <= 0.04045 ? s / 12.92 : Math.pow((s + 0.055) / 1.055, 2.4)
}

function relLum(rgb) {
    return 0.2126 * _lin(rgb[0]) + 0.7152 * _lin(rgb[1]) + 0.0722 * _lin(rgb[2])
}

function contrastRatio(rgb1, rgb2) {
    var l1 = relLum(rgb1)
    var l2 = relLum(rgb2)
    var hi = l1 > l2 ? l1 : l2
    var lo = l1 > l2 ? l2 : l1
    return (hi + 0.05) / (lo + 0.05)
}

// Quantized pixel-cluster + luminance-spread analysis for either a whole image or a cropped rect.
function analyzePixels(rgba, width, height) {
    return analyzeRegion(rgba, width, height, 0, 0, width, height)
}

function analyzeRegion(rgba, imgW, imgH, x0, y0, x1, y1) {
    if (!rgba || imgW <= 0 || imgH <= 0) return null
    var rx0 = clamp(Math.floor(x0), 0, imgW - 1)
    var ry0 = clamp(Math.floor(y0), 0, imgH - 1)
    var rx1 = clamp(Math.ceil(x1), rx0 + 1, imgW)
    var ry1 = clamp(Math.ceil(y1), ry0 + 1, imgH)

    var hist = []
    for (var b = 0; b < 64; b++) hist.push(0)

    // 18 hue bins * 3 lightness bands (0..53) + 2 neutral buckets (54=dark, 55=light)
    var bins = []
    for (var bi = 0; bi < 56; bi++) bins.push({ w: 0, r: 0, g: 0, b: 0, count: 0 })

    var count = 0
    var sumR = 0
    var sumG = 0
    var sumB = 0
    var sumLum = 0
    var lumTable = []
    for (var i = 0; i < 256; i++) lumTable.push(_lin(i))

    for (var y = ry0; y < ry1; y++) {
        var rowOff = y * imgW * 4
        for (var x = rx0; x < rx1; x++) {
            var idx = rowOff + x * 4
            var a = rgba[idx + 3]
            if (a === undefined || a < 16) continue
            var r = rgba[idx]
            var g = rgba[idx + 1]
            var bl = rgba[idx + 2]
            if (a < 250) {
                var af = a / 255
                r = Math.round(r * af)
                g = Math.round(g * af)
                bl = Math.round(bl * af)
            }
            var lum = 0.2126 * lumTable[r] + 0.7152 * lumTable[g] + 0.0722 * lumTable[bl]
            sumR += r
            sumG += g
            sumB += bl
            sumLum += lum
            count++

            var hIdx = clamp(Math.floor(lum * 63.999), 0, 63)
            hist[hIdx]++

            var maxC = Math.max(r, g, bl)
            var minC = Math.min(r, g, bl)
            var chroma = (maxC - minC) / 255
            var hsl = rgbToHsl([r, g, bl])
            var bucket
            var weight
            if (chroma < 0.08 || hsl.s < 0.14 || hsl.l < 0.06 || hsl.l > 0.94) {
                bucket = hsl.l > 0.52 ? 55 : 54
                weight = 0.45
            } else {
                var hBin = Math.floor(hsl.h / 20) % 18
                var lBand = hsl.l < 0.36 ? 0 : (hsl.l < 0.68 ? 1 : 2)
                bucket = hBin * 3 + lBand
                weight = 0.55 + hsl.s * 1.45
            }
            var entry = bins[bucket]
            entry.w += weight
            entry.r += r * weight
            entry.g += g * weight
            entry.b += bl * weight
            entry.count++
        }
    }

    if (count === 0) return null

    var avg = [
        Math.round(sumR / count),
        Math.round(sumG / count),
        Math.round(sumB / count)
    ]
    var luma = sumLum / count

    var target15 = count * 0.15
    var target85 = count * 0.85
    var cum = 0
    var p15 = luma
    var p85 = luma
    var got15 = false
    for (var hi = 0; hi < 64; hi++) {
        cum += hist[hi]
        if (!got15 && cum >= target15) {
            p15 = (hi + 0.5) / 64
            got15 = true
        }
        if (cum >= target85) {
            p85 = (hi + 0.5) / 64
            break
        }
    }
    var spread = Math.max(0, p85 - p15)

    var clusters = []
    for (var ci = 0; ci < bins.length; ci++) {
        var bn = bins[ci]
        if (bn.w <= 0 || bn.count === 0) continue
        var cRgb = [
            clamp(Math.round(bn.r / bn.w), 0, 255),
            clamp(Math.round(bn.g / bn.w), 0, 255),
            clamp(Math.round(bn.b / bn.w), 0, 255)
        ]
        var cHsl = rgbToHsl(cRgb)
        var cChroma = (Math.max(cRgb[0], cRgb[1], cRgb[2]) - Math.min(cRgb[0], cRgb[1], cRgb[2])) / 255
        clusters.push({
            rgb: cRgb,
            hex: toHex(cRgb),
            h: cHsl.h,
            s: cHsl.s,
            l: cHsl.l,
            chroma: cChroma,
            weight: bn.w,
            count: bn.count
        })
    }
    clusters.sort(function(a, b) { return b.weight - a.weight })

    // Merge visually close clusters while keeping distinct hue accents intact
    var merged = []
    for (var mi = 0; mi < clusters.length; mi++) {
        var cand = clusters[mi]
        var found = false
        for (var mj = 0; mj < merged.length; mj++) {
            var ex = merged[mj]
            var bothNeutral = (cand.chroma < 0.08 || cand.s < 0.14) && (ex.chroma < 0.08 || ex.s < 0.14)
            var closeChroma = cand.chroma >= 0.08 && ex.chroma >= 0.08 &&
                cand.s >= 0.14 && ex.s >= 0.14 &&
                hueDist(cand.h, ex.h) < 24 && Math.abs(cand.l - ex.l) < 0.22
            if (bothNeutral && Math.abs(cand.l - ex.l) < 0.25 || closeChroma) {
                var tw = ex.weight + cand.weight
                var mRgb = [
                    Math.round((ex.rgb[0] * ex.weight + cand.rgb[0] * cand.weight) / tw),
                    Math.round((ex.rgb[1] * ex.weight + cand.rgb[1] * cand.weight) / tw),
                    Math.round((ex.rgb[2] * ex.weight + cand.rgb[2] * cand.weight) / tw)
                ]
                var mHsl = rgbToHsl(mRgb)
                ex.rgb = mRgb
                ex.hex = toHex(mRgb)
                ex.h = mHsl.h
                ex.s = mHsl.s
                ex.l = mHsl.l
                ex.chroma = (Math.max(mRgb[0], mRgb[1], mRgb[2]) - Math.min(mRgb[0], mRgb[1], mRgb[2])) / 255
                ex.weight = tw
                ex.count += cand.count
                found = true
                break
            }
        }
        if (!found) merged.push(cand)
    }
    merged.sort(function(a, b) { return b.weight - a.weight })

    var dom = merged.length > 0 ? merged[0] : (function() {
        var dh = rgbToHsl(avg)
        var dc = (Math.max(avg[0], avg[1], avg[2]) - Math.min(avg[0], avg[1], avg[2])) / 255
        return { rgb: avg, hex: toHex(avg), h: dh.h, s: dh.s, l: dh.l, chroma: dc, weight: 1, count: count }
    })()

    var domIsNeutral = dom.chroma < 0.10 || dom.s < 0.14
    var sec = null
    for (var si = 1; si < merged.length; si++) {
        var sCand = merged[si]
        if (sCand.chroma >= 0.12 && sCand.s >= 0.20 && (domIsNeutral || hueDist(sCand.h, dom.h) >= 32)) {
            if (sCand.weight >= dom.weight * 0.05) {
                sec = sCand
                break
            }
        }
    }

    return {
        avg: avg,
        luma: luma,
        p15: p15,
        p85: p85,
        spread: spread,
        isBright: luma > 0.52,
        isAchromatic: domIsNeutral,
        dominant: dom,
        secondary: sec,
        palette: merged.slice(0, 5)
    }
}

function surfaceAlpha(styleSpec, paperOpacity) {
    if (!styleSpec || !styleSpec.surface) return 0
    var baseOp = Number(styleSpec.surfaceOpacity)
    if (!(baseOp > 0)) return 0
    var pop = paperOpacity === undefined || paperOpacity === null ? 94 : clamp(Number(paperOpacity) || 0, 0, 100)
    return clamp(baseOp * (pop / 94), 0, 1)
}

function effectiveBg(sample, paperHex, styleSpec, paperOpacity, themeBgHex) {
    var paperRgb = parseHex(paperHex, [20, 24, 32])
    var alpha = surfaceAlpha(styleSpec, paperOpacity)
    var underRgb = sample ? sample.avg : parseHex(themeBgHex || paperHex, paperRgb)
    if (alpha >= 0.99) return paperRgb
    if (alpha <= 0.01) return underRgb
    return blend(underRgb, paperRgb, alpha)
}

function _searchLightness(h, s, bgRgb, targetRatio, goBrighter, lStart) {
    var lo = goBrighter ? lStart : 0.04
    var hi = goBrighter ? 0.98 : lStart
    var bestRgb = hslToRgb(h, s, goBrighter ? hi : lo)
    var bestL = goBrighter ? hi : lo
    var bestCr = contrastRatio(bestRgb, bgRgb)
    if (bestCr < targetRatio) {
        // Soften saturation toward crisp white/ink if full saturation still can't hit target
        var fallbackS = s * 0.32
        var fbRgb = hslToRgb(h, fallbackS, goBrighter ? 0.98 : 0.05)
        var fbCr = contrastRatio(fbRgb, bgRgb)
        if (fbCr > bestCr) {
            bestRgb = fbRgb
            bestCr = fbCr
        }
        return { rgb: bestRgb, cr: bestCr, delta: Math.abs(bestL - lStart) + 0.25, met: bestCr >= targetRatio }
    }
    for (var step = 0; step < 12; step++) {
        var mid = (lo + hi) / 2
        var cand = hslToRgb(h, s, mid)
        if (contrastRatio(cand, bgRgb) >= targetRatio) {
            bestRgb = cand
            bestL = mid
            if (goBrighter) hi = mid
            else lo = mid
        } else {
            if (goBrighter) lo = mid
            else hi = mid
        }
    }
    return {
        rgb: bestRgb,
        cr: contrastRatio(bestRgb, bgRgb),
        delta: Math.abs(bestL - lStart),
        met: true
    }
}

// Guarantees readable contrast ratio and guards chromatic accents against matching a strongly colored background.
function ensureContrast(rgb, bgRgb, minRatio, spread, alpha) {
    var bgLum = relLum(bgRgb)
    var maxWhite = (1.0 + 0.05) / (bgLum + 0.05)
    var maxBlack = (bgLum + 0.05) / (0.0 + 0.05)
    var maxPos = Math.max(maxWhite, maxBlack)

    var busyBoost = (alpha < 0.65 && spread > 0.20) ? Math.min(1.8, (spread - 0.20) * 3.5) : 0
    var target = Math.min(minRatio + busyBoost, Math.max(2.2, maxPos - 0.15))

    var hsl = rgbToHsl(rgb)
    var bgHsl = rgbToHsl(bgRgb)
    var fgChroma = (Math.max(rgb[0], rgb[1], rgb[2]) - Math.min(rgb[0], rgb[1], rgb[2])) / 255
    var bgChroma = (Math.max(bgRgb[0], bgRgb[1], bgRgb[2]) - Math.min(bgRgb[0], bgRgb[1], bgRgb[2])) / 255
    var adjH = hsl.h
    var adjS = hsl.s

    // Anti-clash hue nudge when chromatic ink closely matches a strongly saturated background
    if (fgChroma >= 0.10 && adjS >= 0.16 && bgChroma >= 0.12 && bgHsl.s >= 0.28 && hueDist(adjH, bgHsl.h) < 22) {
        var cw = (bgHsl.h + 32) % 360
        var ccw = (bgHsl.h + 328) % 360
        adjH = hueDist(adjH, cw) <= hueDist(adjH, ccw) ? cw : ccw
    }

    var startRgb = adjH === hsl.h ? rgb : hslToRgb(adjH, adjS, hsl.l)
    if (contrastRatio(startRgb, bgRgb) >= target) return startRgb

    var up = _searchLightness(adjH, adjS, bgRgb, target, true, hsl.l)
    var dn = _searchLightness(adjH, adjS, bgRgb, target, false, hsl.l)

    if (up.met && !dn.met) return up.rgb
    if (dn.met && !up.met) return dn.rgb
    if (up.met && dn.met) {
        // Prefer natural dark/light polarity when both meet target; on mid-tone bg pick smaller perceptual move
        if (bgLum < 0.20) return up.rgb
        if (bgLum > 0.42) return dn.rgb
        return up.delta <= dn.delta ? up.rgb : dn.rgb
    }
    return up.cr >= dn.cr ? up.rgb : dn.rgb
}

function _resolveStatic(base) {
    var spHigh = base.spectrumHigh !== undefined && base.spectrumHigh !== null ? String(base.spectrumHigh).trim() : ""
    return {
        fg: toHex(parseHex(base.fg, [200, 204, 212])),
        accent: toHex(parseHex(base.accent, [224, 85, 97])),
        dim: toHex(parseHex(base.dim, [107, 114, 128])),
        value: toHex(parseHex(base.value || base.fg, [143, 182, 224])),
        paper: toHex(parseHex(base.paper, [20, 24, 32])),
        today: toHex(parseHex(base.today || base.value || base.accent, [143, 182, 224])),
        note: toHex(parseHex(base.note || base.value || base.fg, [143, 182, 224])),
        holiday: toHex(parseHex(base.holiday || base.accent, [200, 163, 90])),
        spectrumLow: toHex(parseHex(base.spectrumLow || base.fg, [200, 204, 212])),
        spectrumHigh: spHigh.length > 0 ? toHex(parseHex(spHigh, [224, 85, 97])) : ""
    }
}

function _applyContrastGuard(rawRoles, bgRgb, spread, alpha, keepEmptySpectrumHigh) {
    var fg = toHex(ensureContrast(rawRoles.fg, bgRgb, 5.4, spread, alpha))
    var accent = toHex(ensureContrast(rawRoles.accent, bgRgb, 4.5, spread, alpha))
    var dim = toHex(ensureContrast(rawRoles.dim, bgRgb, 3.1, spread, alpha))
    var value = toHex(ensureContrast(rawRoles.value, bgRgb, 4.5, spread, alpha))
    var today = toHex(ensureContrast(rawRoles.today, bgRgb, 4.5, spread, alpha))
    var note = toHex(ensureContrast(rawRoles.note, bgRgb, 4.5, spread, alpha))
    var holiday = toHex(ensureContrast(rawRoles.holiday, bgRgb, 4.5, spread, alpha))
    var spLow = toHex(ensureContrast(rawRoles.spectrumLow, bgRgb, 4.5, spread, alpha))
    var spHigh = keepEmptySpectrumHigh ? "" : toHex(ensureContrast(rawRoles.spectrumHigh, bgRgb, 4.5, spread, alpha))
    return {
        fg: fg,
        accent: accent,
        dim: dim,
        value: value,
        paper: toHex(rawRoles.paper),
        today: today,
        note: note,
        holiday: holiday,
        spectrumLow: spLow,
        spectrumHigh: spHigh
    }
}

function _resolveWallpaperScheme(sample, globalSample, base, styleSpec, paperOpacity, themeBgHex) {
    var paletteSample = globalSample || sample
    var bright = sample.isBright
    var dom = paletteSample.dominant
    var sec = paletteSample.secondary
    var spread = sample.spread || 0
    var alpha = surfaceAlpha(styleSpec, paperOpacity)

    var paperRgb, fgRgb, dimRgb, accentRgb, valueRgb, holidayRgb
    if (paletteSample.isAchromatic) {
        // Clean temperature-contrasted accents instead of amplifying subtle neutral noise
        if (bright) {
            paperRgb = hslToRgb(215, 0.14, 0.93)
            fgRgb = hslToRgb(220, 0.18, 0.15)
            dimRgb = hslToRgb(218, 0.12, 0.42)
            accentRgb = hslToRgb(210, 0.74, 0.39)
            valueRgb = hslToRgb(192, 0.64, 0.34)
            holidayRgb = hslToRgb(32, 0.76, 0.42)
        } else {
            paperRgb = hslToRgb(220, 0.20, 0.11)
            fgRgb = hslToRgb(216, 0.14, 0.89)
            dimRgb = hslToRgb(218, 0.10, 0.56)
            accentRgb = hslToRgb(205, 0.78, 0.65)
            valueRgb = hslToRgb(186, 0.66, 0.68)
            holidayRgb = hslToRgb(38, 0.78, 0.64)
        }
    } else {
        var dh = dom.h
        var ds = dom.s
        if (bright) {
            paperRgb = hslToRgb(dh, Math.min(0.24, ds * 0.42), 0.92)
            fgRgb = hslToRgb(dh, 0.14, 0.15)
            dimRgb = hslToRgb(dh, 0.10, 0.42)
        } else {
            paperRgb = hslToRgb(dh, Math.min(0.32, ds * 0.52), 0.11)
            fgRgb = hslToRgb(dh, 0.12, 0.88)
            dimRgb = hslToRgb(dh, 0.10, 0.56)
        }

        // Secondary wallpaper color when distinct; split-complementary accent on monochrome fields
        var accH = sec ? sec.h : ((dh + 150) % 360)
        var accS = clamp(Math.max(sec ? sec.s : ds, 0.58), 0.54, 0.86)
        var accL = bright ? 0.39 : 0.65
        accentRgb = hslToRgb(accH, accS, accL)

        var valH = (dh + 32) % 360
        var valS = clamp(Math.max(ds, 0.48), 0.46, 0.78)
        var valL = bright ? 0.36 : 0.70
        valueRgb = hslToRgb(valH, valS, valL)

        var holH = (accH + 46) % 360
        holidayRgb = hslToRgb(holH, 0.68, bright ? 0.40 : 0.64)
    }

    var paperHex = toHex(paperRgb)
    var bgRgb = effectiveBg(sample, paperHex, styleSpec, paperOpacity, themeBgHex)

    return _applyContrastGuard({
        fg: fgRgb,
        accent: accentRgb,
        dim: dimRgb,
        value: valueRgb,
        paper: paperRgb,
        today: accentRgb,
        note: valueRgb,
        holiday: holidayRgb,
        spectrumLow: fgRgb,
        spectrumHigh: accentRgb
    }, bgRgb, spread, alpha, false)
}

function _resolveAccentScheme(themeAccent, sample, base, styleSpec, paperOpacity, themeBgHex) {
    var accIn = parseHex(themeAccent || "#3DAEE9", [61, 174, 233])
    var ahsl = rgbToHsl(accIn)
    var baseH = ahsl.s < 0.12 ? 207 : ahsl.h
    var baseS = ahsl.s < 0.12 ? 0.72 : clamp(ahsl.s, 0.48, 0.88)

    var themeBgLum = themeBgHex ? relLum(parseHex(themeBgHex, [24, 28, 36])) : 0.08
    var bright = sample ? sample.isBright : (themeBgLum > 0.52)
    var spread = sample ? sample.spread : 0
    var alpha = surfaceAlpha(styleSpec, paperOpacity)

    var paperRgb = bright
        ? hslToRgb(baseH, Math.min(0.18, baseS * 0.28), 0.93)
        : hslToRgb(baseH, Math.min(0.28, baseS * 0.36), 0.10)
    var fgRgb = bright
        ? hslToRgb(baseH, 0.12, 0.15)
        : hslToRgb(baseH, 0.10, 0.89)
    var dimRgb = bright
        ? hslToRgb(baseH, 0.09, 0.42)
        : hslToRgb(baseH, 0.09, 0.56)

    // Analogous secondary and triadic holiday hues avoid flat monochrome accent screens
    var accentRgb = hslToRgb(baseH, baseS, bright ? 0.40 : clamp(ahsl.l, 0.56, 0.68))
    var valueRgb = hslToRgb((baseH + 34) % 360, clamp(baseS * 0.86, 0.45, 0.80), bright ? 0.37 : 0.70)
    var holidayRgb = hslToRgb((baseH + 145) % 360, clamp(baseS * 0.82, 0.50, 0.78), bright ? 0.40 : 0.64)

    var bgRgb = effectiveBg(sample, toHex(paperRgb), styleSpec, paperOpacity, themeBgHex)

    return _applyContrastGuard({
        fg: fgRgb,
        accent: accentRgb,
        dim: dimRgb,
        value: valueRgb,
        paper: paperRgb,
        today: accentRgb,
        note: valueRgb,
        holiday: holidayRgb,
        spectrumLow: fgRgb,
        spectrumHigh: accentRgb
    }, bgRgb, spread, alpha, false)
}

function resolve(params) {
    var p = params || {}
    var mode = p.mode || "static"
    var base = p.base || {}
    var sample = p.sample || null
    var globalSample = p.globalSample || sample
    var styleSpec = p.styleSpec || null
    var paperOpacity = p.paperOpacity
    var themeAccent = p.themeAccent || "#3DAEE9"
    var themeBg = p.themeBg || ""

    if (mode === "static") {
        return _resolveStatic(base)
    }

    if (mode === "wallpaper") {
        if (sample) {
            return _resolveWallpaperScheme(sample, globalSample, base, styleSpec, paperOpacity, themeBg)
        }
        // Fallback before first wallpaper frame completes capture
        mode = "adaptive"
    }

    if (mode === "accent") {
        return _resolveAccentScheme(themeAccent, sample, base, styleSpec, paperOpacity, themeBg)
    }

    // "adaptive": keep user palette hues, ensure contrast against effective composited background
    var st = _resolveStatic(base)
    var spread = sample ? sample.spread : 0
    var alpha = surfaceAlpha(styleSpec, paperOpacity)
    var bgRgb = effectiveBg(sample, st.paper, styleSpec, paperOpacity, themeBg || st.paper)
    var spHighEmpty = st.spectrumHigh.length === 0

    return _applyContrastGuard({
        fg: parseHex(st.fg),
        accent: parseHex(st.accent),
        dim: parseHex(st.dim),
        value: parseHex(st.value),
        paper: parseHex(st.paper),
        today: parseHex(st.today),
        note: parseHex(st.note),
        holiday: parseHex(st.holiday),
        spectrumLow: parseHex(st.spectrumLow),
        spectrumHigh: spHighEmpty ? parseHex(st.accent) : parseHex(st.spectrumHigh)
    }, bgRgb, spread, alpha, spHighEmpty)
}
