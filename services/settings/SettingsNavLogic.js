.pragma library

// Pure helpers for the settings sidebar (shell/settings/SettingsPanel.qml):
// page list, categories, search filtering and keyboard navigation.

// Page ids are used by IPC `settings open PAGE`, the launcher `@` entries and
// the page file names (id "lockScreen" → pages/LockScreenPage.qml). The
// subtitle belongs here with the rest of a page's metadata: it used to be a
// hard-wired ternary chain in SettingsPanel, where 12 of 23 pages had none and
// a new page silently got none.
const PAGES = [
    { id: "theme", subtitle: "The look, dark or light, the accent, the fonts and the animations", title: "Theme", icon: "󰉼", keywords: "blur windows behind transparent durchsichtig small headings überschriften digits ziffern dots punkte ink tinte theme look looks nothing default dot matrix dots digits light dark mode accent color colour from wallpaper automatic switches by the clock by the sun sunset sunrise app icons font fonts interface monospace text size animations animation style balanced snappy bouncy smooth preset presets windows workspaces pop in slide grow fade motion thema aussehen hell dunkel dunkelmodus hellmodus akzent farbe schrift schriftart textgröße schriftgröße größe animationen stil federnd fenster arbeitsflächen bewegung automatisch sonne sonnenuntergang sonnenaufgang uhrzeit symbole punkte ziffern punktmatrix panel panels shell background opacity transparency blur corners border borders width gaps screen edge round dim behind effects cursor mouse theme size darstellung transparenz unschärfe ecken rahmen rahmenbreite abstand bildschirmrand abdunkeln effekte mauszeiger night nightlight night light blue temperature hours schedule mode by the sun sunset sunrise nachtlicht blaulicht farbtemperatur zeitplan color colour filter filters grayscale greyscale colorblind color-blind protanopia deuteranopia tritanopia inverted red-green blue-yellow farbfilter graustufen farbenblind rot-grün invertiert" },
    { id: "wallpaper", subtitle: "Choose a wallpaper or set up a slideshow", title: "Wallpaper", icon: "󰸉", keywords: "wallpaper slideshow folder background hintergrundbild diashow ordner current images interval favorites favourites aktuell bilder intervall favoriten" },
    { id: "lockScreen", subtitle: "The lock screen, fingerprint and security key unlock", title: "Lock screen", icon: "󰍁", keywords: "like shell security key yubikey fido fido2 u2f pam_u2f pin token hardware key sicherheitsschlüssel schlüssel lock screen password blur power buttons fingerprint fprintd reader enroll sperrbildschirm sperren passwort fingerabdruck corners ecken polkit admin administrator dialogs prompts sudo pam passwortdialog" }, // Icons.lock
    { id: "profiles", icon: "\u{f05d2}", subtitle: "Your profiles: a desktop and its settings each", title: "Profiles", keywords: "profile profiles switch duplicate reset rename remove factory state profil profile wechseln duplizieren zurücksetzen umbenennen entfernen werkszustand restore wiederherstellen" }, // Icons.profile
    { id: "desktop", icon: "󱂵", subtitle: "Clock, the screen corner, messages on screen, clipboard and drives", title: "Desktop extras", keywords: "screen corner hot corner bottom right rest control center one column ecke bildschirmecke unten rechts kontrollzentrum pin pinned pins anheften angeheftet clock hints indicators osd volume brightness clipboard history removable drives usb stick sd card external disk uhr hinweise anzeige zwischenablage laufwerke time format 12 hours 24 notify connected save microphone mtp encrypted zeitformat uhrzeit benachrichtigen verbunden speichern messages meldungen system full almost warn warning space free low speicherplatz voll festplatte warnen formats locale formate sprache event events upcoming termin termine" },
    { id: "dock", subtitle: "Pinned and running apps at the edge of the screen", title: "Dock", icon: "\u{f1888}", keywords: "transparency transparenz opacity shape floating attached on the edge notch form schwebend angedockt am rand dock taskbar task bar pinned pins running apps favorites favourites autohide auto-hide intellihide hide edge taskleiste angeheftet laufende programme ausblenden rand start menu start button startmenü startmenue startknopf startschaltfläche saturn behavior visibility position width icon size distance presets layout look transparency verhalten sichtbarkeit breite symbolgröße abstand voreinstellungen transparenz previews preview thumbnails window windows vorschau fenster" }, // Icons.dock
    { id: "bar", subtitle: "The notch, the bar it grows into and the workspaces", title: "Bar & notch", icon: "󰘔", keywords: "bar notch island shape pill form pille visibility always auto-hide autohide hidden edge sichtbarkeit ausblenden automatisch rand panel top leiste oben kerbe insel workspaces arbeitsflächen keep empty close desktops offen halten schließen edge position style size fullscreen hidden level monitors notifications number panels reserve space windows exclusive track changes volume brightness rand stil größe vollbild ausgeblendet monitore benachrichtigungen anzahl platz reservieren lautstärke helligkeit pages page start media music timer stopwatch system cpu memory temperature wheel two fingers seiten seite medien musik stoppuhr speicher temperatur mausrad zwei finger" },
    { id: "notifications", subtitle: "Popups, history and Do Not Disturb", title: "Notifications", icon: "󰂚", keywords: "dnd do not disturb popup benachrichtigungen nicht stören duration ends mute automatically fullscreen gaming games steam gamescope history dauer stumm stummschalten vollbild spiele automatisch verlauf apps focused fokussiert sharing share shared screen screencast presenting call teilen bildschirm präsentieren anruf muted exceptions ausnahmen sound sounds play ton töne klang abspielen keep across restarts restart neustart earlier früher behalten never teams outlook web pwa reply antworten timers timer ring runs alarm sound clock focus session wecker klingeln ton fokus sitzung" },
    // Its pinned apps are the start menu's "Pinned" grid as well ("Pin to
    // Start"), so the start menu's words find it too, beside the Dock page
    // with its own pins.
    { id: "launcher", subtitle: "Pinned apps for the launcher and the start menu, web and file search", title: "Launcher", icon: "󰍉", keywords: "launcher search web engine duckduckgo google startpage wikipedia url address files plocate pin pinned pins pin to start start menu startmenü startmenue angeheftet anheften suche suchmaschine web adresse dateien starter results lists windows window switch recent folders vs code visual studio vscode codium conversions conversion convert units unit currency currencies exchange rates fetch qalc run command terminal ergebnisse fenster zuletzt ordner umrechnen umrechnung einheiten währung wechselkurse befehl ausführen" }, // Icons.search
    { id: "shortcuts", subtitle: "Key combinations for the shell, windows and your own apps and commands", title: "Shortcuts", icon: "󰥻", keywords: "shortcuts keyboard shortcuts hotkeys keybindings key bindings keys custom command super tastenkürzel tastenkombination kurzbefehle tastatur action touchpad gestures aktion gesten passthrough citrix remote desktop vm windows key full screen durchreichen fernzugriff vollbild itself" },
    { id: "calendar", subtitle: "Events from the KDE calendars and published links next to the clock, and the weather's place", title: "Calendar & weather", icon: "󰸗", keywords: "events google akonadi merkuro dashboard kalender termine source quelle link links url ics ical webcal publish published outlook subscribe name join meeting meetings teams zoom webex read-only verknüpfung abonnieren veröffentlichen besprechung beitreten weather display place city location temperature open-meteo dashboard wetter ort stadt standort temperatur detect unit units fahrenheit celsius refresh erkennen einheit aktualisieren calendar akonadi kde pim kalender" },
    { id: "network", subtitle: "Wi-Fi, hotspot and VPN connections", title: "Network", icon: "󰤨", keywords: "wi-fi wifi vpn netzwerk wlan ethernet cable lan ip address active details status wireguard kabel ip-adresse aktiv" },
    { id: "bluetooth", subtitle: "Pair and manage Bluetooth devices", title: "Bluetooth", icon: "󰂯", keywords: "devices pair geräte koppeln nearby visible discoverable sichtbar nähe low battery warning headphones headset mouse keyboard akku niedrig warnung kopfhörer maus tastatur" },
    { id: "displays", subtitle: "Arrangement, resolution, refresh rate and scaling", title: "Displays", icon: "󰍹", keywords: "display monitor resolution hz scaling monitore auflösung skalierung enabled scale orientation rotation rotate portrait adaptive sync vrr freesync position x11 xwayland sharp applications aktiviert drehung ausrichtung hochformat bildwiederholrate scharf anwendungen mirror mirroring duplicate extend projector beamer presentation switcher laptop only external brightness ddc ddcutil spiegeln duplizieren erweitern präsentation helligkeit extern fullscreen direct scanout vollbild" }, // Icons.monitor
    { id: "audio", subtitle: "Output, input and the volume of each app", title: "Audio", icon: "󰕾", keywords: "sound volume microphone ton lautstärke mikrofon applications apps channels details level meter pipewire name anwendungen kanäle pegel mute push talk hold stummschalten sprechen halten" },
    { id: "input", subtitle: "Keyboard, touchpad, mouse and touchpad gestures", title: "Input", icon: "󰌌", keywords: "keyboard layout touchpad mouse pointer scrolling repeat rate gestures swipe pinch eingabe tastatur maus zeiger scrollen wiederholrate gesten wischen speed sensitivity variant delay natural tap click disable typing geschwindigkeit empfindlichkeit variante verzögerung natürliches antippen klicken deaktivieren" },
    { id: "power", subtitle: "Battery and mains behavior, idle, sleep and the lid", title: "Power", icon: "\u{f240}", keywords: "bar notch number zahl symbol battery charger plugged in ac profile screen off lock sleep lid close stay awake caffeine hour unplugged turned charge limit limiting 100 once trip preserve health ladegrenze energie akku netzteil profil bildschirm aus sperren bereitschaft deckel zuklappen wach charging laden low warnings warn dim closes suspend idle hibernate performance balanced power saver schwach warnung abdunkeln ruhezustand leerlauf leistung locked gesperrt" }, // Icons.battery
    // Every program with a launcher entry, where it came from and its
    // uninstall (InstalledService). Not "dock", "menu" or "pinned", and
    // not "work": those words find exactly the pages that have them
    // (SettingsNavTest).
    { id: "installed", subtitle: "Installed programs, default apps and what starts at login", title: "Apps", icon: "󰏗", keywords: "autostart installed programs program software apps applications uninstall remove delete package packages pacman aur flatpak flatpaks web app browser size version console terminal tools also installiert programme deinstallieren entfernen löschen paket pakete größe anwendungen default applications browser email file manager terminal text editor images pdf video music archives open with mime standard anwendungen standardprogramme öffnen mit startup login apps kde connect start anmelden system standard xdg" },
    { id: "updates", subtitle: "System packages and Flatpaks that can be updated", title: "Updates", icon: "󰚰", keywords: "updates upgrade software packages dnf pacman aur paru flatpak discover security check aktualisierungen pakete sicherheit automatically notify shell automatisch benachrichtigen core quickshell hyprland qt news arch pacnew pacdiff configuration files name changes changelog neuigkeiten kern konfigurationsdateien änderungen" },
    { id: "about", subtitle: "This session, the system and the versions it runs on", title: "About", icon: "󰋼", keywords: "system fedora arch version info buchhwin-shell tour welcome rundgang willkommen health doctor session-check check fix problems warnings sudo command recent changes commits changelog what's new whats gesundheit prüfung probleme befehl änderungen neuigkeiten" } // Icons.info
]

