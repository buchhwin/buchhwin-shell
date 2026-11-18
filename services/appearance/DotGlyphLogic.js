.pragma library

// Dot-matrix glyphs for the looks that draw their digits (theme/Looks.js
// `digits: "dots"`; shell/components/DotDigits.qml draws them): a 5 x 7 grid
// of round dots per digit, the way Nothing OS writes a time, without a font
// to install - Nothing's own face is not free, and a drawn grid is the same
// shape on every machine. Narrow glyphs for the colon, the point and the
// degree sign; a space is two empty columns. Only what a clock, a level or a
// temperature needs; anything else (letters, "PM") makes a text fall back to
// its font (`drawable`).
//
// Rows top to bottom, "1" a lit dot. The zero is a plain oval: a slash or a
// dot inside it reads as the eighties, not as Nothing.
var GLYPHS = {
    "0": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
    "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
    "2": ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
    "3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
    "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
    "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
    "6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
    "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
    "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
    "9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
    ":": ["0", "0", "1", "0", "1", "0", "0"],
    ".": ["0", "0", "0", "0", "0", "0", "1"],
    "-": ["000", "000", "000", "111", "000", "000", "000"],
    " ": ["00", "00", "00", "00", "00", "00", "00"],
    "%": ["11001", "11010", "00010", "00100", "01000", "01011", "10011"],
    "\u00b0": ["010", "101", "010", "000", "000", "000", "000"]
}
var ROWS = 7

// The glyph of one character: its rows, and how many columns it takes. An
// unknown character is a space, so a width is always a width.
function glyph(character) {
    const rows = GLYPHS[String(character)] || GLYPHS[" "]
    return { rows: rows, cols: rows[0].length }
}

// Whether every character of `text` has a glyph: a time, a level, a
// temperature do; "9:05 PM" and a title do not.
function drawable(text) {
    const s = String(text === undefined || text === null ? "" : text)
    if (!s.length) return false
    for (let i = 0; i < s.length; i++)
        if (GLYPHS[s.charAt(i)] === undefined) return false
    return true
}

// Whether the dot at (row, col) of `character` is lit.
function lit(character, row, col) {
    const rows = glyph(character).rows
    return row >= 0 && row < ROWS && col >= 0 && col < rows[row].length && rows[row].charAt(col) === "1"
}

// The dot, the gap and the pitch for a glyph `size` tall: seven dots and six
// gaps make the height, the gap a fraction of a dot (0.22 is the normal
// weight; nearer 0.1 is heavier, 0.4 is sparse - weight is density here).
function metrics(size, gapRatio) {
    const ratio = isFinite(gapRatio) && gapRatio >= 0 ? gapRatio : 0.22
    const dot = Math.max(0.5, Number(size) || 0) / (ROWS + (ROWS - 1) * ratio)
    return { dot: dot, gap: dot * ratio, pitch: dot * (1 + ratio) }
}

// The width of `text` at a size: each glyph its columns at the pitch, less
// the trailing gap, and one empty column between glyphs.
function width(text, size, gapRatio) {
    const s = String(text === undefined || text === null ? "" : text)
    if (!s.length) return 0
    const m = metrics(size, gapRatio)
    let total = 0
    for (let i = 0; i < s.length; i++) total += glyph(s.charAt(i)).cols * m.pitch
    return total + (s.length - 1) * m.pitch - m.gap
}
