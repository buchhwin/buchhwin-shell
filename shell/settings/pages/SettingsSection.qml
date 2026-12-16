import qs.theme
import qs.shell.components

// The name the settings pages use for the shared CardSection. Kept so the
// pages do not have to change; new code outside settings uses CardSection.
CardSection {
    id: section
    // The words of its rows, for a lazy one (CardSection.lazyBody): folded,
    // it has built none, and a search for one of them opened the page's
    // first section instead (SettingsPanel.sectionNames). The rows' labels
    // and choices and the hint words a search would use, with the German
    // the page's own keywords carry. tests/python/settings_keywords_test.py
    // holds them to the rows' labels.
    property string keywords: ""
    // Opened and closed by its title, as Windows' settings (round 20).
    // Open by itself; Settings closes all but a page's first as the page
    // loads (SettingsPanel.openFirstSection), and a link opens its section.
    // Only a section with much in it (round 20: a fold around one or two
    // rows, as on Updates, was one more thing to open, not less to read).
    // A lazy one (CardSection.lazyBody, round 22) is one to open by itself.
    collapsible: title.length > 0 && (lazyBody !== null || contentCount >= Metrics.settingsFoldFrom)
}
