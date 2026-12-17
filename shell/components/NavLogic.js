.pragma library

// Keyboard navigation for panels without a form: Tab in declaration order, arrows to the nearest
// control. Any usable item offering `focusOnTab` counts, whether or not it asked for Tab focus.

function usable(item) {
    if (!item || !item.visible || item.width <= 0 || item.height <= 0) return false
    if (item.enabled === false || item.enabledState === false || item.available === false) return false
    return item.activeFocusOnTab === true || item.focusOnTab !== undefined
}

// Hidden branches are skipped whole.
function focusables(root) {
    const found = []
    function walk(item) {
        if (!item || item.visible === false) return
        if (item !== root && usable(item)) {
            found.push(item)
            // A row's trailing controls (ListRow's `trailing`) are stops after the row; anything else inside
            // a stop is part of it.
            const trailing = item.trailing
            if (trailing && trailing.length !== undefined)
                for (let i = 0; i < trailing.length; ++i) walk(trailing[i])
            return
        }
        const kids = item.children || []
        for (let i = 0; i < kids.length; ++i) walk(kids[i])
    }
    walk(root)
    return found
}

// Focus can rest on a part of a control (a field's text input) rather than the control itself.
function owner(list, current) {
    for (let item = current; item; item = item.parent)
        if (list.indexOf(item) >= 0) return item
    return null
}

function tabStep(root, current, backwards) {
    const list = focusables(root)
    if (!list.length) return null
    const at = list.indexOf(owner(list, current))
    if (at < 0) return backwards ? list[list.length - 1] : list[0]
    return list[(at + (backwards ? -1 : 1) + list.length) % list.length]
}

function centre(root, item) {
    const point = item.mapToItem(root, item.width / 2, item.height / 2)
    return { x: point.x, y: point.y }
}

// The nearest control inside a cone that way wins; a sideways offset counts double, so Down picks
// the tile below rather than one diagonally beside it.
function arrowStep(root, current, dx, dy) {
    const list = focusables(root)
    if (!list.length) return null
    const from = owner(list, current)
    if (!from) return list[0]
    const origin = centre(root, from)
    let best = null, bestScore = Infinity
    for (const item of list) {
        if (item === from) continue
        const c = centre(root, item)
        const along = (c.x - origin.x) * dx + (c.y - origin.y) * dy
        if (along <= 1) continue
        const across = Math.abs((c.x - origin.x) * dy) + Math.abs((c.y - origin.y) * dx)
        // Right from a row's last tile must not climb to a header button above it.
        if (across > along * 1.5) continue
        const score = along + across * 2
        if (score < bestScore) { best = item; bestScore = score }
    }
    return best
}

// The walk can focus controls scrolled out of sight; each enclosing Flickable moves just enough to
// show the item with `air` around it. Returns how many moved.
function reveal(item, air) {
    const pad = Math.max(0, Number(air) || 0)
    let moved = 0
    let inner = item
    for (let node = item ? item.parent : null; node; node = node.parent) {
        if (node.contentItem === undefined || node.contentY === undefined || node.contentHeight === undefined) continue
        const at = inner.mapToItem(node.contentItem, 0, 0)
        if (node.height > 0 && reveals(node, "y", at.y - pad, inner.height + pad * 2)) moved += 1
        if (node.width > 0 && reveals(node, "x", at.x - pad, inner.width + pad * 2)) moved += 1
        inner = node
    }
    return moved
}

// Clamped to the list's own bounds (origin and margins, as a ListView keeps them).
function reveals(view, axis, start, size) {
    const vertical = axis === "y"
    const here = vertical ? view.contentY : view.contentX
    const span = vertical ? view.height : view.width
    const content = vertical ? view.contentHeight : view.contentWidth
    if (!(content > span)) return false
    const low = (vertical ? view.originY - view.topMargin : view.originX - view.leftMargin) || 0
    const high = Math.max(low, low + (vertical ? view.topMargin + view.bottomMargin : view.leftMargin + view.rightMargin)
                               + content - span)
    let to = here
    if (start < here) to = start
    else if (start + size > here + span) to = Math.min(start, start + size - span)
    to = Math.max(low, Math.min(high, to))
    if (Math.abs(to - here) < 0.5) return false
    if (vertical) view.contentY = to
    else view.contentX = to
    return true
}
