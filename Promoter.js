.pragma library

// Pure matching and formatting logic for Omarchy Key Promoter.
// Zero QML state lives here so every function can be unit-tested with Node.

function basename(path) {
  var p = String(path || "")
  var i = p.lastIndexOf("/")
  return i >= 0 ? p.slice(i + 1) : p
}

function shellSplit(input) {
  var out = []
  var cur = ""
  var quote = ""
  var has = false
  var s = String(input || "")
  for (var i = 0; i < s.length; i++) {
    var ch = s[i]
    if (quote) {
      if (ch === quote) quote = ""
      else cur += ch
    } else if (ch === "'" || ch === '"') {
      quote = ch
      has = true
    } else if (ch === " " || ch === "\t") {
      if (has || cur.length) { out.push(cur); cur = ""; has = false }
    } else {
      cur += ch
    }
  }
  if (has || cur.length) out.push(cur)
  return out
}

function stripWrappers(tokens) {
  var t = tokens.slice()
  while (t.length) {
    var head = basename(t[0])
    if ((head === "uwsm-app" || head === "setsid") && t[1] === "--") { t.splice(0, 2); continue }
    if (head === "uwsm" && t[1] === "app" && t[2] === "--") { t.splice(0, 3); continue }
    if (head === "uwsm-app" || head === "setsid" || head === "exec" || head === "nohup") { t.splice(0, 1); continue }
    if (head === "bash" || head === "sh" || head === "env") { t.splice(0, 1); continue }
    break
  }
  return t
}

