pragma Singleton

import Quickshell
import QtQuick
import qs.services
import "Contrast.js" as Contrast

// Design tokens for kaerice (flat pastel): palette, fonts, card shape. The user's choices come from settings (Theme page).
Singleton {
    // fixed, the same in both modes
    readonly property color ink: "#1c1c1c"         // behind wallpapers and previews, drawn on screenshots
    readonly property color paper: "#f2f0eb"       // text on ink or on a scrim
    readonly property color scrim: "#991c1c1c"     // dim behind modal overlays
    readonly property color scrimLight: "#661c1c1c"
    readonly property color marker: "#e8335a"      // screenshot strokes: a pastel is too faint on a picture

    // by mode
    readonly property bool dark: Settings.get("theme.dark")
    readonly property color face: dark ? "#262422" : "#fffffc"      // cards, neutral pills, knobs
    readonly property color panel: dark ? ink : paper               // overlay panels, under their cards
    readonly property color text: dark ? paper : ink                // text and icons on a face
    readonly property color line: dark ? "#6e6862" : "#4a4540"      // borders, hard shadows, dividers
    readonly property color muted: dark ? "#8c8680" : "#5f5a54"     // secondary text
    readonly property color hover: dark ? "#302d2a" : paper         // hover on a face; on a panel use face (same as paper in light)
    readonly property color off: dark ? "#3a3733" : "#e4dfd6"       // toggles that are off, slider and ring tracks

    // pastels, the same in both modes; text on them is ink
    readonly property color pink: "#ffbde9"
    readonly property color lilac: "#edb8ff"
    readonly property color periwinkle: "#bfb2ff"
    readonly property color babyBlue: "#a3c9ff"
    readonly property color aqua: "#9ef7ff"
    readonly property color mint: "#adffd6"
    readonly property color lime: "#cfffb8"
    readonly property color butter: "#fff9b2"
    readonly property color apricot: "#ffd4a8"
    readonly property color red: "#ffadad"

    // one pastel per role
    readonly property color selection: lilac
    readonly property color network: periwinkle
    readonly property color bluetooth: babyBlue
    readonly property color audio: aqua
    readonly property color time: mint
    readonly property color battery: lime
    readonly property color brightness: butter
    readonly property color danger: red

    readonly property color accent: Settings.get("theme.accent")    // active / selected / alert
    readonly property color accentText: textOn(accent)              // text and icons on accent
    readonly property color highlight: tint(accent)
    // presets as "#rrggbb" text: the setting stores text, and Choice compares with ===
    readonly property var accents: [pink, lilac, periwinkle, babyBlue, aqua, mint, lime, butter, apricot, red].map(c => String(c))
    function textOn(fill: color): color { return Contrast.pick(fill, paper, ink); }
    // a color as text on a face, unless it is too faint there (a pastel in light)
    function tint(c: color): color { return Contrast.pick(face, c, text); }

    // an active element: a pastel block in light, a pastel outline and text on a face in dark
    function chipFill(c: color): color { return dark ? face : c; }
    function chipText(c: color): color { return dark ? tint(c) : textOn(c); } // a dark own accent stays readable
    function chipLine(c: color): color { return dark ? c : line; }

    // hover and press on a fill: Qt.darker would turn the dark-mode face darker still, so a neutral face uses tokens
    function hoverOf(c: color): color { return Qt.colorEqual(c, face) ? hover : Qt.darker(c, 1.06); }
    function pressOf(c: color): color { return Qt.colorEqual(c, face) ? off : Qt.darker(c, 1.10); }

    // motion, in ms
    readonly property int quick: 120    // hover and color changes
    readonly property int snap: 180     // press, toggles
    readonly property int appear: 220   // an overlay panel opening

    readonly property string font: "Maple Mono NF"
    readonly property string iconFont: "Maple Mono NF" // kept apart from font: a text font the user picks may lack the Nerd Font glyphs
    readonly property string emojiFont: "Noto Color Emoji"

    readonly property int radius: Settings.get("theme.radius")
    readonly property int border: Settings.get("theme.border")
    readonly property int shadow: Settings.get("theme.shadow")      // default hard-shadow offset
    // other sizes are written for radius 14, border 2 and a shadow of 4, and scale with the setting
    function corner(px) { return Math.round(px * radius / 14); }
    function stroke(px) { return Math.max(1, Math.round(px * border / 2)); }
    function depth(px) { return Math.round(px * shadow / 4); }
    function pill(h) { return Math.min(h / 2, corner(h)); } // round ends, square at radius 0
    readonly property int ring: stroke(2) + 3 // how far the keyboard focus ring reaches outside a control
    // the same for the bar's cards: written for a height of 38
    readonly property int barSize: Settings.get("bar.size")
    function bar(px) { return Math.round(px * barSize / 38); }
}
