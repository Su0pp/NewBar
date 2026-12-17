pragma Singleton
import QtQuick
import Quickshell

// Design tokens for the bar: Material 3 Expressive roles filled with the
// Tokyo Night palette. Everything visual reads from here, nothing hardcodes
// a colour, radius, duration or font anywhere else.
//
// The token structure (colour roles, shape scale, emphasized motion) follows
// the Material 3 spec. The idea of one Theme singleton owning shape and motion
// scales is inspired by Sn3akyy1/lucid (MIT), but nothing here is copied.
Singleton {
    id: root

    // ---- Tokyo Night base palette --------------------------------------
    readonly property color tnBg: "#1a1b26"
    readonly property color tnBgDark: "#16161e"
    readonly property color tnBgHighlight: "#292e42"
    readonly property color tnTerminalBlack: "#414868"
    readonly property color tnFg: "#c0caf5"
    readonly property color tnFgDark: "#a9b1d6"
    readonly property color tnComment: "#565f89"
    readonly property color tnBlue: "#7aa2f7"
    readonly property color tnCyan: "#7dcfff"
    readonly property color tnPurple: "#bb9af7"
    readonly property color tnGreen: "#9ece6a"
    readonly property color tnYellow: "#e0af68"
    readonly property color tnOrange: "#ff9e64"
    readonly property color tnRed: "#f7768e"

    // ---- Material 3 colour roles ---------------------------------------
    // surfaces, lowest to highest elevation
    readonly property color surface: tnBgDark
    readonly property color surfaceContainerLow: "#1c1d29"
    readonly property color surfaceContainer: tnBg
    readonly property color surfaceContainerHigh: "#222436"
    readonly property color surfaceContainerHighest: tnBgHighlight

    readonly property color cOnSurface: tnFg
    readonly property color cOnSurfaceVariant: tnFgDark
    readonly property color outline: tnComment
    readonly property color outlineVariant: tnTerminalBlack

    readonly property color primary: tnBlue
    readonly property color cOnPrimary: "#14203d"
    readonly property color primaryContainer: "#2a3a66"
    readonly property color cOnPrimaryContainer: "#d6e2ff"

    readonly property color secondary: tnPurple
    readonly property color cOnSecondary: "#2a1d47"
    readonly property color secondaryContainer: "#3d2f66"
    readonly property color cOnSecondaryContainer: "#eadcff"

    readonly property color tertiary: tnCyan
    readonly property color cOnTertiary: "#0a2d3a"
    readonly property color tertiaryContainer: "#1c4756"
    readonly property color cOnTertiaryContainer: "#c7efff"

    readonly property color error: tnRed
    readonly property color cOnError: "#3b0f19"
    readonly property color errorContainer: "#5a2a3a"
    readonly property color cOnErrorContainer: "#ffd9e0"

    // ---- Shape scale (Material 3 Expressive) ---------------------------
    readonly property int shapeXs: 4
    readonly property int shapeSm: 8
    readonly property int shapeMd: 12
    readonly property int shapeLg: 16
    readonly property int shapeXl: 28
    readonly property int shapeXxl: 36
    readonly property int shapeFull: 999

    // ---- Layout --------------------------------------------------------
    readonly property int barHeight: 40       // pill height
    readonly property int barMargin: 8        // gap between screen edge and pills
    readonly property int pillGap: 8          // gap between pills
    readonly property int pillPadding: 6      // inner padding of a pill

    // ---- Type ----------------------------------------------------------
    readonly property string fontText: "Google Sans"
    // Google Sans is a variable font: Medium for ordinary text, Bold for emphasis
    readonly property int weightText: Font.Medium
    readonly property int weightBold: Font.Bold
    readonly property string fontIcon: "JetBrainsMono Nerd Font"
    readonly property int textSm: 12
    readonly property int textMd: 13
    readonly property int textLg: 16
    readonly property int iconMd: 16
    readonly property int iconLg: 20

    // Material Design icons from the Nerd Font; the codepoints sit outside the
    // BMP, hence fromCodePoint
    readonly property string glyphPrev: String.fromCodePoint(0xF04AE)
    readonly property string glyphNext: String.fromCodePoint(0xF04AD)
    readonly property string glyphPlay: String.fromCodePoint(0xF040A)
    readonly property string glyphPause: String.fromCodePoint(0xF03E4)
    readonly property string glyphChevronLeft: String.fromCodePoint(0xF0141)
    readonly property string glyphChevronRight: String.fromCodePoint(0xF0142)
    readonly property string glyphMic: String.fromCodePoint(0xF036C)
    readonly property string glyphMicOff: String.fromCodePoint(0xF036D)
    readonly property string glyphMore: String.fromCodePoint(0xF01D9)
    readonly property string glyphVolumeHigh: String.fromCodePoint(0xF057E)
    readonly property string glyphVolumeMedium: String.fromCodePoint(0xF0580)
    readonly property string glyphVolumeLow: String.fromCodePoint(0xF057F)
    readonly property string glyphVolumeMute: String.fromCodePoint(0xF0581)
    readonly property string glyphKebab: String.fromCodePoint(0xF01D9)
    readonly property string glyphCheck: String.fromCodePoint(0xF012C)
    readonly property string glyphMusic: String.fromCodePoint(0xF001)
    readonly property string glyphShuffle: String.fromCodePoint(0xF049D)
    readonly property string glyphRepeat: String.fromCodePoint(0xF0456)
    readonly property string glyphRepeatOnce: String.fromCodePoint(0xF0458)

    // ---- Motion --------------------------------------------------------
    // M3 Expressive uses springy, emphasized curves. Qt has no spring
    // easing for plain Behaviors, so OutBack stands in for the "spatial"
    // spring (it overshoots slightly) and OutCubic for the "effects" curve.
    readonly property int durShort: 120
    readonly property int durMedium: 220
    readonly property int durLong: 380
    readonly property int easeSpatial: Easing.OutBack
    readonly property int easeEffects: Easing.OutCubic
    readonly property real overshoot: 1.15
}
