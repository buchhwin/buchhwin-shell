.pragma library

// Focus's quieter motion (AdaptiveService, SettingsService.focusMotion): Full
// runs as Reduced while it is on, without touching the stored mode. The
// lighter effects on battery (Settings > Power: no blur, reduced motion per
// power source) were the other user of this, off and never measured, and
// went in round 23. Unit tested (LightEffectsTest).

// The animation mode the shell and the compositor run: Full becomes Reduced,
// Reduced and Off stay what they are.
function animationMode(stored, reduced) {
    return reduced === true && stored === "full" ? "reduced" : stored
}
