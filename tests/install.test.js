"use strict"
// Verifies install.sh destination safety (symlink refusal before cargo/install)
// and thin-bundle deployment into a normal directory.
const test = require("node:test")
const assert = require("node:assert/strict")
const cp = require("node:child_process")
const fs = require("node:fs")
const os = require("node:os")
const path = require("node:path")

const ROOT = path.join(__dirname, "..")
const INSTALL_SH = path.join(ROOT, "install.sh")

function makeFixture(t) {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "squelch-install-test-"))
  t.after(() => fs.rmSync(tmp, { recursive: true, force: true }))

  const home = path.join(tmp, "home")
  const configHome = path.join(tmp, "config")
  const cacheHome = path.join(tmp, "cache")
  const binDir = path.join(home, ".local", "bin")
  const pluginsRoot = path.join(configHome, "omarchy", "plugins")
  const pluginDir = path.join(pluginsRoot, "qqq.squelch")
  const stubBin = path.join(tmp, "stub-bin")
  const logFile = path.join(tmp, "stub.log")

  fs.mkdirSync(binDir, { recursive: true })
  fs.mkdirSync(pluginsRoot, { recursive: true })
  fs.mkdirSync(cacheHome, { recursive: true })
  fs.mkdirSync(stubBin, { recursive: true })

  // Stub cargo so tests never run a full release build and can detect whether
  // install.sh aborted before invoking cargo.
  const cargoStub = path.join(stubBin, "cargo")
  fs.writeFileSync(
    cargoStub,
    `#!/usr/bin/env bash
set -euo pipefail
echo "cargo $*" >> "$STUB_LOG"
mkdir -p "$CARGO_TARGET_DIR/release"
printf '#!/usr/bin/env bash\\necho new-squelch\\n' > "$CARGO_TARGET_DIR/release/squelch"
chmod +x "$CARGO_TARGET_DIR/release/squelch"
`,
    { mode: 0o755 }
  )

  // Stub pkill so tests never signal a live desktop `squelch watch` process.
  const pkillStub = path.join(stubBin, "pkill")
  fs.writeFileSync(
    pkillStub,
    `#!/usr/bin/env bash
echo "pkill $*" >> "$STUB_LOG"
exit 0
`,
    { mode: 0o755 }
  )

  // Use real `omarchy` if installed, otherwise provide a minimal validator stub.
  const hasRealOmarchy =
    cp.spawnSync("bash", ["-c", "command -v omarchy"], { encoding: "utf8" }).status === 0
  if (!hasRealOmarchy) {
    const omarchyStub = path.join(stubBin, "omarchy")
    fs.writeFileSync(
      omarchyStub,
      `#!/usr/bin/env bash
set -euo pipefail
echo "omarchy $*" >> "$STUB_LOG"
test -f "$3/manifest.json"
`,
      { mode: 0o755 }
    )
  }

  function runInstall() {
    return cp.spawnSync("bash", [INSTALL_SH], {
      cwd: ROOT,
      encoding: "utf8",
      env: {
        ...process.env,
        HOME: home,
        XDG_CONFIG_HOME: configHome,
        XDG_CACHE_HOME: cacheHome,
        CARGO_TARGET_DIR: path.join(cacheHome, "target"),
        STUB_LOG: logFile,
        PATH: `${stubBin}:${process.env.PATH || "/usr/bin:/bin"}`,
      },
    })
  }

  return { tmp, home, binDir, pluginDir, logFile, runInstall }
}

