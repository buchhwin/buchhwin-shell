.pragma library
.import "../profile/ProfileLogic.js" as Profile

// Where a setting is kept, said where it is changed. A setting belongs to the
// profile unless ProfileLogic names it the machine's (GLOBAL_SETTINGS); the
// list is read from there, so a setting moved onto it or off it changes the
// note with it. The words for each machine setting that Settings > Profiles
// once listed went with that list (round 23): nothing read them but a test,
// and every move of a setting had to keep them in step.

// The note under a section or beside a control for the setting at `path`:
// the same in every profile, or "" for a setting that simply belongs to the
// profile, which is what every setting does unless it says otherwise.
function note(path) {
    const text = String(path || "")
    if (!text.length) return ""
    if (Profile.isGlobalSetting(text)) return "The same in every profile"
    return ""
}