// The sidebar's categories in display order (round 27, the user: twenty
// pages under six headings were too many rows to find one's way in). A
// category shows all of its pages stacked on the right, each under its own
// title, and every page id belongs to exactly one category. The page ids
// stay what IPC `settings open PAGE`, the deep links and the launcher name;
// a category's own id opens it as well (`resolve`). The glyphs are written
// out as on the pages, since a library cannot import the theme.
const CATEGORIES = [
    { id: "appearance", title: "Appearance", icon: "\u{f027c}", pages: ["theme", "wallpaper"] }, // the Theme page's
    { id: "desktop", title: "Desktop", icon: "\u{f10b5}", pages: ["bar", "dock", "launcher", "desktop"] }, // Desktop extras'
    { id: "notifications", title: "Notifications", icon: "\u{f009a}", pages: ["notifications", "calendar"] }, // its page's
    { id: "connections", title: "Connections", icon: "\u{f0928}", pages: ["network", "bluetooth"] }, // Network's
    { id: "devices", title: "Devices", icon: "\u{f07c0}", pages: ["displays", "audio", "input"] }, // Icons.computer
    { id: "power", title: "Power & lock", icon: "\u{f240}", pages: ["power", "lockScreen"] }, // Icons.battery
    { id: "apps", title: "Apps & keys", icon: "\u{f003b}", pages: ["installed", "shortcuts"] }, // Icons.apps
    { id: "system", title: "System", icon: "\u{f0493}", pages: ["updates", "profiles", "about"] } // Icons.settingsApp
]

