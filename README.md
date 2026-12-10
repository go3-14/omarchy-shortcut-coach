# Omarchy Key Promoter

A lightweight, non-intrusive shortcut coach for [Omarchy](https://omarchy.org/). Whenever you use your mouse to launch an app or action from the **Dock**, **App Grid**, or **Omarchy Menu** that already has a keyboard shortcut in your Hyprland config, a small themed toast appears in the **bottom-right** corner showing the shortcut you could have used.

![Omarchy Key Promoter Preview](preview.png)

## Why this plugin?

- **Covers Dock, App Grid, and Omarchy Menu:** Detects GUI apps launched via `gtk-launch` from the Dock, App Grid, or Menu, plus TUI apps, web apps, shell panels, and `omarchy-*` scripts.
- **Omarchy 4.5+ `lua` dispatcher support:** Matches both `exec` bindings and `hl.dsp.global("omarchy:panel.*")` shortcuts (such as Clipboard `SUPER CTRL + V` and Emojis `SUPER CTRL + E`).
- **Reflects your own bindings:** Reads your live Hyprland bindings (including overrides and unbinds in `~/.config/hypr/bindings.lua`) via `omarchy-menu-keybindings`.
- **Matches your active theme:** Uses Omarchy's shell theme tokens (`Color.popups.*`, `Color.accent`, `BorderSurface`, `Style.*`) and respects `omarchy toggle animations`.
- **Non-annoying by design:**
  - Never triggers if no shortcut exists for that app/action.
  - Never false-triggers when you actually use a shortcut (requires UI-origin proof).
  - Click-through and focus-free (`mask: Region {}`, `WlrKeyboardFocus.None`).
  - Built-in per-shortcut cooldown (`cooldownMs`), optional mastery cap (`maxReminders`), and `ignore` list.
- **Zero idle overhead:** Event-driven via `Hyprland` raw events and a kernel-event `inotifywait` cgroup watch (0% CPU at idle; no polling loops, no `sudo`, no network access).

---

## Installation

### Via Omarchy CLI (Recommended)

```bash
omarchy plugin add https://github.com/go3-14/omarchy-key-promoter.git --enable --yes
```

### Manual / Local Development

```bash
git clone https://github.com/go3-14/omarchy-key-promoter.git ~/.config/omarchy/plugins/go3-14.key-promoter
omarchy-shell shell rescanPlugins
omarchy plugin enable go3-14.key-promoter
omarchy restart shell
```

---

## Configuration

Configure inline under `"plugins"` in `~/.config/omarchy/shell.json` (hot-reloads on save):

```json
{
  "id": "go3-14.key-promoter",
  "duration": 3500,
  "position": "bottom-right",
  "window": 3000,
  "showCount": true,
  "cooldownMs": 60000,
  "maxReminders": 0,
  "ignore": []
}
```

| Option | Default | Description |
|---|---|---|
| `duration` | `3500` | How long the toast stays visible (ms). |
| `position` | `"bottom-right"` | `top-left`, `top-center`, `top-right`, `bottom-left`, `bottom-center`, or `bottom-right`. |
| `window` | `3000` | Time window (ms) after a UI launch to match a new window/layer. |
| `showCount` | `true` | Show `×N` counter for repeated reminders. |
| `cooldownMs` | `60000` | Minimum time (ms) before reminding the same shortcut again (`0` disables cooldown). |
| `maxReminders` | `0` | Stop reminding a shortcut after `N` times (`0` = unlimited). |
| `ignore` | `[]` | List of combos, app names, or descriptions to never promote (e.g. `["SUPER + B", "foot"]`). |

---

## IPC Commands

```bash
omarchy-shell key-promoter show "SUPER + B" "Browser"  # Preview the toast
omarchy-shell key-promoter hide                        # Hide the toast
omarchy-shell key-promoter reload                      # Reload Hyprland bindings
omarchy-shell key-promoter resolved                    # Print all matchable bindings as JSON
omarchy-shell key-promoter stats                       # Print promotion counts
omarchy-shell key-promoter state                       # Print watcher and arming diagnostics
```

---

## Safety & System Impact

- **Dependencies:** Only stock Omarchy tools (`omarchy-menu-keybindings`, `inotifywait`, `jq`, `hyprctl`, `ps`).
- **Permissions:** Runs in user space, never touches `/usr/share/omarchy/`, never uses `sudo`, and makes zero network requests.
- **UI Safety:** All dynamic text uses `Text.PlainText` to prevent QML rich-text/markup injection.
- **State:** Only writes promotion counts atomically to `~/.local/state/omarchy/key-promoter.json`.

## Known Boundaries

- Clicking an **already-running** app in the Dock focuses it rather than launching a new window, so no toast is shown.
- **Top Bar widget clicks** (workspaces, audio, network, etc.) and **terminal/CLI launches** cannot be distinguished from shortcuts by a user plugin without modifying first-party bar widgets.

---

## Development & Testing

```bash
node tests/promoter.test.js
omarchy plugin validate .
```

## Uninstall

```bash
omarchy plugin remove go3-14.key-promoter
rm -f ~/.local/state/omarchy/key-promoter.json
```

## License

MIT — see [LICENSE](LICENSE).
