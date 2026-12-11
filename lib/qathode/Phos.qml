pragma Singleton
import QtQuick
import qs.Commons as Commons
import "theme.js" as Theme

// Phosphor theme roles, read from the active Omarchy theme at runtime, and
// the Lite glow settings. One instance per copy of the kit: each plugin
// imports its own lib/qathode by a relative path, and the engine keys a
// directory's types by URL, so plugins never share or clash on this object.
//
// Roles (SPEC.md "Colour roles"):
//   phosphor  accent             headline, cursor, lit segments, focus
//   ok        green              healthy
//   warn      yellow             needs a look soon (the shell's Color.warning)
//   fault     red                alarms (the shell's Color.urgent)
//   ink       foreground         body text
//   inkDim    dark_foreground    labels, secondary text, the key line
//   track     selection          unlit segments, frame lines
//   ground / surface / deep      background / lighter_background / dark_background
// A key the theme lacks is derived from the shell's colours (theme.js).
QtObject {
  id: phos

  // Lite glow: faint copies of the glyphs or segment behind it, no shader.
  // Set false to drop every glow layer in this plugin.
  property bool glowEnabled: true
  readonly property real glowOpacity: 0.2
  readonly property real glowSpread: 1

  readonly property var named: Theme.parseColors(themeFile.text)
  readonly property var roles: Theme.roles(named, {
    accent: String(Commons.Color.accent),
    foreground: String(Commons.Color.foreground),
    background: String(Commons.Color.background),
    urgent: String(Commons.Color.urgent),
    warning: String(Commons.Color.warning)
  })

  readonly property color phosphor: roles.phosphor
  readonly property color ok: roles.ok
  readonly property color warn: roles.warn
  readonly property color fault: roles.fault
  readonly property color ink: roles.ink
  readonly property color inkDim: roles.inkDim
  readonly property color track: roles.track
  readonly property color ground: roles.ground
  readonly property color surface: roles.surface
  readonly property color deep: roles.deep

  // a blended toward b by t (0 = a, 1 = b).
  function mix(a, b, t) {
    return Theme.mix(String(a), String(b), t)
  }

  function alpha(c, a) {
    return Qt.rgba(c.r, c.g, c.b, a)
  }

  // The colour of a glow layer for ink colour c.
  function glow(c) {
    return alpha(c, glowOpacity)
  }

  // colors.toml of the active theme, as the shell's Color reads it. The
  // shell switches themes by pushing the new colours to Color over IPC, so
  // a change there re-reads the file too (once, however many colours moved).
  readonly property Commons.WatchedFile themeFile: Commons.WatchedFile {
    path: Commons.Color.currentThemePath + "/colors.toml"
  }

  function reread() {
    themeFile.reread()
  }

  readonly property Connections themeSwitch: Connections {
    target: Commons.Color
    function onAccentChanged() { Qt.callLater(phos.reread) }
    function onForegroundChanged() { Qt.callLater(phos.reread) }
    function onBackgroundChanged() { Qt.callLater(phos.reread) }
    function onUrgentChanged() { Qt.callLater(phos.reread) }
  }
}
