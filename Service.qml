import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "Promoter.js" as Promoter

// Omarchy Key Promoter service.
//
// Zero background polling:
//   - Watches shell.appLibrary.launchSerial for Dock, App Grid, and Menu app launches.
//   - Watches Hyprland raw events for omarchy-menu closelayer (scripts & layers)
//     and configreloaded (live binding refresh).
//   - Only shows a toast when a matching Hyprland shortcut exists AND we have
//     UI-origin proof, respecting cooldown, maxReminders, and ignore settings.
Item {
  id: service

  // Injected by omarchy-shell.
  property var shell: null
  property var manifest: null
  property string omarchyPath: Quickshell.env("OMARCHY_PATH")

  readonly property string home: Quickshell.env("HOME")
  readonly property string pluginId: manifest && manifest.id ? String(manifest.id) : "go3-14.shortcut-coach"
  readonly property string pluginDir: String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "").replace(/\/$/, "")
  readonly property string statePath: home + "/.local/state/omarchy/shortcut-coach.json"

  // Settings in ~/.config/omarchy/shell.json (hot-reloads on save):
  //   { "id": "go3-14.shortcut-coach", "duration": 3500, "position": "bottom-right", "window": 3000, "showCount": true, "cooldownMs": 60000, "maxReminders": 0, "ignore": [] }
  property int duration: 3500
  property string position: "bottom-right"
  readonly property var positions: ["top-left", "top-center", "top-right", "bottom-left", "bottom-center", "bottom-right"]
  property int window: 3000
  property bool showCount: true
  property int cooldownMs: 60000
  property int maxReminders: 0
  property int suggestAfter: 5
  property var ignoreList: []

  property var binds: []
  property var counts: ({})
  property var unboundCounts: ({})
  property var lastShownAt: ({})
  property double appArmedAt: 0
  property double menuArmedAt: 0
  property int psRuns: 0
  property bool launchWatchOk: false
  property int launchWatchRetries: 0

  readonly property string appSlice: {
    var m = /\/run\/user\/(\d+)/.exec(Quickshell.env("XDG_RUNTIME_DIR") || "")
    return m ? "/sys/fs/cgroup/user.slice/user-" + m[1] + ".slice/user@" + m[1] + ".service/app.slice/app-graphical.slice" : ""
  }

  // Env marker inherited only by processes spawned by omarchy-shell.
  readonly property string shellMarker: {
    var names = ["QS_NO_RELOAD_POPUP", "QS_DISABLE_FILE_WATCHER"]
    for (var i = 0; i < names.length; i++) if (Quickshell.env(names[i])) return names[i]
    return ""
  }

  function applySettings(raw) {
    try {
      var cfg = JSON.parse(raw || "{}")
      var list = Array.isArray(cfg.plugins) ? cfg.plugins : []
      for (var i = 0; i < list.length; i++) {
        var e = list[i]
        if (!e || e.id !== service.pluginId) continue
        if (e.duration !== undefined) duration = Math.max(500, parseInt(e.duration, 10) || 3500)
        if (e.position !== undefined) {
          var pos = String(e.position)
          if (pos === "top" || pos === "bottom") pos += "-center"
          if (positions.indexOf(pos) !== -1) position = pos
        }
        if (e.window !== undefined) window = Math.max(500, parseInt(e.window, 10) || 3000)
        if (e.showCount !== undefined) showCount = e.showCount !== false
        if (e.cooldownMs !== undefined) cooldownMs = Math.max(0, parseInt(e.cooldownMs, 10) || 0)
        if (e.maxReminders !== undefined) maxReminders = Math.max(0, parseInt(e.maxReminders, 10) || 0)
        if (e.suggestAfter !== undefined) suggestAfter = Math.max(0, parseInt(e.suggestAfter, 10) || 0)
        if (Array.isArray(e.ignore)) ignoreList = e.ignore
        return
      }
    } catch (err) {}
  }

  function loadBinds(raw) {
    try {
      binds = Promoter.prepare(JSON.parse(raw || "{}"))
    } catch (err) {
      console.warn("key-promoter: could not parse keybinds:", err)
    }
  }

  function loadCounts(raw) {
    try {
      var parsed = JSON.parse(raw || "{}") || {}
      if (parsed.counts || parsed.unbound) {
        counts = parsed.counts || {}
        unboundCounts = parsed.unbound || {}
      } else {
        counts = parsed
        unboundCounts = {}
      }
    } catch (err) {
      counts = {}
      unboundCounts = {}
    }
  }

  function saveState() {
    stateFile.setText(JSON.stringify({ counts: counts, unbound: unboundCounts }, null, 2) + "\n")
  }

  function bump(combo) {
    var next = {}
    for (var k in counts) next[k] = counts[k]
    next[combo] = (next[combo] || 0) + 1
    counts = next
    saveState()
    return next[combo]
  }

  function recordUnbound(cls, entry) {
    disarmAll()
    var info = Promoter.unboundInfo(cls, entry)
    if (!info) return
    for (var i = 0; i < ignoreList.length; i++) {
      var needle = String(ignoreList[i] || "").trim().toLowerCase()
      if (needle && (needle === info.key || needle === info.name.toLowerCase())) return
    }
    var next = {}
    for (var k in unboundCounts) next[k] = unboundCounts[k]
    var prev = next[info.key] || { name: info.name, launch: info.launch, count: 0, suggested: false }
    var updated = {
      name: info.name,
      launch: info.launch,
      count: (prev.count || 0) + 1,
      suggested: !!prev.suggested
    }
    if (suggestAfter > 0 && updated.count >= suggestAfter && !updated.suggested) {
      updated.suggested = true
      toast.showSuggestion(info.name, updated.count)
    }
    next[info.key] = updated
    unboundCounts = next
    saveState()
  }

  function armApp() {
    appArmedAt = Date.now()
  }

  function armMenu() {
    menuArmedAt = Date.now()
    psRuns = 0
    psTimer.restart()
  }

  function isAppArmed() {
    return appArmedAt > 0 && (Date.now() - appArmedAt) <= window
  }

  function isMenuArmed() {
    return menuArmedAt > 0 && (Date.now() - menuArmedAt) <= window
  }

  function disarmAll() {
    appArmedAt = 0
    menuArmedAt = 0
    psTimer.stop()
  }

  function promote(bind) {
    disarmAll()
    if (!bind || !bind.combo) return
    if (Promoter.isIgnored(bind, ignoreList)) return
    var currentCount = counts[bind.combo] || 0
    if (maxReminders > 0 && currentCount >= maxReminders) return
    var now = Date.now()
    if (cooldownMs > 0 && lastShownAt[bind.combo] && (now - lastShownAt[bind.combo]) < cooldownMs) return
    lastShownAt[bind.combo] = now
    toast.show(bind.combo, bind.description, bump(bind.combo))
  }

  Component.onCompleted: {
    bindsProc.running = true
    if (appSlice) launchWatch.running = true
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = String(event.name)
      var data = String(event.data)
      if (name === "configreloaded") { bindsProc.running = true; return }
      if (name === "closelayer") {
        if (data === "omarchy-menu") service.armMenu()
        else if (data === "omarchy-dock-apps") service.armApp()
        return
      }

      if (name === "openwindow") {
        var parts = event.parse(4)
        var cls = parts.length > 2 ? parts[2] : ""
        var isTui = cls.toLowerCase().indexOf("org.omarchy.") === 0
        // Require UI-origin proof: gtk-launch scope (Dock/AppGrid/Menu),
        // or menu-armed TUI launch, or fallback when launchWatch is unavailable.
        var allowed = service.isAppArmed() || (service.isMenuArmed() && (isTui || !service.launchWatchOk))
        if (!allowed) return
        var entry = cls ? DesktopEntries.heuristicLookup(cls) : null
        var hit = Promoter.matchWindow(service.binds, cls, entry)
        if (hit) service.promote(hit)
        else service.recordUnbound(cls, entry)
      } else if (name === "openlayer") {
        if (data === "omarchy-menu") { service.menuArmedAt = 0; psTimer.stop(); return }
        if (!service.isMenuArmed()) return
        var layerHit = Promoter.matchLayer(service.binds, data)
        if (layerHit) service.promote(layerHit)
      }
    }
  }

  // Kernel-event watcher (0% idle CPU) for `uwsm-app -- gtk-launch` scopes
  // created by Dock, App Grid, and Omarchy Menu app launches.
  Process {
    id: launchWatch
    command: ["inotifywait", "-m", "-q", "-e", "create", "--format", "%f", service.appSlice]
    onStarted: { service.launchWatchOk = true; service.launchWatchRetries = 0 }
    onExited: {
      service.launchWatchOk = false
      if (service.launchWatchRetries++ < 5) launchWatchRetry.restart()
    }
    stdout: SplitParser {
      onRead: function(line) {
        if (Promoter.isLauncherScope(line)) service.armApp()
      }
    }
    stderr: StdioCollector {
      onStreamFinished: if (text.length) console.warn("key-promoter inotifywait:", text)
    }
  }

  Timer {
    id: launchWatchRetry
    interval: 5000
    onTriggered: launchWatch.running = true
  }

  // Short-lived scan only while menu-armed to catch omarchy-* scripts without a window.
  Timer {
    id: psTimer
    interval: 350
    repeat: true
    onTriggered: {
      if (!service.isMenuArmed() || service.psRuns >= 3) { psTimer.stop(); return }
      service.psRuns++
      psProc.running = true
    }
  }

  Process {
    id: psProc
    command: ["bash", "-c", [
      "ps -eo etimes=,pid=,args= | while read -r et pid args; do",
      "  [ \"$et\" -le 3 ] || continue",
      "  tag=-",
      "  if [ -n \"$1\" ] && grep -qsz \"^$1=\" \"/proc/$pid/environ\"; then tag=shell; fi",
      "  printf '%s %s %s\\n' \"$et\" \"$tag\" \"$args\"",
      "done"
    ].join("\n"), "ps-scan", service.shellMarker]
    stdout: StdioCollector {
      onStreamFinished: {
        if (!service.isMenuArmed()) return
        var hit = Promoter.matchProcesses(service.binds, text, 3, service.shellMarker !== "")
        if (hit) service.promote(hit)
      }
    }
  }

  Process {
    id: bindsProc
    command: ["bash", service.pluginDir + "/bin/keybinds"]
    stdout: StdioCollector { onStreamFinished: service.loadBinds(text) }
    stderr: StdioCollector { onStreamFinished: if (text.length) console.warn("key-promoter keybinds:", text) }
  }

  FileView {
    id: shellConfig
    path: service.home + "/.config/omarchy/shell.json"
    watchChanges: true
    printErrors: false
    onLoaded: service.applySettings(text())
    onFileChanged: reload()
  }

  FileView {
    id: stateFile
    path: service.statePath
    watchChanges: false
    atomicWrites: true
    printErrors: false
    onLoaded: service.loadCounts(text())
  }

  Toast {
    id: toast
    shell: service.shell
    duration: service.duration
    position: service.position
    showCount: service.showCount
  }

  IpcHandler {
    target: "shortcut-coach"
    function ping(): string { return "ok" }
    function reload(): string { bindsProc.running = true; return "ok" }
    function show(combo: string, description: string): string { toast.show(combo, description, 0); return "ok" }
    function hide(): string { toast.hide(); return "ok" }
    function stats(): string { return JSON.stringify(service.counts) }
    function unbound(): string {
      var out = []
      for (var k in service.unboundCounts) {
        var u = service.unboundCounts[k]
        if (!u) continue
        out.push({
          key: k,
          app: u.name || k,
          count: u.count || 0,
          suggested: !!u.suggested,
          snippet: Promoter.suggestBindSnippet(u)
        })
      }
      out.sort(function(a, b) { return b.count - a.count })
      return JSON.stringify(out)
    }
    function state(): string {
      return JSON.stringify({
        appArmed: service.isAppArmed(),
        menuArmed: service.isMenuArmed(),
        launchWatch: service.launchWatchOk,
        appSlice: service.appSlice,
        shellMarker: service.shellMarker,
        bindsCount: service.binds.length
      })
    }
    function resolved(): string {
      var out = []
      for (var i = 0; i < service.binds.length; i++) {
        var b = service.binds[i]
        if (b.sig && b.sig.kind !== "menu") out.push({ combo: b.combo, description: b.description, sig: b.sig })
      }
      return JSON.stringify(out)
    }
  }
}