function webappSignature(url, cmd) {
  var u = String(url || "").replace(/^[a-z]+:\/\//i, "")
  var slash = u.indexOf("/")
  var host = (slash >= 0 ? u.slice(0, slash) : u).toLowerCase()
  var path = slash >= 0 ? u.slice(slash + 1) : ""
  path = path.replace(/[?#].*$/, "").replace(/\/+$/, "")
  return { kind: "webapp", host: host, path: path.replace(/\//g, "_").toLowerCase(), cmd: cmd }
}

function signatureForCommand(command, defaults) {
  var tokens = stripWrappers(shellSplit(command))
  if (!tokens.length) return null
  var t0 = basename(tokens[0])
  var d = defaults || {}

  if (t0 === "omarchy-launch-webapp") return webappSignature(tokens[1], t0)
  if (t0 === "omarchy-launch-or-focus-webapp") return webappSignature(tokens[2], t0)
  if (t0 === "omarchy-launch-tui" || t0 === "omarchy-launch-or-focus-tui") {
    var rest = tokens.slice(1)
    var appId = ""
    if (rest.length && rest[0].indexOf("--app-id=") === 0) { appId = rest[0].slice(9); rest = rest.slice(1) }
    if (!appId && rest.length) appId = "org.omarchy." + basename(rest[0])
    return appId ? { kind: "tui", value: appId.toLowerCase(), cmd: t0 } : null
  }
  if (t0 === "omarchy-launch-or-focus") {
    var inner = tokens.length > 2 ? signatureForCommand(tokens.slice(2).join(" "), d) : null
    return inner || (tokens[1] ? { kind: "app", value: String(tokens[1]).toLowerCase(), cmd: t0 } : null)
  }
  if (t0 === "omarchy-launch-browser") return { kind: "app", value: String(d.browser || "").toLowerCase(), cmd: t0 }
  if (t0 === "omarchy-launch-nautilus" || t0 === "omarchy-launch-nautilus-cwd") return { kind: "app", value: "nautilus", cmd: t0 }
  if (t0 === "omarchy-launch-terminal") {
    var term = String(d.terminal || "").toLowerCase().replace(/\.desktop$/, "")
    return term ? { kind: "app", value: term, cmd: t0 } : { kind: "cmd", cmd: t0 }
  }
  if (t0.indexOf("omarchy-menu") === 0) return { kind: "menu", cmd: t0 }
  if (t0 === "omarchy-shell") {
    for (var i = 1; i < tokens.length; i++) {
      if (/^[a-z0-9_-]+\.[a-z0-9_-]+$/i.test(tokens[i])) {
        return { kind: "layer", value: tokens[i].replace(/\./g, "-").toLowerCase(), cmd: t0 }
      }
    }
    return null
  }
  if (t0.indexOf("omarchy-") === 0) return { kind: "cmd", cmd: t0 }
  return { kind: "app", value: t0.toLowerCase(), cmd: t0 }
}

// Parse Omarchy 4.5+ Lua dispatchers such as:
//   hl.dsp.global("omarchy:panel.omarchy.clipboard")
//   hl.dsp.global("omarchy:menu.root")
function signatureForLua(arg) {
  var s = String(arg || "")
  var panel = /hl\.dsp\.global\(\s*["']omarchy:panel\.([a-z0-9_.-]+)["']\s*\)/i.exec(s)
  if (panel) {
    return { kind: "layer", value: panel[1].replace(/\./g, "-").toLowerCase(), cmd: "lua" }
  }
  var menu = /hl\.dsp\.global\(\s*["']omarchy:menu\.([a-z0-9_.-]+)["']\s*\)/i.exec(s)
  if (menu) {
    return { kind: "menu", cmd: "lua" }
  }
  return null
}

function signature(bind, defaults) {
  if (!bind) return null
  if (bind.dispatcher === "exec") return signatureForCommand(bind.arg, defaults)
  if (bind.dispatcher === "lua") return signatureForLua(bind.arg)
  return null
}

function isMediaKey(combo) {
  var parts = String(combo || "").split(" + ")
  return /^XF86/i.test(parts[parts.length - 1] || "")
}

function modCount(combo) {
  var parts = String(combo || "").split(" + ")
  if (parts.length < 2) return 0
  return parts[0].split(/\s+/).filter(function(p) { return p.length }).length
}

function prepare(payload) {
  var data = payload || {}
  var binds = Array.isArray(data.binds) ? data.binds : []
  var out = []
  for (var i = 0; i < binds.length; i++) {
    var b = binds[i]
    var combo = String(b.combo || "")
    var media = isMediaKey(combo)
    out.push({
      combo: combo,
      description: String(b.description || ""),
      dispatcher: String(b.dispatcher || ""),
      arg: String(b.arg || ""),
      mods: modCount(combo),
      media: media,
      sig: media ? null : signature(b, data.defaults)
    })
  }
  return out
}

function pick(candidates) {
  var best = null
  for (var i = 0; i < candidates.length; i++) {
    var c = candidates[i]
    if (!best
        || c.score > best.score
        || (c.score === best.score && c.bind.mods < best.bind.mods)
        || (c.score === best.score && c.bind.mods === best.bind.mods && c.bind.combo.length < best.bind.combo.length)) {
      best = c
    }
  }
  return best ? best.bind : null
}

function isIgnored(bind, ignoreList) {
  if (!bind || !Array.isArray(ignoreList) || !ignoreList.length) return false
  var combo = String(bind.combo || "").toLowerCase()
  var desc = String(bind.description || "").toLowerCase()
  var val = bind.sig && bind.sig.value ? String(bind.sig.value).toLowerCase() : ""
  var cmd = bind.sig && bind.sig.cmd ? String(bind.sig.cmd).toLowerCase() : ""
  for (var i = 0; i < ignoreList.length; i++) {
    var needle = String(ignoreList[i] || "").trim().toLowerCase()
    if (!needle) continue
    if (needle === combo || needle === desc || needle === val || needle === cmd) return true
  }
  return false
}

function matchWindow(binds, cls, entry) {
  var c = String(cls || "").toLowerCase()
  if (!c) return null
  var entryId = ""
  var entryCmd = ""
  if (entry) {
    entryId = basename(entry.id || "").toLowerCase().replace(/\.desktop$/, "")
    var cmd = entry.command && entry.command.length ? entry.command[0] : (entry.execString ? shellSplit(entry.execString)[0] : "")
    entryCmd = basename(cmd || "").toLowerCase()
  }
  var web = /^(?:chrome|chromium|brave|msedge|vivaldi)-(.+?)__(.*?)-default$/i.exec(c)

  var found = []
  for (var i = 0; i < binds.length; i++) {
    var s = binds[i].sig
    if (!s) continue
    var score = 0
    if (s.kind === "app" && s.value) {
      if (s.value === c) score = 20
      else if (entryCmd && s.value === entryCmd) score = 15
      else if (entryId && s.value === entryId) score = 12
    } else if (s.kind === "tui") {
      if (s.value === c) score = 25
    } else if (s.kind === "webapp" && web) {
      if (web[1].toLowerCase() === s.host) score = (web[2].toLowerCase() === s.path) ? 30 : 8
    }
    if (score) found.push({ score: score, bind: binds[i] })
  }
  return pick(found)
}

function matchLayer(binds, namespace) {
  var ns = String(namespace || "").toLowerCase()
  if (!ns) return null
  var found = []
  for (var i = 0; i < binds.length; i++) {
    var s = binds[i].sig
    if (s && s.kind === "layer" && s.value === ns) found.push({ score: 1, bind: binds[i] })
  }
  return pick(found)
}

// systemd unit created by `uwsm-app -- gtk-launch ...` (used by Dock, App Grid, and Menu).
function isLauncherScope(unitName) {
  return /gtk(\\x2d|-)launch/i.test(String(unitName || ""))
}

function matchProcesses(binds, psOutput, maxAgeSeconds, shellOnly) {
  var lines = String(psOutput || "").split("\n")
  var young = {}
  for (var i = 0; i < lines.length; i++) {
    var m = /^\s*(\d+)\s+(\S+)\s+(.*)$/.exec(lines[i])
    if (!m) continue
    if (parseInt(m[1], 10) > maxAgeSeconds) continue
    if (shellOnly && m[2] !== "shell") continue
    var tokens = stripWrappers(shellSplit(m[3]))
    for (var t = 0; t < tokens.length && t < 3; t++) {
      var name = basename(tokens[t])
      if (name.indexOf("omarchy-") === 0) { young[name] = true; break }
    }
  }
  var found = []
  for (var b = 0; b < binds.length; b++) {
    var s = binds[b].sig
    if (s && s.kind === "cmd" && young[s.cmd]) found.push({ score: 1, bind: binds[b] })
  }
  return pick(found)
}

function chips(combo) {
  var parts = String(combo || "").split(" + ")
  var out = []
  if (parts.length >= 2) {
    var mods = parts[0].split(/\s+/)
    for (var i = 0; i < mods.length; i++) if (mods[i]) out.push(mods[i])
    out.push(parts.slice(1).join(" + "))
  } else if (parts[0]) {
    out.push(parts[0])
  }
  return out
}

function unboundInfo(cls, entry) {
  var c = String(cls || "").trim()
  if (!c && (!entry || !entry.id)) return null
  var entryId = entry && entry.id ? basename(entry.id).replace(/\.desktop$/i, "") : ""
  var key = (entryId || c).toLowerCase()
  var name = entry && entry.name ? String(entry.name) : (entryId || c)
  var launch = entryId || c
  return { key: key, name: name, launch: launch }
}

function suggestBindSnippet(info) {
  if (!info || !info.launch) return ""
  var safeName = String(info.name || info.launch).replace(/\\/g, "\\\\").replace(/"/g, '\\"')
  var safeLaunch = String(info.launch).replace(/\\/g, "\\\\").replace(/"/g, '\\"')
  return 'o.bind("SUPER + ...", "' + safeName + '", { launch = "' + safeLaunch + '" })'
}

if (typeof module !== "undefined" && module.exports) {
  module.exports = {
    prepare: prepare,
    matchWindow: matchWindow,
    matchLayer: matchLayer,
    matchProcesses: matchProcesses,
    isLauncherScope: isLauncherScope,
    isIgnored: isIgnored,
    chips: chips,
    unboundInfo: unboundInfo,
    suggestBindSnippet: suggestBindSnippet
  }
}
