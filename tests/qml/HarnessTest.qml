import Quickshell
import QtQuick
import "Harness.js" as T

ShellRoot {
    Component.onCompleted: {
        T.eq(1 + 1, 2, "addition")
        T.near(0.1 + 0.2, 0.3, "floating point", 1e-12)
        T.throwsError(() => { throw new Error("x") }, "throws")
        // What JSON cannot write is not equal to what it writes instead.
        T.ok(!T.same(NaN, null), "NaN is not null")
        T.ok(!T.same(Infinity, null), "Infinity is not null")
        T.ok(!T.same(function () {}, undefined), "a function is not undefined")
        T.ok(!T.same([NaN], [null]), "NaN in a list is not null")
        T.ok(!T.same({ a: undefined }, {}), "an undefined member is not a missing one")
        T.ok(!T.same([undefined], [null]), "undefined in a list is not null")
        T.ok(T.same(undefined, undefined) && T.same(NaN, NaN) && T.same({ a: [1, "x"] }, { a: [1, "x"] }),
             "the same values are still the same")
        T.ok(T.same(-0, 0), "-0 compares as 0")
        T.ok(!T.same("undefined", undefined) && !T.same("NaN", NaN), "a string of the same name is not the value")
        T.eq(T.format(NaN) + " " + T.format({ a: undefined }), "NaN {\"a\":undefined}", "and a failure names them")
        T.ok(!T.same(new Date(NaN), null) && !T.same({ d: new Date("x") }, { d: null }), "an invalid Date is not null")
        T.ok(T.same(new Date(0), new Date(0)) && !T.same(new Date(0), new Date(1)), "valid Dates still compare by time")
        T.ok(!T.same(new Map([[1, 2]]), new Map()) && !T.same(new Set([1]), new Set()) && !T.same(new Map(), {}),
             "a Map or Set is compared by its contents, not as {}")
        T.ok(T.same(new Map([[1, 2]]), new Map([[1, 2]])), "the same Map is the same")
        // A TypeError or ReferenceError is a missing function, not the refusal
        // throwsError looks for: it counts as a failure (taken back here).
        const before = T.failures.length
        T.throwsError(() => { const gone = null; return gone.length }, "probe")
        T.throwsError(() => notDefinedAnywhere(), "probe")
        T.ok(T.failures.length === before + 2 && /TypeError/.test(T.failures[before]) && /ReferenceError/.test(T.failures[before + 1]),
             "throwsError fails on a TypeError or ReferenceError and names it")
        T.failures.splice(before, 2)
        T.finish("HarnessTest")
    }
}
