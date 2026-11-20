.pragma library

// Pure helpers for the settings sidebar (shell/settings/SettingsPanel.qml):
// page list, groups, search filtering and keyboard navigation.

// Page ids are used by IPC `settings open PAGE`, the launcher `@` entries and
// the page file names (id "lockScreen" → pages/LockScreenPage.qml). The
// subtitle belongs here with the rest of a page's metadata: it used to be a
// hard-wired ternary chain in SettingsPanel, where 12 of 23 pages had none and
// a new page silently got none.
const PAGES = [
    { id: "theme", subtitle: "The look, dark or light, the accent, the fonts and the animations", title: "Theme", icon: "󰉼", keywords: "blur windows behind transparent durchsichtig status colors statusfarben small headings überschriften digits ziffern dots punkte ink tinte theme look looks nothing default dot matrix dots digits light dark mode accent color colour from wallpaper apps kde gtk plasma color scheme follow use the shell in restore colors at logout automatic switches by the clock by the sun sunset sunrise app icons need a restart font fonts interface monospace text size animations animation style speed balanced snappy bouncy smooth preset presets windows workspaces pop in slide grow fade motion thema aussehen hell dunkel dunkelmodus hellmodus akzent farbe schrift schriftart textgröße schriftgröße größe animationen geschwindigkeit stil federnd fenster arbeitsflächen bewegung automatisch sonne sonnenuntergang sonnenaufgang uhrzeit wiederherstellen abmelden symbole neustart punkte ziffern punktmatrix panel panels shell background opacity individual windows transparency blur corners border borders width gaps screen edge round dim behind effects cursor mouse theme size darstellung transparenz unschärfe ecken rahmen rahmenbreite abstand bildschirmrand abdunkeln effekte mauszeiger night nightlight night light blue temperature hours schedule mode by the sun sunset sunrise nachtlicht blaulicht farbtemperatur zeitplan color colour filter filters grayscale greyscale colorblind color-blind protanopia deuteranopia tritanopia inverted red-green blue-yellow farbfilter graustufen farbenblind rot-grün invertiert" },
    { id: "wallpaper", subtitle: "Choose a wallpaper or set up a slideshow", title: "Wallpaper", icon: "󰸉", keywords: "wallpaper slideshow folder background hintergrundbild diashow ordner current images interval order random favorites favourites aktuell bilder intervall reihenfolge zufällig favoriten light dark theme each pair use shared hell dunkel thema" },
    { id: "lockScreen", subtitle: "The lock screen, the login screen behind it, fingerprint and security key unlock", title: "Lock screen", icon: "󰍁", keywords: "like shell security key yubikey fido fido2 u2f pam_u2f pin token hardware key sicherheitsschlüssel schlüssel lock screen password clock blur avatar media power buttons fingerprint fprintd reader enroll sperrbildschirm sperren passwort fingerabdruck corners default arrangement layout ecken anordnung standard polkit admin administrator dialogs prompts sudo pam passwortdialog login screen sddm greeter theme background blur accent font date anmeldung anmeldebildschirm hintergrund akzent schrift datum wallpaper colors family hintergrundbild farbe schriftart" }, // Icons.lock
    { id: "profiles", icon: "\u{f05d2}", subtitle: "Your profiles: a desktop and its settings each", title: "Profiles", keywords: "profile profiles switch duplicate reset rename remove factory state profil profile wechseln duplizieren zurücksetzen umbenennen entfernen werkszustand restore wiederherstellen" }, // Icons.profile
    { id: "desktop", icon: "󱂵", subtitle: "Clock, the screen corner, messages on screen, clipboard and drives", title: "Desktop extras", keywords: "screen corner hot corner bottom right rest control center one column ecke bildschirmecke unten rechts kontrollzentrum pin pinned pins anheften angeheftet clock hints indicators osd volume brightness clipboard history removable drives usb stick sd card external disk uhr hinweise anzeige zwischenablage laufwerke time format 12 hours 24 automatically folder notify connected save sound microphone mtp encrypted zeitformat uhrzeit ordner bildrate ton benachrichtigen verbunden speichern automatisch forget logout entries vergessen abmelden einträge messages toasts audio output changes charger plugged vpn connects disconnects caps lock meldungen ausgabe ladegerät eingesteckt feststelltaste system full almost warn warning space free low speicherplatz voll festplatte warnen date order day month short dates numbers numeric formats locale datum reihenfolge tag monat zahlen formate sprache shell alacritty daemon fast new windows one process transparency transparenz opacity" },
    { id: "dock", subtitle: "Pinned and running apps at the edge of the screen", title: "Dock", icon: "\u{f1888}", keywords: "transparency transparenz opacity shape floating attached on the edge notch form schwebend angedockt am rand dock taskbar task bar pinned pins running apps favorites favourites autohide auto-hide intellihide hide magnification zoom edge taskleiste angeheftet laufende programme ausblenden vergrößerung rand start menu start button startmenü startmenue startknopf startschaltfläche saturn behavior visibility position width icon size distance magnify pointer presets layout look transparency keyboard verhalten sichtbarkeit breite symbolgröße abstand voreinstellungen tastatur transparenz minimize minimise minimized restore buttons unread counts badge badges notifications previews preview thumbnails window windows wheel volume sound click front minimieren wiederherstellen ungelesen vorschau fenster mausrad lautstärke" }, // Icons.dock
    { id: "bar", subtitle: "Choose the desktop mode, workspaces and build your own bar", title: "Bar & notch", icon: "󰘔", keywords: "width breite bar pills notch island shape pill form pille visibility always auto-hide autohide hidden edge sichtbarkeit ausblenden automatisch rand desktop mode panel top leiste modus oben kerbe insel workspaces arbeitsflächen keep empty close desktops offen halten schließen edge position style size preset events fullscreen hidden level monitors notifications number panels reserve space windows exclusive track changes volume brightness rand stil größe vollbild ausgeblendet monitore benachrichtigungen anzahl platz reservieren lautstärke helligkeit widgets desktop mode layout editor clock date weather calendar arrange move group style add remove edit modus oberfläche anordnen verschieben gruppieren stil hinzufügen entfernen bearbeiten hidden ausgeblendet command commands script output every interval seconds minutes glyph name click run tray background apps temperature befehl befehle skript ausgabe intervall sekunden minuten symbol klick ausführen hintergrund temperatur" },
    { id: "notifications", subtitle: "Popups, history and Do Not Disturb", title: "Notifications", icon: "󰂚", keywords: "dnd do not disturb popup benachrichtigungen nicht stören duration ends mute automatically fullscreen gaming games steam gamescope history dauer stumm stummschalten vollbild spiele automatisch verlauf apps focused fokussiert sharing share shared screen screencast presenting call teilen bildschirm präsentieren anruf citrix wfica muted exceptions ausnahmen another instead elsewhere anderer summary missed meanwhile verpasst zusammenfassung sound sounds play ton töne klang abspielen keep across restarts restart neustart earlier früher behalten never teams outlook web pwa reply antworten timers timer ring runs alarm sound clock focus session wecker klingeln ton fokus sitzung" },
    // Its pinned apps are the start menu's "Pinned" grid as well ("Pin to
    // Start"), so the start menu's words find it too, beside the Dock page
    // with its own pins.
    { id: "launcher", subtitle: "Modes, pinned apps for the launcher and the start menu, web and file search", title: "Launcher", icon: "󰍉", keywords: "launcher look style simple grid aussehen stil einfach raster search web engine duckduckgo google startpage wikipedia url address files plocate pin pinned pins pin to start start menu startmenü startmenue angeheftet anheften suche suchmaschine web adresse dateien starter results windows window switch recent folders vs code visual studio vscode codium conversions conversion convert units unit currency currencies exchange rates fetch qalc run command terminal ergebnisse fenster zuletzt ordner umrechnen umrechnung einheiten währung wechselkurse befehl ausführen" }, // Icons.search
    { id: "shortcuts", subtitle: "Key combinations for the shell, windows and your own apps and commands", title: "Shortcuts", icon: "󰥻", keywords: "shortcuts keyboard shortcuts hotkeys keybindings key bindings keys custom command super tastenkürzel tastenkombination kurzbefehle tastatur action touchpad gestures aktion gesten passthrough citrix remote desktop vm windows key full screen spread over screens span monitors durchreichen fernzugriff vollbild bildschirme verteilen itself" },
    { id: "calendar", subtitle: "Events from the KDE calendars and published links next to the clock, and the weather's place", title: "Calendar & weather", icon: "󰸗", keywords: "events google akonadi merkuro dashboard kalender termine colors source upcoming hint lead time reminder farben quelle anstehend hinweis vorlaufzeit erinnerung link links url ics ical webcal publish published outlook subscribe name join meeting meetings teams zoom webex read-only verknüpfung abonnieren veröffentlichen besprechung beitreten weather display place city location temperature open-meteo dashboard wetter ort stadt standort temperatur detect unit units fahrenheit celsius refresh erkennen einheit aktualisieren accounts account online google nextcloud caldav carddav dav groupware ical file imap pop3 mail email contacts calendar akonadi kde pim sync add remove wizard konten konto zugang hinzufügen entfernen synchronisieren kalender kontakte e-mail postfach" },
    { id: "network", subtitle: "Wi-Fi, hotspot and VPN connections", title: "Network", icon: "󰤨", keywords: "wi-fi wifi vpn netzwerk wlan ethernet cable lan ip address active details status wireguard kabel ip-adresse aktiv sign-in sign in notice captive portal hotel guest login anmelden anmeldung hinweis" },
    { id: "bluetooth", subtitle: "Pair and manage Bluetooth devices", title: "Bluetooth", icon: "󰂯", keywords: "devices pair geräte koppeln nearby visible discoverable sichtbar nähe low battery warning headphones headset mouse keyboard akku niedrig warnung kopfhörer maus tastatur" },
    { id: "kdeConnect", subtitle: "Pair your phone with KDE Connect to share files, the clipboard and notifications", title: "Phone", icon: "󰄜", keywords: "kde connect phone android iphone smartphone tablet pair ping find my phone ring send files share clipboard battery handy telefon koppeln dateien senden zwischenablage akku devices available requests geräte verfügbar anfragen" },
    { id: "displays", subtitle: "Arrangement, resolution, refresh rate and scaling", title: "Displays", icon: "󰍹", keywords: "display monitor resolution hz scaling monitore auflösung skalierung enabled scale orientation rotation rotate portrait adaptive sync vrr freesync position x11 xwayland sharp applications aktiviert drehung ausrichtung hochformat bildwiederholrate scharf anwendungen mirror mirroring duplicate extend projector beamer presentation switcher laptop only external brightness ddc ddcutil spiegeln duplizieren erweitern präsentation helligkeit extern fullscreen direct scanout vollbild" }, // Icons.monitor
    { id: "audio", subtitle: "Output, input and the volume of each app", title: "Audio", icon: "󰕾", keywords: "sound volume microphone ton lautstärke mikrofon applications apps channels details level meter pipewire name anwendungen kanäle pegel mute key mutes every microphones push talk hold stummschalten taste alle mikrofone sprechen halten media player visualizer popup cava bars music musik visualisierung balken" },
    { id: "input", subtitle: "Keyboard, touchpad, mouse and touchpad gestures", title: "Input", icon: "󰌌", keywords: "keyboard layout touchpad mouse pointer scrolling repeat rate gestures swipe pinch eingabe tastatur maus zeiger scrollen wiederholrate gesten wischen speed acceleration sensitivity variant delay natural tap click disable typing direction create workspace end match vs code geschwindigkeit beschleunigung empfindlichkeit variante verzögerung natürliches antippen klicken deaktivieren richtung arbeitsfläche" },
    { id: "power", subtitle: "Battery and mains behavior, idle, sleep and the lid", title: "Power", icon: "󰁹", keywords: "bar notch number zahl symbol battery charger plugged in ac profile screen off lock sleep lid close stay awake caffeine hour unplugged turned charge limit limiting 100 once trip preserve health ladegrenze lighter effects blur motion reduced effekte energie akku netzteil profil bildschirm aus sperren bereitschaft deckel zuklappen wach status colors colours green accent charging vpn statusfarben grün akzent laden low warnings warn dim closes suspend idle hibernate performance balanced power saver schwach warnung abdunkeln ruhezustand leerlauf leistung locked gesperrt" },
    // Every program with a launcher entry, where it came from and its
    // uninstall (InstalledService). Not "dock", "menu" or "pinned", and
    // not "work": those words find exactly the pages that have them
    // (SettingsNavTest).
    { id: "installed", subtitle: "Installed programs, default apps and what starts at login", title: "Apps", icon: "󰏗", keywords: "autostart installed programs program software apps applications uninstall remove delete package packages pacman aur flatpak flatpaks web app browser size version console terminal tools also installiert programme deinstallieren entfernen löschen paket pakete größe anwendungen default applications browser email file manager terminal text editor images pdf video music archives open with mime standard anwendungen standardprogramme öffnen mit startup login apps kde connect start anmelden system standard xdg" },
    { id: "updates", subtitle: "System packages and Flatpaks that can be updated", title: "Updates", icon: "󰚰", keywords: "updates upgrade software packages dnf zypper pacman aur paru flatpak discover security check aktualisierungen pakete sicherheit automatically install notify shell automatisch installieren benachrichtigen core quickshell hyprland qt news arch pacnew pacdiff configuration files name changes changelog what's new after neuigkeiten kern konfigurationsdateien änderungen" },
    { id: "about", subtitle: "This session, the system and the versions it runs on", title: "About", icon: "󰋼", keywords: "system fedora opensuse leap arch version info buchhwin-shell tour welcome rundgang willkommen health doctor session-check check fix problems warnings sudo command recent changes commits changelog what's new whats gesundheit prüfung probleme befehl änderungen neuigkeiten" } // Icons.info
]

