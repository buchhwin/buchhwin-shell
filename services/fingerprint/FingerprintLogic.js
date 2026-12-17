.pragma library

// Fingerprint reader (fprintd) helpers for services/FingerprintService.qml.
// Parses the output of fprintd-list.
// Unit tested in tests/qml/FingerprintTest.qml.

// fprintd's finger names.
var FINGERS = ["right-index-finger", "right-thumb", "right-middle-finger", "right-ring-finger", "right-little-finger",
               "left-index-finger", "left-thumb", "left-middle-finger", "left-ring-finger", "left-little-finger"]

function validFinger(name) {
    return FINGERS.indexOf(name) >= 0
}

// Short, friendly text for D-Bus errors printed by the fprintd tools.
function errorText(line) {
    var text = String(line || "")
    if (/PermissionDenied|Not Authorized|NotAuthorized|AccessDenied/i.test(text))
        return "Permission was denied"
    if (/AlreadyInUse|already claimed/i.test(text))
        return "The fingerprint reader is busy. Close other fingerprint apps and try again."
    if (/NoSuchDevice|No devices available/i.test(text))
        return "No fingerprint reader found"
    if (/ServiceUnknown|Failed to get Fprintd manager|was not provided by any/i.test(text))
        return "The fingerprint service (fprintd) is not available"
    return ""
}

// fprintd-list USER (stdout and stderr) → reader state.
//   known      – output was parsed (false while nothing ran yet)
//   available  – a reader exists
//   installed  – fprintd-list could be started (exit 127 → false)
function parseList(text, exitCode) {
    var result = { known: text !== undefined && text !== null, installed: exitCode !== 127, available: false,
                   device: "", devicePath: "", scanType: "", fingers: [], error: "" }
    if (!result.installed) { result.error = "Fingerprint support (fprintd) is not installed"; return result }
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; ++i) {
        var line = lines[i].trim()
        var match
        if ((match = /^Using device (\S+)/.exec(line))) {
            result.devicePath = match[1]
            result.available = true
        } else if ((match = /^Fingerprints for user \S+ on (.+) \((\w+)\):$/.exec(line))) {
            result.device = match[1]
            result.scanType = match[2]
            result.available = true
        } else if ((match = /^User \S+ has no fingers enrolled for (.+)\.$/.exec(line))) {
            result.device = match[1]
            result.available = true
        } else if ((match = /^- #\d+: (\S+)$/.exec(line))) {
            if (validFinger(match[1]) && result.fingers.indexOf(match[1]) < 0) result.fingers.push(match[1])
        } else if (/^No devices available/.test(line)) {
            result.available = false
        } else if (/failed|Impossible|error/i.test(line) && !result.error.length) {
            result.error = errorText(line) || line
        }
    }
    if (!result.available && !result.error.length && result.known && exitCode !== 0 && lines.join("").trim().length === 0)
        result.error = "Could not read the fingerprint reader"
    return result
}

// Unlock mode (lock.fingerprint, see LockLogic.fingerprintEnabled) as a short
// status for the control center tile.
function modeLabel(mode, lidClosed) {
    if (mode === "on") return "On"
    if (mode === "off") return "Off"
    return lidClosed === true ? "Automatic · lid closed" : "Automatic"
}

// What the lock screen does right now, for Settings > Lock Screen.
// `pamMissing` (pamLineMissing below): the reader is in no PAM stack the lock
// goes through, so no mode can offer it - saying "always offers the
// fingerprint first" there was the page contradicting the lock.
function modeState(mode, lidClosed, pamMissing) {
    if (mode === "off") return "The lock screen asks for your password only."
    if (pamMissing === true) return "The reader is not in PAM yet, so the lock screen asks for your password only."
    if (mode === "on") return "The lock screen always offers the fingerprint first."
    return lidClosed === true ? "Off right now because the lid is closed."
        : "On right now because the lid is open."
}

// argv for fprintd-list; null for an invalid user name.
function listCommand(user) {
    return /^[A-Za-z0-9._-]+$/.test(String(user || "")) ? ["sh", "-c", "exec fprintd-list \"$1\" 2>&1", "sh", user] : null
}

// Whether the reader is wired into PAM for the *whole system*, from
// `authselect current`.
//
// This is the difference between two things a user cannot tell apart from the
// outside. `lock.fingerprint` is the shell's own setting and governs the lock
// screen only: with it off, lock.qml authenticates through
// `buchhwin-lock-password`, which includes Fedora's `password-auth` and has no
// pam_fprintd in it. But `authselect` puts `pam_fprintd` into `system-auth`
// when the `with-fingerprint` feature is on, and the login screen, sudo and
// every polkit dialog go through *that* - so they keep asking for a finger
// however the shell is set.
//
// Turning it off everywhere is one host command and needs the user's word, so
// the page states the situation instead of acting on it.
function systemFingerprint(output, exitCode) {
    if (Number(exitCode) !== 0) return null
    const text = String(output || "")
    if (!/Profile ID:/.test(text)) return null
    return /^\s*-\s*with-fingerprint\s*$/m.test(text)
}

