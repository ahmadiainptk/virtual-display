# virtual-display.sh

Create and manage a **virtual display** on Hyprland (Wayland), bind it to a dedicated
workspace, and set its resolution — all from the terminal. Perfect for feeding a
clean, isolated screen into OBS or Zoom without touching your main monitor's
workspaces.

## What it does

- Creates a virtual (headless) output on Hyprland
- Sets its resolution and refresh rate (any size — lower or higher than 1080p)
- Binds a workspace to it **dynamically**, so that workspace never "leaks" onto
  your main display when you switch workspaces
- Lets you name the display anything you want

## Requirements

- Hyprland (any recent version with `hyprctl output create`)
- `hyprctl` (ships with Hyprland)
- `bash`

No root, no extra packages.

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/ahmadiainptk/virtual-display/main/virtual-display.sh -o ~/.local/bin/virtual-display.sh
chmod +x ~/.local/bin/virtual-display.sh
```

Make sure `~/.local/bin` is on your `PATH`.

## Usage

```bash
# Default: display named HEADLESS-1, 1280x720@60, workspace 6
virtual-display.sh

# Custom resolution
virtual-display.sh 1280x720
virtual-display.sh 800x600 30        # resolution + refresh rate

# Custom display name
virtual-display.sh --name MYDISP
virtual-display.sh --name MYDISP 800x600 30

# Custom workspace
virtual-display.sh --ws 7

# Remove displays
virtual-display.sh off                    # remove ALL virtual displays
virtual-display.sh --name MYDISP off      # remove only the display named MYDISP

# Help
virtual-display.sh --help
```

### Flags

| Flag | Description | Default |
|------|-------------|---------|
| `--name`, `-n` | Display name | `HEADLESS-1` |
| `--ws`, `-w`   | Workspace number to bind | `6` |
| `--backend`, `-b` | `headless` (no window) or `wayland` (as a window) | `headless` |
| `--help`, `-h` | Show help | — |

Positional args: `[resolution] [refresh-rate]`.

### Environment overrides

Used only when the matching flag/arg is not given:

```bash
VIRTUAL_DISPLAY_NAME=MYDISP
VIRTUAL_DISPLAY_WS=7
VIRTUAL_DISPLAY_RES=800x600
VIRTUAL_DISPLAY_RATE=30
VIRTUAL_DISPLAY_BACKEND=wayland
```

## How it works

1. `hyprctl output create headless <name>` — creates the virtual output.
2. `hyprctl keyword monitor <name>, WxH@rate, auto, 1` — sets resolution. Headless
   defaults to 1080p but accepts any resolution this way.
3. `hyprctl keyword workspace <ws>, monitor:<name>` — binds the workspace to the
   display **dynamically** (runtime), so it survives regardless of the display name
   and never falls back to the main monitor.

The dynamic workspace binding is the key detail: a static
`workspace = N, monitor:NAME` rule in your Hyprland config can't track a display
whose name changes, so the script re-binds at runtime instead.

### Removing displays

`off` behaves differently depending on whether you name a display:

- `virtual-display.sh off` removes **all** virtual displays.
- `virtual-display.sh --name X off` removes only the one named `X`.

Virtual displays are identified by their empty `make`/`model` fields in
`hyprctl -j monitors all`. Physical monitors (eDP-1, HDMI-A-1, DP-1, ...) always
carry a `make`/`model`, so they are never touched by `off`.

## Using it with OBS / Zoom

1. Run the script to create the virtual display.
2. Put the window/app you want to share onto the bound workspace
   (`SUPER+<ws>` to switch to it, `SUPER+SHIFT+<ws>` to move a window there).
3. In OBS: add a **Screen Capture (PipeWire)** source and pick the display name
   (e.g. `HEADLESS-1` or `MYDISP`).
4. In Zoom: **Share Screen** → pick the same PipeWire output.

> Note: On Wayland, capture goes through PipeWire — do **not** use the X11
> "Display Capture" source; it only sees XWayland windows.

## Useful Hyprland commands

List active workspaces and which monitor each is on:

```bash
hyprctl workspaces
hyprctl activeworkspace            # only the focused workspace
```

List displays / monitors:

```bash
hyprctl monitors                   # active only
hyprctl monitors all               # active + inactive (incl. headless)
```

Compact versions:

```bash
hyprctl workspaces | grep -E 'workspace ID'
hyprctl monitors  | grep -E '^Monitor'
```

JSON output (for scripting):

```bash
hyprctl -j workspaces
hyprctl -j monitors
```

## Make the display permanent (auto-create on login)

Add an `exec-once` to your Hyprland config so the display is created on startup:

```conf
exec-once = virtual-display.sh --name HEADLESS-1 1280x720 60
```

(You may want a small `sleep` first so Hyprland is fully ready; e.g. wrap it in a
one-liner or use your compositor's autostart hook.)

## License

MIT
