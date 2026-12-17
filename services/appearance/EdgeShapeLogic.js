.pragma library

// A body that hangs from a screen edge the way the notch hangs from the top: concave ears where it
// meets the edge, convex corners away from it (Notch.qml draws the top edge's; the side tab and drag
// ghost the left or right one). Unit tested in EdgeShapeTest.qml. Worked out in the edge's terms (`u`
// along it, `v` away) and mapped onto the surface: bottom and left mirror the top, so every arc turns
// the other way; right is the top turned, which keeps them.

// The parts that fit: the ear no wider than the room beside the body on the edge, the corners no
// rounder than half the body's depth or length. `round`: the far corners may take the whole depth but
// the ear (the notch's half-round side tab).
function fit(start, end, depth, ear, radius, extent, round) {
    const length = Math.max(0, end - start)
    const room = Math.max(0, Math.min(start, extent - end))
    const e = Math.max(0, Math.min(Number(ear) || 0, room, depth / 2))
    return {
        ear: e,
        radius: Math.max(0, Math.min(Number(radius) || 0, round === true ? depth - e : depth / 2, length / 2))
    }
}

// The outline as the seven segments a ShapePath takes: a start point, then
// ear, side, corner, far side, corner, side, ear - lines and arcs, each arc
// with its turn. `edge`: "top" | "bottom" | "left" | "right"; `start`/`end`:
// the body along the edge; `depth`: how far it reaches from the edge;
// `width`/`height`: the surface, whose edge it is. Never closed: the fill
// closes it along the edge.
function outline(edge, start, end, depth, ear, radius, width, height, round) {
    const vertical = edge === "left" || edge === "right"
    const extent = vertical ? height : width
    const sized = fit(start, end, depth, ear, radius, extent, round)
    const e = sized.ear, r = sized.radius
    // Along the edge, away from it -> the surface.
    const at = (u, v) => edge === "bottom" ? { x: u, y: height - v }
        : edge === "left" ? { x: v, y: u }
        : edge === "right" ? { x: width - v, y: u }
        : { x: u, y: v }
    // The notch's arcs: a concave ear turns clockwise, a convex corner the
    // other way, on the top edge and its turned copy on the right.
    const mirrored = edge === "bottom" || edge === "left"
    const concave = !mirrored
    const convex = mirrored
    const point = (u, v) => at(u, v)
    const arc = (u, v, size, clockwise) => Object.assign(point(u, v), { arc: true, radius: size, clockwise: clockwise })
    const line = (u, v) => Object.assign(point(u, v), { arc: false, radius: 0, clockwise: false })
    return {
        ear: e, radius: r,
        start: point(start - e, 0),
        segments: [
            arc(start, e, e, concave),
            line(start, depth - r),
            arc(start + r, depth, r, convex),
            line(end - r, depth),
            arc(end, depth - r, r, convex),
            line(end, e),
            arc(end + e, 0, e, concave)
        ]
    }
}
