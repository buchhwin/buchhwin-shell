import qs.theme
import qs.services
import qs.shell.components

// The name the settings pages use for the shared CardSection. Kept so the
// pages do not have to change; new code outside settings uses CardSection.
CardSection {
    id: section
    // A setting path of this section, whose scope is said in the title's "i"
    // after the section's own hint: the same in every profile. It used to be a line of its
    // own under the description, and with the descriptions it made the pages a
    // wall of small print. Empty, or a setting of the profile, says nothing.
    property string scope: ""
    hintNote: !section.scope.length ? "" : LayoutService.scopeNote(section.scope)
    // Opened and closed by its title, as Windows' settings (round 20).
    // Open by itself; Settings closes all but a page's first as the page
    // loads (SettingsPanel.openFirstSection), and a link opens its section.
    // Only a section with much in it (round 20: a fold around one or two
    // rows, as on Updates, was one more thing to open, not less to read).
    // A lazy one (CardSection.lazyBody, round 22) is one to open by itself.
    collapsible: title.length > 0 && (lazyBody !== null || contentCount >= Metrics.settingsFoldFrom)
}
