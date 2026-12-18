.pragma library
.import "../../services/overview/OverviewLogic.js" as Overview

// What the overview's keys have selected, as an index into its stops (`stops` below): the
// windows the search leaves and, while nothing is typed, the workspace cards too. Kept
// beside the overview: it is the panel's own key handling, not a fact about the compositor.
// The index never goes below zero: a -1 kept through a list change made `flat[-1]` throw in
// every thumbnail's binding.

// The selection after the list changed to `count` entries.
function clamp(selected, count) {
    const last = Math.max(0, (Number(count) || 0) - 1)
    const index = Math.floor(Number(selected) || 0)
    return Math.max(0, Math.min(index, last))
}

// One step back (-1) or on (+1), held at both ends.
function step(selected, delta, count) {
    return clamp(clamp(selected, count) + delta, count)
}

// The stops the keys walk, in the order the overview draws them: row by row (one per
// monitor), card by card, each card's windows in reading order and then the card itself, a
// row's "New workspace" card last. While a search is typed only the matching windows are
// stops: a card cannot match a query.
// `rows` is OverviewLogic.groups(), `titles` the live titles OverviewLogic.matches takes. Each
// stop is { kind: "window" | "card" | "new", key, row, card, workspace } with `window` (a
// window's entry) or `entry` (the card's).
function stops(rows, query, titles) {
    const typed = String(query || "").trim().length > 0
    const result = []
    const list = rows || []
    list.forEach((row, rowIndex) => {
        const cards = (row.workspaces || []).concat(row.newCard ? [row.newCard] : [])
        cards.forEach((card, cardIndex) => {
            const windows = (card.windows || []).filter(window => Overview.matches(window, query, titles))
                .sort((a, b) => a.y - b.y || a.x - b.x)
            for (const window of windows)
                result.push({ kind: "window", key: "w:" + window.address, row: rowIndex, card: cardIndex,
                              workspace: card.id, window: window })
            if (typed) return
            const fresh = card.placeholder === true
            result.push({ kind: fresh ? "new" : "card", key: fresh ? "n:" + row.monitor : "c:" + card.id,
                          row: rowIndex, card: cardIndex, workspace: card.id, entry: card })
        })
    })
    return result
}

// The stop the overview opens on: what is in front - the window focused last on the focused
// monitor's active workspace - when `rows` (OverviewLogic.groups(), the stops' rows) are
// given; else, and while a search is typed (no rows), the first window; else the first stop.
function openingIndex(list, rows) {
    const all = list || []
    const lines = rows || []
    const front = lines.findIndex(row => row && row.focused)
    let best = -1
    if (front >= 0) {
        all.forEach((stop, index) => {
            if (stop.kind !== "window" || stop.row !== front) return
            const card = (lines[front].workspaces || [])[stop.card]
            if (!card || card.active !== true) return
            if (best < 0 || stop.window.focusOrder < all[best].window.focusOrder) best = index
        })
    }
    if (best >= 0) return best
    const found = all.findIndex(stop => stop.kind === "window")
    return found >= 0 ? found : 0
}

// Where the selection is once the stops changed: on the same stop when it is
// still there (a window opened or closed elsewhere moves every index after
// it), else at the index it had, held inside the list.
function indexOf(list, key, fallback) {
    const found = key ? (list || []).findIndex(stop => stop.key === key) : -1
    return found >= 0 ? found : clamp(fallback, (list || []).length)
}

// Up (-1) and Down (+1): the nearest card in the monitor's row above or below. A row is one
// line of cards that scrolls sideways (Overview's rowFlick): from any card the next row is
// the other monitor's, and the card there nearest by its place in the row. From a window
// they go by the card it is on. Where there is no row that way (a single monitor, the first
// or the last row, or a search that leaves windows only) they step like Left and Right, so
// the arrows never go dead.
function vertical(list, selected, delta) {
    const all = list || []
    const current = clamp(selected, all.length)
    const here = all[current]
    const lines = []
    all.forEach((stop, index) => {
        if (stop.kind === "window") return
        let last = lines[lines.length - 1]
        if (!last || last.row !== stop.row) {
            last = { row: stop.row, cards: [] }
            lines.push(last)
        }
        last.cards.push({ column: stop.card, index: index })
    })
    const at = here ? lines.findIndex(line => line.row === here.row) : -1
    const target = at >= 0 ? lines[at + (delta < 0 ? -1 : 1)] : null
    if (!target) return step(current, delta < 0 ? -1 : 1, all.length)
    let best = target.cards[0]
    for (const card of target.cards)
        if (Math.abs(card.column - here.card) < Math.abs(best.column - here.card)) best = card
    return best.index
}
