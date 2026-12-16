.pragma library

// Web search and "open this address" for the launcher.
//
// The search engines are a fixed list; `%s` in an engine's address is the
// query, URL-encoded. Nothing here runs a process or reaches the network: the
// launcher hands the address to the session's default browser, the same way
// every other link in the shell does.

var engines = [
    { value: "duckduckgo", label: "DuckDuckGo", url: "https://duckduckgo.com/?q=%s" },
    { value: "google", label: "Google", url: "https://www.google.com/search?q=%s" },
    { value: "startpage", label: "Startpage", url: "https://www.startpage.com/sp/search?query=%s" },
    { value: "wikipedia", label: "Wikipedia", url: "https://en.wikipedia.org/w/index.php?search=%s" }
]

// A value that names none of them (the custom engine there once was) is the
// first.
function engine(value) {
    return engines.find(entry => entry.value === String(value || "")) || engines[0]
}

// The address a query goes to, or "" when there is nothing to search for.
function searchUrl(query, engineValue) {
    const text = String(query || "").trim()
    if (!text.length) return ""
    return engine(engineValue).url.replace("%s", encodeURIComponent(text))
}

// Hosts without a dot (localhost, a machine name) are not guessed at: only
// what is unmistakably an address is offered as one. The last label has to
// hold a letter, or a version number ("1.5", "v2.0") is a host too.
var ADDRESS = /^(https?:\/\/\S+|[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z0-9-]*[a-z][a-z0-9-]*(:\d+)?(\/\S*)?)$/i
var SCHEME = /^[a-z][a-z0-9+.-]*:\/\//i

function looksLikeAddress(text) {
    const value = String(text || "").trim()
    if (!value.length || /\s/.test(value)) return false
    if (SCHEME.test(value)) return /^https?:\/\//i.test(value)
    return ADDRESS.test(value)
}

// An address beyond doubt: with its scheme, a port or a path. A bare host
// ("example.org", but also "readme.md" or "photo.jpg") may be a file or an
// app's name typed in full, so the launcher offers it after the best app
// (ResultsLogic.appsMode) rather than before everything.
function addressLeads(text) {
    const value = String(text || "").trim()
    if (!looksLikeAddress(value)) return false
    if (SCHEME.test(value)) return true
    return /^[^/:]+(:\d+|\/)/.test(value)
}

// The address to open for something that looks like one.
function addressUrl(text) {
    const value = String(text || "").trim()
    if (!looksLikeAddress(value)) return ""
    return SCHEME.test(value) ? value : "https://" + value
}

function hostOf(url) {
    const match = /^https?:\/\/([^/?#]+)/i.exec(String(url || "").trim())
    return match ? match[1] : ""
}
