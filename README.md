# Omarchy Shortcut Coach

Stop reaching for the mouse out of habit when a keyboard shortcut already exists.

**Shortcut Coach** is a lightweight Omarchy shell plugin that quietly watches for apps and panels opened via the **Dock**, **App Grid**, or **Omarchy Menu** and flashes a small, themed reminder in the corner of your screen with the exact Hyprland keybinding from your personal config.

![Shortcut Coach bottom-right toast](preview.png)

## The Problem It Solves

Learning a tiling desktop's shortcuts is slow when you keep clicking pinned icons on the Dock or picking entries from the menu—and most shortcut reminders either only watch a single launcher, break on custom `~/.config/hypr/bindings.lua` overrides, or nag you so often that you turn them off.

Shortcut Coach fixes this in four ways:

1. **Catches Dock & App Grid clicks, not just the Menu:** By watching `app-graphical.slice` for `gtk-launch` cgroup scopes alongside Hyprland's `closelayer` events, it catches mouse launches from the **Dock**, the **App Grid**, and the **Omarchy Menu** alike.
2. **Understands Omarchy 4.5+ `lua` bindings:** Alongside classic `exec` binds, it parses `hl.dsp.global("omarchy:panel.*")` dispatchers so panels like Clipboard and Emojis are matched accurately.
3. **Zero false triggers & zero nagging:**
   - One-off apps without a shortcut stay silent; only apps you open repeatedly (`suggestAfter: 5` by default) surface a one-time hint to add a bind.
   - Pressing a shortcut directly never triggers a reminder—even right after dismissing a menu with `Escape`.
   - Built-in per-shortcut cooldown (`cooldownMs`), an optional mastery limit (`maxReminders`), and an `ignore` list keep it quiet.
   - Click-through and focus-free (`mask: Region {}`, `WlrKeyboardFocus.None`).
4. **Native look & zero idle CPU:** Styled with Omarchy's active theme tokens (`Color.popups.*`, `Color.accent`, `BorderSurface`, `Style.*`) and driven by kernel `inotify` + Hyprland events—no polling loops, no `sudo`, no network traffic.

---

## Install

```bash
omarchy plugin add https://github.com/go3-14/omarchy-shortcut-coach.git --enable --yes
```

Or install manually:

```bash
git clone https://github.com/go3-14/omarchy-shortcut-coach.git ~/.config/omarchy/plugins/go3-14.shortcut-coach
omarchy-shell shell rescanPlugins
omarchy plugin enable go3-14.shortcut-coach
omarchy restart shell
```

---

## Options

Add or edit the plugin entry in `~/.config/omarchy/shell.json` (changes hot-reload on save):

```json
{
  "id": "go3-14.shortcut-coach",
  "duration": 3500,
  "position": "bottom-right",
  "window": 3000,
  "showCount": true,
  "cooldownMs": 60000,
  "maxReminders": 0,
  "suggestAfter": 5,
  "ignore": []
}
```

- `duration` (`3500`): Toast visibility time in milliseconds.
- `position` (`"bottom-right"`): `"top-left"`, `"top-center"`, `"top-right"`, `"bottom-left"`, `"bottom-center"`, or `"bottom-right"`.
- `window` (`3000`): Match window in milliseconds after a UI launch event.
- `showCount` (`true`): Displays `×N` for repeated misses.
- `cooldownMs` (`60000`): Minimum milliseconds before reminding the same shortcut again (`0` disables cooldown).
- `maxReminders` (`0`): Stop reminding a shortcut once shown `N` times (`0` = always).
- `suggestAfter` (`5`): After an unbound app is mouse-launched `N` times, show a one-time `NO BIND` suggestion (`0` disables suggestions while still tracking for `unbound`).
- `ignore` (`[]`): Combos, app names, or descriptions to skip (e.g. `["SUPER + B", "foot"]`).

---

## CLI / IPC

```bash
omarchy-shell shortcut-coach show "SUPER + B" "Browser"  # Preview the toast
omarchy-shell shortcut-coach hide                        # Dismiss the toast
omarchy-shell shortcut-coach reload                      # Re-read Hyprland bindings
omarchy-shell shortcut-coach resolved                    # List all matchable shortcuts (JSON)
omarchy-shell shortcut-coach stats                       # Show reminder counts (JSON)
omarchy-shell shortcut-coach unbound                     # List mouse-launched unbound apps + o.bind() snippets
omarchy-shell shortcut-coach state                       # Inspect watcher & arming state
```

---

## Scope & Safety

- Uses only stock Omarchy utilities (`omarchy-menu-keybindings`, `inotifywait`, `jq`, `hyprctl`, `ps`).
- Never modifies `/usr/share/omarchy/`, never requests `sudo`, and makes no network connections.
- Renders all dynamic text with `Text.PlainText` and writes stats atomically to `~/.local/state/omarchy/shortcut-coach.json`.
- **Platform boundaries:** Focusing an already-running Dock window, clicking Top Bar widgets (workspaces, audio, network), or launching apps from a terminal/file manager does not trigger a reminder.

---

## Testing & Removal

```bash
node tests/promoter.test.js
omarchy plugin validate .
```

To remove:

```bash
omarchy plugin remove go3-14.shortcut-coach
rm -f ~/.local/state/omarchy/shortcut-coach.json
```

MIT License — see [LICENSE](LICENSE).