// Sidebar sections in display order; every page id belongs to exactly one.
const GROUPS = [
    // The look: the theme and the panels, the wallpaper, and the screens
    // before you are in (the lock screen's page carries the login screen).
    { key: "personalization", title: "Look", pages: ["theme", "wallpaper", "lockScreen"] },
    // Bar & notch before Widgets: both shipped profiles run the notch, so the
    // bar page is the one in use and Widgets mostly says "hidden" there.
    { key: "desktop", title: "Desktop", pages: ["profiles", "bar", "dock", "desktop", "notifications", "launcher", "shortcuts"] },
    { key: "connectivity", title: "Connectivity", pages: ["network", "bluetooth", "kdeConnect"] },
    { key: "devices", title: "Devices", pages: ["displays", "audio", "input", "power"] },
    { key: "apps", title: "Programs", pages: ["installed", "updates"] },
    // The calendar (with the weather on its page) is set once and feeds more
    // than the dashboard - the notch, widgets, the clock's hints -, so it sits
    // low, next to Accounts, where its calendars come from.
    { key: "system", title: "System", pages: ["calendar", "about"] }
]

// Pages that live inside another since round 20 (26 pages were too many):
// their old ids - IPC `settings open appearance`, deep links, the launcher -
// open the page that holds them now, whose search words carry theirs.
const ALIASES = { appearance: "theme", widgets: "bar", defaultApps: "installed", autostart: "installed", accounts: "calendar" }
// And the section of the page they became (round 21): Default apps sit
// under the whole program list, and a link to them landed at its top.
const ALIAS_SECTIONS = { widgets: "Desktop widgets", defaultApps: "Default apps", autostart: "Apps at login", accounts: "KDE PIM" }