// Pages that live inside another since round 20 (26 pages were too many):
// their old ids - IPC `settings open appearance`, deep links, the launcher -
// open the page that holds them now, whose search words carry theirs.
// (`widgets`, the desktop widgets' section of Bar & notch, went with them in
// round 26.)
const ALIASES = { appearance: "theme", defaultApps: "installed", autostart: "installed" }
// And the section of the page they became (round 21): Default apps sit
// under the whole program list, and a link to them landed at its top.
const ALIAS_SECTIONS = { defaultApps: "Default apps", autostart: "Apps at login" }

function aliasSection(id) {
    return ALIAS_SECTIONS[id] || ""
}

// The sections a page opens with (round 20): what most visits are for. Any
// other section with much in it is a title to open; a page not named here
// opens on its first.
const OPEN_SECTIONS = {
    theme: ["Look", "Theme", "Panels"], audio: ["Output", "Input"], bar: ["Notch"],
    bluetooth: ["Bluetooth", "My devices", "Nearby devices"], network: ["Wi-Fi", "VPN"],
    displays: ["Arrangement", "Display"], dock: ["Presets", "Behavior"],
    input: ["Keyboard", "Mouse and pointer", "Touchpad"], notifications: ["Do Not Disturb", "Popups"],
    power: ["Battery", "Power profile", "Sleep"], profiles: ["Profiles", "This profile"],
    wallpaper: ["Current wallpaper", "Images"], updates: ["Software updates"], launcher: ["Pinned apps"],
    lockScreen: ["Lock screen"], calendar: ["Source"], desktop: ["Clock"],
    shortcuts: ["Custom shortcuts", "All shortcuts"],
    about: ["buchhwin-shell", "Health"], installed: ["Installed programs"]
}

