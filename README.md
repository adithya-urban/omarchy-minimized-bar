# omarchy-minimized-bar

Auto-hiding, floating right-edge cards for minimized windows in Omarchy (`omarchy-shell`).

- Shows only currently minimized windows (`special:minimized`)—nothing pinned, no empty bar.
- Each minimized window is its own floating rounded icon card stacked vertically on the right edge.
- Hides off the right edge automatically; hover the right edge (or press `SUPER + M` to minimize) to reveal it.
- Click an app icon to restore it to your current workspace; click `×` on the icon corner to close it directly (or right-click for a menu).

## Install

```bash
omarchy plugin add https://github.com/adithya-urban/omarchy-minimized-bar.git --enable
```

Or copy the files manually into `~/.config/omarchy/plugins/adithya.minimized-bar/`:

```bash
omarchy plugin validate ~/.config/omarchy/plugins/adithya.minimized-bar
omarchy plugin enable adithya.minimized-bar
omarchy-restart-shell
```

## Usage

- **`SUPER + M`** — minimize the active window (requires Omarchy dock visibility not set to `off`, e.g. `hidden`).
- **Hover right edge** — reveal minimized floating app cards.
- **Left-click icon** — restore window to the current workspace.
- **Click `×`** — close the minimized window directly.

## Disable / Remove

```bash
omarchy plugin disable adithya.minimized-bar
```
