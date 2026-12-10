const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const src = fs.readFileSync(path.join(__dirname, "../Promoter.js"), "utf8").replace(/^\s*\.pragma\s+library\s*\r?\n/, "");
const sandbox = { module: { exports: {} }, exports: {} };
vm.runInNewContext(src, sandbox, { filename: "Promoter.js" });
const Promoter = sandbox.module.exports;

const samplePayload = {
  defaults: { browser: "zen", terminal: "com.mitchellh.ghostty", editor: "nvim" },
  binds: [
    { combo: "SUPER + B", description: "Browser", dispatcher: "exec", arg: "omarchy-launch-browser" },
    { combo: "SUPER + RETURN", description: "Terminal", dispatcher: "exec", arg: "omarchy-launch-terminal" },
    { combo: "SUPER SHIFT + A", description: "ChatGPT", dispatcher: "exec", arg: "omarchy-launch-webapp https://chatgpt.com" },
    { combo: "SUPER ALT + A", description: "ChatGPT Alt", dispatcher: "exec", arg: "omarchy-launch-webapp https://chatgpt.com" },
    { combo: "SUPER + M", description: "Music", dispatcher: "exec", arg: "omarchy-launch-or-focus-tui spotify_player" },
    { combo: "SUPER CTRL + V", description: "Clipboard manager", dispatcher: "lua", arg: 'hl.dsp.global("omarchy:panel.omarchy.clipboard")' },
    { combo: "SUPER CTRL + E", description: "Emojis", dispatcher: "lua", arg: 'hl.dsp.global("omarchy:panel.omarchy.emojis")' },
    { combo: "SUPER + S", description: "Screenshot", dispatcher: "exec", arg: "omarchy-cmd-screenshot" },
    { combo: "XF86Calculator", description: "Calculator", dispatcher: "exec", arg: "omacalc" }
  ]
};

const binds = Promoter.prepare(samplePayload);

// 1. Browser match via class or desktop entry
const browserHit = Promoter.matchWindow(binds, "zen", null);
assert.strictEqual(browserHit.combo, "SUPER + B");

// 2. Terminal match via desktop entry id (com.mitchellh.ghostty)
const termHit = Promoter.matchWindow(binds, "com.mitchellh.ghostty", { id: "com.mitchellh.ghostty.desktop" });
assert.strictEqual(termHit.combo, "SUPER + RETURN");

// 3. Webapp match (prefers shorter combo on tie)
const webHit = Promoter.matchWindow(binds, "chrome-chatgpt.com__-Default", null);
assert.strictEqual(webHit.combo, "SUPER ALT + A");

// 4. TUI match
const tuiHit = Promoter.matchWindow(binds, "org.omarchy.spotify_player", null);
assert.strictEqual(tuiHit.combo, "SUPER + M");

// 5. Lua dispatcher layer match (Omarchy 4.5+)
const clipHit = Promoter.matchLayer(binds, "omarchy-clipboard");
assert.strictEqual(clipHit.combo, "SUPER CTRL + V");

const emojiHit = Promoter.matchLayer(binds, "omarchy-emojis");
assert.strictEqual(emojiHit.combo, "SUPER CTRL + E");

// 6. Media keys are never promoted
const calcHit = Promoter.matchWindow(binds, "omacalc", null);
assert.strictEqual(calcHit, null);

// 7. Process match respects shellOnly flag
const psOut = "1 - omarchy-cmd-screenshot\n2 shell omarchy-cmd-screenshot\n";
assert.strictEqual(Promoter.matchProcesses(binds, psOut, 3, true).combo, "SUPER + S");
const psNonShell = "1 - omarchy-cmd-screenshot\n";
assert.strictEqual(Promoter.matchProcesses(binds, psNonShell, 3, true), null);

// 8. Ignore list filtering
assert.strictEqual(Promoter.isIgnored(browserHit, ["SUPER + B"]), true);
assert.strictEqual(Promoter.isIgnored(browserHit, ["zen"]), true);
assert.strictEqual(Promoter.isIgnored(browserHit, ["foot"]), false);

// 9. Key chips formatting
assert.strictEqual(JSON.stringify(Promoter.chips("SUPER CTRL + V")), JSON.stringify(["SUPER", "CTRL", "V"]));

// 10. Launcher scope detection (Dock / App Grid / Menu gtk-launch)
assert.strictEqual(Promoter.isLauncherScope("app-Hyprland-gtk\\x2dlaunch-0b3dedd1.scope"), true);
assert.strictEqual(Promoter.isLauncherScope("app-Hyprland-chromium-1234.scope"), false);

// 11. Unbound app info & bindings.lua snippet generation
const u1 = Promoter.unboundInfo("Spotify", { id: "spotify.desktop", name: "Spotify" });
assert.strictEqual(u1.key, "spotify");
assert.strictEqual(u1.name, "Spotify");
assert.strictEqual(Promoter.suggestBindSnippet(u1), 'o.bind("SUPER + ...", "Spotify", { launch = "spotify" })');

const u2 = Promoter.unboundInfo("org.gnome.Calculator", null);
assert.strictEqual(u2.key, "org.gnome.calculator");
assert.strictEqual(Promoter.suggestBindSnippet(u2), 'o.bind("SUPER + ...", "org.gnome.Calculator", { launch = "org.gnome.Calculator" })');

console.log("All Promoter.js unit tests passed!");