function aliasSection(id) {
    return ALIAS_SECTIONS[id] || ""
}

// The sections a page opens with (round 20): what most visits are for. Any
// other section with much in it is a title to open; a page not named here
// opens on its first.
const OPEN_SECTIONS = {
    theme: ["Look", "Theme", "Panels"], audio: ["Output", "Input"], bar: ["Notch", "Bar"],
    bluetooth: ["Bluetooth", "My devices", "Nearby devices"], network: ["Wi-Fi", "VPN"],
    displays: ["Arrangement", "Display"], dock: ["Presets", "Behavior"],
    input: ["Keyboard", "Mouse and pointer", "Touchpad"], notifications: ["Do Not Disturb", "Popups"],
    power: ["Battery", "Power profile", "Sleep"], profiles: ["Profiles", "This profile"],
    wallpaper: ["Current wallpaper", "Images"], updates: ["Software updates"], launcher: ["Look", "Modes"],
    lockScreen: ["Lock screen", "What the lock screen shows"], calendar: ["Source"], desktop: ["Clock"],
    kdeConnect: ["KDE Connect", "My devices"], shortcuts: ["Custom shortcuts", "All shortcuts"],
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
// subtitle, keywords or group title (case-insensitive). An empty query
// matches everything. The subtitle counts as well: Network's says "hotspot"
// and Displays' "refresh rate", and neither found its page. The search never
// sees a page itself, so the keywords carry the words of its sections and
// rows (tests/python/settings_nav_test.py fails on one they miss).
function matches(page, groupTitle, query) {
    const words = String(query || "").toLowerCase().split(/\s+/).filter(word => word.length > 0)
    if (!words.length) return true
    const haystack = (page.title + " " + (page.subtitle || "") + " " + (page.keywords || "") + " " + (groupTitle || "")).toLowerCase()
    return words.every(word => haystack.includes(word))
}

// Flat sidebar rows: { kind: "heading", key, title } before the pages of each
// group, { kind: "page", id, title, icon, group } per page. Groups without a
// matching page get no heading; unknown page ids in a group are skipped.
function rows(query, groups, pages) {
    const groupList = groups || GROUPS
    const pageList = pages || PAGES
    const result = []
    for (const group of groupList) {
        const matching = group.pages
            .map(id => pageById(id, pageList))
            .filter(page => page !== null && matches(page, group.title, query))
        if (!matching.length) continue
        result.push({ kind: "heading", key: group.key, title: group.title })
        // `first` and `last` let the sidebar draw one card behind each group,
        // the same surface the page's own sections use on the right.
        matching.forEach((page, index) => result.push({
            kind: "page", id: page.id, title: page.title, icon: page.icon, group: group.key,
            first: index === 0, last: index === matching.length - 1
        }))
    }
    return result
}

// A row's key in the sidebar: "h:" and the group for a heading, "p:" and the
// id for a page. The sidebar's Repeater runs over these strings rather than
// over the rows themselves: `rows()` builds new objects for every query, and
// a Repeater over them built all 34 sidebar rows again on every keystroke
// (about 30 ms). Strings compare by value, so narrowing the search only
// takes rows away and widening it adds them (testing.md pitfall 76).
function rowKey(row) {
    return row.kind === "heading" ? "h:" + row.key : "p:" + row.id
}

// The rows by their keys, for a delegate that has only its key.
function rowsByKey(rowList) {
    const byKey = {}
    for (const row of rowList || []) byKey[rowKey(row)] = row
    return byKey
}

// The index in `rowList` of the heading over the page `id` (the first row of
// its group), -1 when the page is not listed. Revealing a page scrolls to
// that heading where it fits, so the group's card is not cut square under
// the search field with its name above the fold.
function headingIndex(rowList, id) {
    const list = rowList || []
    const index = list.findIndex(row => row.kind === "page" && row.id === id)
    for (let at = index; at >= 0; --at)
        if (list[at].kind === "heading") return at
    return -1
}

// Page ids of the rows in display order (headings skipped).
function pageIds(rowList) {
    return (rowList || []).filter(row => row.kind === "page").map(row => row.id)
}

// Page id `delta` steps from `current` among the visible pages, clamped to the
// ends. An unknown current page starts at the first (down) or last (up) page.
function step(rowList, current, delta) {
    const ids = pageIds(rowList)
    if (!ids.length) return ""
    const index = ids.indexOf(current)
    if (index < 0) return delta < 0 ? ids[ids.length - 1] : ids[0]
    return ids[Math.max(0, Math.min(ids.length - 1, index + delta))]
}

// Page ids that are in no group or in more than one (for the unit test).
function ungroupedPages(groups, pages) {
    const counts = {}
    for (const group of groups || GROUPS)
        for (const id of group.pages) counts[id] = (counts[id] || 0) + 1
    return (pages || PAGES).filter(page => counts[page.id] !== 1).map(page => page.id)
}
