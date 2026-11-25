import Quickshell
import QtQuick
import "Harness.js" as T
import "../../services/prompt/PromptLogic.js" as P

// The prompt's copy in the accent (services/prompt/PromptLogic.js).
ShellRoot {
    Component.onCompleted: {
        const user = [
            'format = """',
            "$os\\",
            "[os]",
            "$directory\\",
            '$character"""',
            "[os]",
            "disabled = false",
            'style = "bold blue"',
            "",
            "[os.symbols]",
            'Arch = "A "',
            'style = "not this one"',
            "",
            "[directory]",
            "style = 'bold cyan' # the path",
            'home_symbol = "H "',
            "",
            "[directory.substitutions]",
            '"Documents" = "D "',
            "",
            "[git_branch]",
            'style = "bold magenta"',
            ""
        ].join("\n")
        const copy = P.derive(user, "#50A6E2", "").split("\n")
        const original = user.split("\n")
        T.eq(copy.length, original.length, "line for line")
        T.eq(copy[7], 'style = "bold #50a6e2"', "[os]: bold kept, the colour is the accent")
        T.eq(copy[14], 'style = "bold #50a6e2" # the path', "[directory]: a literal string and its comment")
        T.eq(copy[11], 'style = "not this one"', "[os.symbols] is another table")
        T.eq(copy[21], 'style = "bold magenta"', "other tables stay")
        T.eq(copy.slice(0, 5), original.slice(0, 5), "a [os] inside the format string is no header")
        T.eq(copy.filter((line, i) => line !== original[i]).length, 2, "nothing else changes")

        T.eq(P.derive(user, "#50a6e2", "made by the shell").split("\n")[0], "# made by the shell", "the note on top")
        T.eq(P.derive(user, "blue", ""), user, "no #rrggbb: every style as it was")
        T.eq(P.derive(null, "#50a6e2", ""), null, "nothing read: nothing")
        T.eq(P.derive("", "#50a6e2", ""), "", "an empty file stays empty")
        const plain = '[character]\nsuccess_symbol = "[>](bold cyan)"\n'
        T.eq(P.derive(plain, "#50a6e2", ""), plain, "neither table there: the file as it is")
        T.eq(P.derive("[os]\ndisabled = false\n\n[time]\n", "#50a6e2", ""),
             '[os]\nstyle = "bold #50a6e2"\ndisabled = false\n\n[time]\n', "a table without a style gets one in bold")
        T.eq(P.derive("[ directory ]  # mine\r\nstyle = \"cyan\"\r\n", "#50a6e2", ""),
             "[ directory ]  # mine\r\nstyle = \"#50a6e2\"\r\n", "spaces, a comment and CRLF; no modifier, none added")

        T.eq(P.styleWith("bold italic fg:blue bg:#101010", "#50a6e2"), "bold italic #50a6e2 bg:#101010",
             "modifiers and the background stay, the foreground goes")
        T.eq(P.styleWith("", "#50a6e2"), "#50a6e2", "no style: the accent alone")

        T.eq(P.sourcePath("", "", "/c/buchhwin-shell/starship.toml", "/h"), "/h/.config/starship.toml",
             "nothing set: Starship's own place in the home directory")
        T.eq(P.sourcePath("", "/c/buchhwin-shell/starship.toml", "/c/buchhwin-shell/starship.toml", "/h"),
             "/h/.config/starship.toml", "STARSHIP_CONFIG that is the copy: never its own source")
        T.eq(P.sourcePath("", "/x/mine.toml", "/c/buchhwin-shell/starship.toml", "/h"), "/x/mine.toml",
             "a STARSHIP_CONFIG of the user's own")
        T.eq(P.sourcePath("/x/kept.toml", "/c/buchhwin-shell/starship.toml", "/c/buchhwin-shell/starship.toml", "/h"),
             "/x/kept.toml", "the one the session had before it set its own")
        T.finish("PromptTest")
    }
}