// The same question where there is no authselect (Arch, below): an active
// `auth` line naming pam_fprintd in a PAM file is the answer. Comments do
// not count.
function systemFingerprintPam(text) {
    if (typeof text !== "string" || !/^\s*auth\s/m.test(text)) return null
    return /^\s*auth\s[^#\n]*\bpam_fprintd\.so\b/m.test(text)
}

// Arch: the reader belongs to the lock's own PAM file, not to system-auth.
// /etc/pam.d/sddm (through system-login), sudo and polkit all include
// system-auth there, so pam_fprintd in it makes the login screen and sudo wait
// for a finger first - and a finger login at SDDM gives pam_kwallet5 and
// pam_gnome_keyring no password, the wallets stay shut and Brave refuses.
// Above the `include system-auth` of /etc/pam.d/buchhwin-lock only the lock
// offers it, and buchhwin-lock-password (mode off, lid closed) stays
// password-only. A line in system-auth still counts: someone may have put it
// there by hand. Both files are read in one call; `grep -H` prefixes every
// line with its file, which keeps the two answers apart. The command that
// adds the line is DistroLogic.fingerprintOnCommand.
var ARCH_LOCK_PAM = "/etc/pam.d/buchhwin-lock"
var ARCH_SYSTEM_PAM = "/etc/pam.d/system-auth"

// grep's exit status for that read: 0 a line was found, 1 none (both files
// empty), 2 a file could not be read - on Arch before install/system-install.sh
// that is the lock's own file, and system-auth was read all the same. Each
// file is judged from its own lines, so 2 is half an answer, not none.
// Anything else (127: no grep) is no read at all.
function pamRead(exitCode) {
    const code = Number(exitCode)
    return code === 0 || code === 1 || code === 2
}

// `grep -H "" FILE…` split back into one text per file.
function pamFiles(output) {
    const files = {}
    String(output || "").split("\n").forEach(function (line) {
        const at = line.indexOf(":")
        if (at <= 0) return
        const path = line.slice(0, at)
        files[path] = (files[path] || "") + line.slice(at + 1) + "\n"
    })
    return files
}

// Until the line is in one of the two files the reader is offered nowhere on
// Arch, the lock screen included, whatever its mode says, and the page shows
// the command that adds it. `lockEnabled` is parseLockFingerprint's answer;
// only a definite "no" counts (null is "not known yet"). Fedora turns the
// reader on with its own tool and keeps its texts.
function pamLineMissing(family, lockEnabled) {
    return family === "arch" && lockEnabled === false
}

// The read-only command that answers both questions below, per distribution
// family.
function systemFingerprintCommand(family) {
    if (family === "fedora") return ["authselect", "current"]
    if (family === "arch") return ["grep", "-H", "", ARCH_LOCK_PAM, ARCH_SYSTEM_PAM]
    return []
}

// Whether the reader is on for the whole system - the login screen, sudo,
// polkit: authselect's feature, Arch's system-auth.
function parseSystemFingerprint(family, output, exitCode) {
    if (family === "arch") return pamRead(exitCode) ? systemFingerprintPam(pamFiles(output)[ARCH_SYSTEM_PAM]) : null
    return systemFingerprint(output, exitCode)
}

// Whether the PAM stack the lock goes through offers it. Fedora's lock
// includes the system stack, so the answer is the same; on
// Arch the lock's own file counts too, and a definite no needs both files.
// Without the lock's file (grep's 2 and none of its lines) PAM runs the lock
// through /etc/pam.d/other, which is pam_deny on Arch and includes nothing -
// not system-auth either, so no line anywhere gives the lock a reader. Only
// when neither file was read is there nothing to say.
function parseLockFingerprint(family, output, exitCode) {
    if (family !== "arch") return parseSystemFingerprint(family, output, exitCode)
    if (!pamRead(exitCode)) return null
    const files = pamFiles(output)
    if (Number(exitCode) === 2 && files[ARCH_LOCK_PAM] === undefined)
        return files[ARCH_SYSTEM_PAM] === undefined ? null : false
    const lock = systemFingerprintPam(files[ARCH_LOCK_PAM])
    const system = systemFingerprintPam(files[ARCH_SYSTEM_PAM])
    if (lock === true || system === true) return true
    return lock === false && system === false ? false : null
}

// ---- the reader for admin prompts only (polkit) ----------------------------------
// The finger works on the lock screen only, by design: not system-auth, so the
// login screen and sudo never wait for it. polkit's password dialogs - an
// enrollment's own question, a system connection, a drive - still asked for
// the password. Their PAM service is polkit-1, which includes system-auth on
// Arch and Fedora, so a line above that include gives polkit and nothing else
// the reader. Settings > Lock Screen shows the command; it is the user's to
// run with sudo, and the off command takes the line out again, leaving the
// file as it was. Anywhere else: not offered.
//
// Arch's polkit (127) ships its file only in PAM's vendor directory,
// /usr/lib/pam.d, which libpam reads only while /etc/pam.d has no file of
// that name. So the line goes into the file in /etc, a copy of the vendor's
// made first where there is none, and on Arch the way back removes that copy
// again once it is the vendor's file byte for byte: a copy left in /etc
// would hide the next polkit package's own file for good. Elsewhere the file
// in /etc is taken as the distribution's own and stays.
//
// The line waits for one touch for ten seconds, then the dialog asks for the
// password as before: pam_fprintd's own default is three tries in thirty
// seconds, a long time to look at a dialog with no field in it.
var POLKIT_PAM = "/etc/pam.d/polkit-1"
var POLKIT_VENDOR_PAM = "/usr/lib/pam.d/polkit-1"
var POLKIT_PAM_LINE = "auth       sufficient   pam_fprintd.so max-tries=1 timeout=10"

function polkitSupported(family) {
    return family === "arch" || family === "fedora"
}

// The copy first, only where /etc has no file yet; then, from the first
// active pam_fprintd line to the end, sed branches past the insert, so a
// second run adds nothing (DistroLogic.fingerprintOnCommand does the same for
// the lock's file); nothing else in the file changes.
function polkitOnCommand(family) {
    if (!polkitSupported(family)) return ""
    return "sudo sh -c '[ -e " + POLKIT_PAM + " ] || cp " + POLKIT_VENDOR_PAM + " " + POLKIT_PAM + "' && "
        + "sudo sed -i '/^\\s*auth\\s[^#]*pam_fprintd\\.so/,$b; /^auth\\s\\+include\\s\\+system-auth\\s*$/i "
        + POLKIT_PAM_LINE + "' " + POLKIT_PAM
}

// Every active auth line naming pam_fprintd goes: the file has none of its
// own (polkit ships it with the four includes), so that is the one line the
// on command added - or one put there by hand, which off means as well. On
// Arch the copy goes too when it is the vendor's file again; elsewhere the
// file in /etc is the distribution's own and stays.
function polkitOffCommand(family) {
    if (!polkitSupported(family)) return ""
    const off = "sudo sed -i '/^\\s*auth\\s[^#]*pam_fprintd\\.so/d' " + POLKIT_PAM
    if (family !== "arch") return off
    return off + " && if cmp -s " + POLKIT_PAM + " " + POLKIT_VENDOR_PAM + "; then sudo rm " + POLKIT_PAM + "; fi"
}

// Read-only, while Settings > Lock Screen is open (FingerprintService.refresh):
// the file PAM reads, /etc's while there is one, else the vendor's.
function polkitReadCommand(family) {
    if (!polkitSupported(family)) return []
    return ["sh", "-c", 'if [ -e "$1" ]; then exec cat -- "$1"; fi; exec cat -- "$2"', "sh", POLKIT_PAM, POLKIT_VENDOR_PAM]
}

// Whether polkit's own file offers the reader: true, false, or null when the
// file could not be read (or has no auth line at all).
function parsePolkit(output, exitCode) {
    if (Number(exitCode) !== 0) return null
    return systemFingerprintPam(String(output || ""))
}

// What the page says: "unsupported" (not Arch or Fedora), "unknown" (not
// read yet), "system" (the reader is in the system-wide stack already, so
// polkit has it through its include), "on" or "off".
function polkitState(family, polkitEnabled, systemEnabled) {
    if (!polkitSupported(family)) return "unsupported"
    if (systemEnabled === true) return "system"
    if (polkitEnabled === true) return "on"
    if (polkitEnabled === false) return "off"
    return "unknown"
}

function polkitText(state) {
    if (state === "system") return "Password dialogs already take the finger: the reader is on for the whole system."
    if (state === "on") return "Password dialogs for administrator tasks take the finger first, then ask for the password."
    if (state === "off") return "Password dialogs for administrator tasks ask for the password only."
    return ""
}
