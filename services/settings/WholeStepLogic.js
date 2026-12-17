.pragma library

// Whole-number settings on a slider (IntegerSlider.qml): ShellSlider steps a twentieth of its
// range, which is under one on a short range and never moved, or moved unevenly.

// A drag lands on the nearest whole number; a key or notch moves at least one, the same either way.
function whole(stored, value, dragged, from, to) {
    const low = Math.ceil(Number(from))
    const high = Math.floor(Number(to))
    const clamp = number => Math.max(low, Math.min(high, number))
    const base = Math.round(Number(stored))
    if (dragged || !isFinite(base)) return clamp(Math.round(Number(value)))
    const delta = Number(value) - base
    if (!isFinite(delta) || Math.abs(delta) < 1e-6) return clamp(base)
    return clamp(base + Math.sign(delta) * Math.max(1, Math.round(Math.abs(delta))))
}
