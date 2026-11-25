.pragma library

// Focus's quieter motion (AdaptiveService, SettingsService.focusMotion): Full
// runs as Reduced while it is on, without touching the stored mode. Unit
// tested (FocusMotionTest).

// The animation mode the shell and the compositor run: Full becomes Reduced,
// Reduced and Off stay what they are.
function animationMode(stored, reduced) {
    return reduced === true && stored === "full" ? "reduced" : stored
}
