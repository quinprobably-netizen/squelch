pragma Singleton
import QtQuick
import Harness

// Stand-in for the shell's Commons/Color.qml, offscreen: the foundational
// colours read from <currentThemePath>/colors.toml with the shell's rules
// (loadColors is the shell's, as qathode's harness has it). The theme is
// Harness.themePath: the fourth argument of tools/shot, else the Grey Hour
// copy in tests/fixtures/themes. The card's colours follow the theme the way
// the shell's popups do.
QtObject {
  id: root

  property string currentThemePath: Harness.themePath

  readonly property var _paletteDefaults: ({
    foreground: "#cacccc",
    background: "#101315",
    accent: "#cacccc",
    urgent: "#a55555",
    warning: "#c4a35a",
    muted: "#707880"
  })

  property color foreground: _paletteDefaults.foreground
  property color background: _paletteDefaults.background
  property color accent: _paletteDefaults.accent
  property color urgent: _paletteDefaults.urgent
  property color warning: _paletteDefaults.warning
  property color muted: _paletteDefaults.muted

  readonly property QtObject popups: QtObject {
    readonly property color background: root.background
    readonly property color text: root.foreground
    readonly property color border: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.105)
  }
  readonly property QtObject tooltip: QtObject {
    readonly property color background: root.background
    readonly property color text: root.foreground
    readonly property color border: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.4)
  }

  function loadColors(raw) {
    var lines = String(raw || "").split("\n")
    var named = Object.create(null)
    var nextUrgent = _paletteDefaults.urgent
    var nextWarning = _paletteDefaults.warning
    for (var i = 0; i < lines.length; i++) {
      var match = lines[i].match(/^\s*([A-Za-z0-9_-]+)\s*=\s*(?:"(#[0-9A-Fa-f]{6})"|'(#[0-9A-Fa-f]{6})'|(#[0-9A-Fa-f]{6}))(?:\s*(?:#.*)?$)/)
      if (!match) continue
      var key = match[1]
      var value = match[2] || match[3] || match[4]
      named[key] = value
      if (key === "red" || key === "color1") nextUrgent = value
      else if (key === "yellow" || key === "color3") nextWarning = value
    }
    foreground = named.foreground || named.color7 || _paletteDefaults.foreground
    background = named.background || named.color0 || _paletteDefaults.background
    accent = named.accent || named.color4 || _paletteDefaults.accent
    urgent = nextUrgent
    warning = nextWarning
    muted = named.muted || named.color8 || foreground
  }

  function load() {
    var raw = ""
    if (currentThemePath !== "") {
      try { raw = Harness.readFile(currentThemePath + "/colors.toml") } catch (e) { raw = "" }
    }
    loadColors(raw)
  }

  onCurrentThemePathChanged: load()
  Component.onCompleted: load()
}
