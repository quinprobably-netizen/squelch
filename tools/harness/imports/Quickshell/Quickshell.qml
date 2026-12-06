pragma Singleton
import QtQuick
import Harness

// Stub of the Quickshell singleton: a fixed HOME (SquelchService builds the
// squelch path from it), and detached launches are recorded, never run.
QtObject {
  function env(name) { return name === "HOME" ? "/home/example" : "" }
  function execDetached(args) {
    Harness.detached = Harness.detached.concat([args])
    if (!Harness.manualProcesses) console.log("shot: execDetached " + JSON.stringify(args))
  }
}
