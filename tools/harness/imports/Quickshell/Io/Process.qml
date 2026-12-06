import QtQuick
import Harness

// Stub of Quickshell.Io.Process. Nothing is ever run.
//   [<bin>, "watch"]  the fake `squelch watch`: starts, then says the fixture
//                     (Harness.stateLine()) as one line on stdout and stays up
//   any other command an action: logged, then ok at once with {"ok":true}
// The start comes a turn after `running` is set, as a real child's does.
QtObject {
  id: p

  property var command: []
  property bool running: false
  property bool hasStarted: false
  property bool stdinEnabled: false
  property var stdout: null
  property var stderr: null
  property var writes: []
  property var signals: []

  signal started()
  signal exited(int exitCode, int exitStatus)

  function write(data) {
    writes = writes.concat([String(data)])
    if (isWatch) Harness.watchWrites = Harness.watchWrites.concat([String(data)])
  }
  function signal(sig) {
    signals = signals.concat([sig])
  }

  function say(line) {
    if (stdout && stdout.feed) stdout.feed(String(line) + "\n")
  }

  function complete(code, outText) {
    if (stdout && stdout.feed) stdout.feed(outText === undefined ? "" : String(outText))
    hasStarted = false
    running = false
    exited(code === undefined ? 0 : code, 0)
  }

  readonly property bool isWatch: command.length === 2 && command[1] === "watch"

  Component.onCompleted: Harness.registerProc(p)
  Component.onDestruction: Harness.unregisterProc(p)

  onRunningChanged: {
    if (running) {
      hasStarted = false
      Qt.callLater(p.begin)
    } else {
      hasStarted = false
    }
  }

  function begin() {
    if (!running) return
    Harness.started = Harness.started.concat([command.slice ? command.slice() : command])
    started()
    hasStarted = true
    if (Harness.manualProcesses) return
    if (isWatch) {
      if (stdout && stdout.feed) stdout.feed(Harness.stateLine() + "\n")
      return
    }
    console.log("shot: run " + JSON.stringify(command))
    if (stdout && stdout.feed) stdout.feed("{\"ok\":true}")
    hasStarted = false
    running = false
    exited(0, 0)
  }
}
