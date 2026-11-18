.pragma library
.import "../../theme/Looks.js" as Looks

// A look as a template (round 20): choosing a look card writes the look and
// its starting values as ordinary settings, in one setAll; each of them is
// then free to change in any look (theme/Looks.js).

// The setting paths a look card writes, with the look's values.
function settingsFor(look) {
    const id = Looks.look(look)
    const template = Looks.of(id).template
    return {
        "appearance.look": id,
        "appearance.digits": template.digits,
        "appearance.labelFont": template.labelFont,
        "appearance.accentInk": template.accentInk,
        "appearance.statusColors": template.statusColors,
        "appearance.shellRadius": template.shellRadius
    }
}

// Settings stored before looks were templates (a settings file, a profile's
// state, a shipped profile): what the look decided then becomes the
// settings it is now, once - only where `appearance.digits` is not stored
// yet, so a value chosen since is never overwritten. The Nothing look's
// corners were the slider's times 1.25; its accent and status colours the
// ink. The default look decided nothing the defaults do not say already.
function migrate(tree) {
    if (!tree || typeof tree !== "object" || Array.isArray(tree)) return tree
    const appearance = tree.appearance
    if (!appearance || typeof appearance !== "object" || appearance.digits !== undefined) return tree
    if (Looks.look(appearance.look) !== "nothing") return tree
    const radius = Number(appearance.shellRadius)
    const next = Object.assign({}, appearance, {
        digits: "dots",
        labelFont: "mono",
        accentInk: true,
        statusColors: "accent",
        shellRadius: Math.round((isFinite(radius) ? radius : 20) * 1.25)
    })
    return Object.assign({}, tree, { appearance: next })
}