function openSections(id) {
    return OPEN_SECTIONS[id] || []
}

function pageById(id, pages) {
    const list = pages || PAGES
    const wanted = ALIASES[id] !== undefined && !list.some(page => page.id === id) ? ALIASES[id] : id
    return list.find(page => page.id === wanted) || null
}

// A page matches when every word of the query appears in its title,
// subtitle, keywords or its category's title (case-insensitive). An empty
// query matches everything. The subtitle counts as well: Network's says
// "hotspot" and Displays' "refresh rate", and neither found its page. The
// search never sees a page itself, so the keywords carry the words of its
// sections and rows (tests/python/settings_nav_test.py fails on one they
// miss).
function matches(page, categoryTitle, query) {
    const words = String(query || "").toLowerCase().split(/\s+/).filter(word => word.length > 0)
    if (!words.length) return true
    const haystack = (page.title + " " + (page.subtitle || "") + " " + (page.keywords || "") + " " + (categoryTitle || "")).toLowerCase()
    return words.every(word => haystack.includes(word))
}

// The category with this id, or null.
function categoryById(id, categories) {
    return (categories || CATEGORIES).find(category => category.id === id) || null
}

// The category that holds the page `id` (an old id through ALIASES), or null.
function categoryOf(id, categories, pages) {
    const page = pageById(id, pages)
    if (!page) return null
    return (categories || CATEGORIES).find(category => category.pages.indexOf(page.id) >= 0) || null
}

// What a name asked for opens (`settings open NAME`, a deep link): a page
// id or an old one first - its category, scrolled to the page - and else a
// category's own id, at its top. Where the two share a name (desktop,
// notifications, power, and appearance, Theme's old id) the page is in the
// category of that name, so either reading opens the same category. Null
// for a name Settings does not have.
function resolve(asked, categories, pages) {
    if (typeof asked !== "string" || !asked.length) return null
    const page = pageById(asked, pages)
    const holder = page ? categoryOf(page.id, categories, pages) : null
    if (holder) return { category: holder.id, page: page.id }
    const category = categoryById(asked, categories)
    return category ? { category: category.id, page: "" } : null
}

// The ids of a category's pages the query finds, in the category's order
// (all of them for an empty query); unknown page ids are skipped.
function matchingPages(category, query, pages) {
    if (!category) return []
    return category.pages
        .map(id => pageById(id, pages))
        .filter(page => page !== null && matches(page, category.title, query))
        .map(page => page.id)
}

// The sidebar's rows: the categories the search leaves, { id, title, icon }
// each in display order. A category matches when any of its pages does.
function rows(query, categories, pages) {
    return (categories || CATEGORIES)
        .filter(category => matchingPages(category, query, pages).length > 0)
        .map(category => ({ id: category.id, title: category.title, icon: category.icon }))
}

// The rows by their ids, for a sidebar delegate that has only its id. The
// sidebar's Repeater runs over the id strings rather than over the rows:
// `rows()` builds new objects for every query, and a Repeater over them
// built every row again on each keystroke. Strings compare by value, so
// narrowing the search only takes rows away (testing.md pitfall 76).
function rowsById(rowList) {
    const byId = {}
    for (const row of rowList || []) byId[row.id] = row
    return byId
}

// The id `delta` steps from `current` among the listed rows, clamped to the
// ends. An unknown current one starts at the first (down) or last (up) row.
function step(rowList, current, delta) {
    const ids = (rowList || []).map(row => row.id)
    if (!ids.length) return ""
    const index = ids.indexOf(current)
    if (index < 0) return delta < 0 ? ids[ids.length - 1] : ids[0]
    return ids[Math.max(0, Math.min(ids.length - 1, index + delta))]
}

// Page ids that are in no category or in more than one (for the unit test).
function uncategorizedPages(categories, pages) {
    const counts = {}
    for (const category of categories || CATEGORIES)
        for (const id of category.pages) counts[id] = (counts[id] || 0) + 1
    return (pages || PAGES).filter(page => counts[page.id] !== 1).map(page => page.id)
}
