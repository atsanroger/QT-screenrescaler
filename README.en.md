# QT-screenrescaler

[繁體中文](README.md) | **English** | [日本語](README.ja.md)

Ever feel like some GUIs are just painful on a portrait monitor? Not only do they get cut off with no way to scroll,
sometimes you can't even zoom out to see the whole thing.

WHAT THE HECK!!!

I asked Claude why these GUIs can't be as easygoing as a browser,
and it said it's because they're written in Qt, not like an ordinary web page.

WHAT THE HECK!!!
So I had Claude make one.

A small tool that keeps Qt 6 apps (Nsight Compute, ParaView, …) from getting cut off on **portrait / narrow monitors**,
while your main monitor keeps its usual size.

![Nsight Compute on a portrait monitor, before and after](docs/ncu-before-after.png)

Same report, same portrait monitor (1080×1920 @150%): left is how it normally looks, right is opened with QT-screenrescaler.

## How it works

Qt 6 supports `QT_SCREEN_SCALE_FACTORS`, which lets you set **a separate scale factor for each monitor**.
It **replaces** (rather than multiplies) the Windows DPI scale.
Whichever monitor you drag a window to, Qt automatically switches to that monitor's factor.

On Windows, Qt 6 names screens by their **monitor model** (the monitor friendly name, e.g. `DELL P2422H`),
not by `\\.\DISPLAY6`.

On launch, QT-screenrescaler:

1. Uses `QueryDisplayConfig` / `GetDpiForMonitor` to get each monitor's model, physical resolution and Windows scaling.
2. Computes each monitor's factor from `minLogicalWidth` in `QT-screenrescaler.json`:
   `factor = min(Windows scale, physical width / minLogicalWidth)`, in steps of 0.05, minimum 0.5.
3. Sets `QT_SCREEN_SCALE_FACTORS` and `QT_SCALE_FACTOR_ROUNDING_POLICY=PassThrough`, then starts the app.

Example (main 1920×1080 @125%, portrait 1080×1920 @150%, `minLogicalWidth = 1080`):

| Monitor | Windows scale | QT-screenrescaler factor | Logical width |
|---|---|---|---|
| Main | 1.25 | 1.25 (unchanged) | 1536 |
| Portrait | 1.50 | 1.00 | 1080 |

## Files

| File | Purpose |
|---|---|
| `QT-screenrescaler.ps1` | Launcher |
| `QT-screenrescaler.json` | Minimum logical width each app needs |
| `register-ncu.ps1` | Makes double-clicking `.ncu-rep` / `.ncu-proj` open through QT-screenrescaler |

## Usage

Requires PowerShell 7 (`pwsh`).

```powershell
# Show the factor each monitor will use
pwsh -File QT-screenrescaler.ps1 -List ncu-ui

# Launch any Qt 6 app
pwsh -File QT-screenrescaler.ps1 "C:\path\to\app.exe" [args...]

# ncu-ui: finds the newest installed Nsight Compute (no changes needed after upgrading)
pwsh -File QT-screenrescaler.ps1 ncu-ui [report.ncu-rep]
```

### Shortcut

Set the target to:

```
pwsh.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "<QT-screenrescaler path>\QT-screenrescaler.ps1" ncu-ui
```

### Double-clicking .ncu-rep

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File register-ncu.ps1             # register
pwsh -NoProfile -ExecutionPolicy Bypass -File register-ncu.ps1 -Uninstall  # restore
```

Writes only to `HKCU\Software\Classes`; no administrator rights needed.
If the file icon goes blank after upgrading Nsight Compute, just run the registration again.

## Limitations

- Works with **Qt 6** only (Qt 5 names screens `\\.\DISPLAYn`, which isn't supported).
- Factors are read only **when the app starts**. Nsight Compute runs a single instance:
  if a window that wasn't opened through QT-screenrescaler is already open, double-clicking a report reuses that window's old factor.
- Two monitors of the **same model** can't be told apart.
- Apps started from the Start menu or by other means don't go through QT-screenrescaler.
