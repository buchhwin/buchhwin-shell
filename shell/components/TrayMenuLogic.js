.pragma library

// DBusMenu marks a mnemonic with "_" and writes a real underscore as "__": the marker goes, a pair
// becomes one underscore ("snake__case" stays "snake_case").
function label(text) {
    return String(text === undefined || text === null ? "" : text)
        .replace(/__|_(?=\S)/g, match => match === "__" ? "_" : "")
}