test("install.sh aborts before cargo when plugin_dir symlinks to another checkout", (t) => {
  const fx = makeFixture(t)
  const otherCheckout = path.join(fx.tmp, "other-checkout")
  fs.mkdirSync(path.join(otherCheckout, "backend"), { recursive: true })
  fs.mkdirSync(path.join(otherCheckout, "tests"), { recursive: true })
  fs.mkdirSync(path.join(otherCheckout, ".git"), { recursive: true })
  fs.writeFileSync(path.join(otherCheckout, "backend", "Cargo.toml"), "[package]\nname='keep'\n")
  fs.writeFileSync(path.join(otherCheckout, "tests", "keep.test.js"), "// keep\n")
  fs.writeFileSync(path.join(otherCheckout, ".git", "HEAD"), "ref: refs/heads/master\n")

  // Pre-existing binary must not be replaced when symlink check aborts.
  const existingBin = path.join(fx.binDir, "squelch")
  fs.writeFileSync(existingBin, "original-binary", { mode: 0o755 })

  fs.symlinkSync(otherCheckout, fx.pluginDir)

  const res = fx.runInstall()
  assert.notEqual(res.status, 0, "expected non-zero exit on symlink destination")
  assert.match(res.stderr, /symlink/i)

  // Cargo must never have been invoked.
  assert.equal(fs.existsSync(fx.logFile), false, "cargo/pkill must not run before symlink guard")

  // Symlink, target checkout files, and existing binary are all untouched.
  assert.equal(fs.lstatSync(fx.pluginDir).isSymbolicLink(), true)
  assert.equal(fs.readlinkSync(fx.pluginDir), otherCheckout)
  assert.equal(fs.existsSync(path.join(otherCheckout, "backend", "Cargo.toml")), true)
  assert.equal(fs.existsSync(path.join(otherCheckout, "tests", "keep.test.js")), true)
  assert.equal(fs.existsSync(path.join(otherCheckout, ".git", "HEAD")), true)
  assert.equal(fs.readFileSync(existingBin, "utf8"), "original-binary")
})

test("install.sh aborts cleanly before cargo on a dangling symlink", (t) => {
  const fx = makeFixture(t)
  const missingTarget = path.join(fx.tmp, "does-not-exist")
  const existingBin = path.join(fx.binDir, "squelch")
  fs.writeFileSync(existingBin, "original-binary", { mode: 0o755 })

  fs.symlinkSync(missingTarget, fx.pluginDir)

  const res = fx.runInstall()
  assert.notEqual(res.status, 0, "expected non-zero exit on dangling symlink")
  assert.match(res.stderr, /symlink/i)
  assert.equal(fs.existsSync(fx.logFile), false, "cargo must not run on dangling symlink")
  assert.equal(fs.lstatSync(fx.pluginDir).isSymbolicLink(), true)
  assert.equal(fs.readlinkSync(fx.pluginDir), missingTarget)
  assert.equal(fs.readFileSync(existingBin, "utf8"), "original-binary")
})

test("install.sh deploys only the validated thin bundle into a normal directory", (t) => {
  const fx = makeFixture(t)
  // Pre-seed stale repo clutter in the normal directory to verify pruning.
  fs.mkdirSync(path.join(fx.pluginDir, "backend"), { recursive: true })
  fs.mkdirSync(path.join(fx.pluginDir, ".git"), { recursive: true })
  fs.writeFileSync(path.join(fx.pluginDir, "backend", "stale.rs"), "// stale\n")
  fs.writeFileSync(path.join(fx.pluginDir, "Panel.qml.bak"), "// stale backup\n")

  const res = fx.runInstall()
  assert.equal(res.status, 0, `install.sh failed:\nstdout: ${res.stdout}\nstderr: ${res.stderr}`)

  assert.equal(fs.lstatSync(fx.pluginDir).isDirectory(), true)
  assert.equal(fs.lstatSync(fx.pluginDir).isSymbolicLink(), false)

  // Runtime bundle present.
  for (const rel of [
    "manifest.json",
    "qmldir",
    "Panel.qml",
    "SquelchService.qml",
    "Model.js",
    "assets",
    "components",
    "i18n",
    "lib",
    "pages",
  ]) {
    assert.equal(fs.existsSync(path.join(fx.pluginDir, rel)), true, `expected ${rel}`)
  }

  // Non-runtime / repo / stale files absent.
  for (const rel of ["backend", "tests", "tools", "docs", ".git", "install.sh", "README.md", "Panel.qml.bak"]) {
    assert.equal(fs.existsSync(path.join(fx.pluginDir, rel)), false, `did not expect ${rel}`)
  }

  // Binary installed.
  const installedBin = path.join(fx.binDir, "squelch")
  assert.equal(fs.existsSync(installedBin), true)
  assert.match(fs.readFileSync(installedBin, "utf8"), /new-squelch/)
})
