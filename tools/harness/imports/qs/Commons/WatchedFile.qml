import QtQuick
import Harness

// Stand-in for the shell's Commons/WatchedFile.qml: `text` is the file's
// contents, read again on reread() and whenever `path` changes. Offscreen
// there is nothing to watch.
QtObject {
  id: root

  property string path: ""
  property string text: ""

  function reread() {
    try { text = Harness.readFile(path) } catch (e) { text = "" }
  }

  onPathChanged: reread()
}
