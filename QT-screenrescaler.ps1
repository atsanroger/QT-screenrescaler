<#
QT-screenrescaler - launch a Qt app with a per-monitor scale factor so narrow (e.g. portrait)
monitors get enough logical width.

Usage:
  QT-screenrescaler.ps1 <path-to-exe> [app args...]
  QT-screenrescaler.ps1 -List                 # show monitors and the factors that would be used

For each monitor:  factor = min(WindowsScale, PhysicalWidth / MinLogicalWidth)
MinLogicalWidth comes from QT-screenrescaler.json (per exe name, else "default").
Factors are passed to Qt via QT_SCREEN_SCALE_FACTORS, keyed by the monitor's
friendly name (what Qt 6 uses as QScreen::name() on Windows).
#>
param(
    [switch]$List,
    [Parameter(Position = 0)][string]$Exe,
    [Parameter(Position = 1, ValueFromRemainingArguments = $true)][string[]]$AppArgs
)

$ErrorActionPreference = 'Stop'

Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public static class QtFitDisplay {
    [StructLayout(LayoutKind.Sequential)] struct LUID { public uint Low; public int High; }
    [StructLayout(LayoutKind.Sequential)] struct PATH_SOURCE { public LUID adapterId; public uint id; public uint modeInfoIdx; public uint statusFlags; }
    [StructLayout(LayoutKind.Sequential)] struct RATIONAL { public uint n; public uint d; }
    [StructLayout(LayoutKind.Sequential)] struct PATH_TARGET { public LUID adapterId; public uint id; public uint modeInfoIdx; public uint outputTechnology; public uint rotation; public uint scaling; public RATIONAL refreshRate; public uint scanLineOrdering; public int targetAvailable; public uint statusFlags; }
    [StructLayout(LayoutKind.Sequential)] struct PATH_INFO { public PATH_SOURCE sourceInfo; public PATH_TARGET targetInfo; public uint flags; }
    [StructLayout(LayoutKind.Sequential)] struct MODE_INFO { public uint infoType; public uint id; public LUID adapterId; [MarshalAs(UnmanagedType.ByValArray, SizeConst = 48)] public byte[] data; }
    [StructLayout(LayoutKind.Sequential)] struct HEADER { public uint type; public uint size; public LUID adapterId; public uint id; }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct TARGET_NAME { public HEADER header; public uint flags; public uint outputTechnology; public ushort edidManufactureId; public ushort edidProductCodeId; public uint connectorInstance; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)] public string monitorFriendlyDeviceName; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string monitorDevicePath; }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct SOURCE_NAME { public HEADER header; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string viewGdiDeviceName; }

    [DllImport("user32.dll")] static extern int GetDisplayConfigBufferSizes(uint flags, out uint numPaths, out uint numModes);
    [DllImport("user32.dll")] static extern int QueryDisplayConfig(uint flags, ref uint numPaths, [Out] PATH_INFO[] paths, ref uint numModes, [Out] MODE_INFO[] modes, IntPtr topology);
    [DllImport("user32.dll")] static extern int DisplayConfigGetDeviceInfo(ref TARGET_NAME req);
    [DllImport("user32.dll")] static extern int DisplayConfigGetDeviceInfo(ref SOURCE_NAME req);

    // GDI device name (\\.\DISPLAY6) -> monitor friendly name (DELL P2422H)
    public static Dictionary<string, string> FriendlyNames() {
        var map = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        uint np, nm;
        if (GetDisplayConfigBufferSizes(2, out np, out nm) != 0) return map; // QDC_ONLY_ACTIVE_PATHS
        var paths = new PATH_INFO[np]; var modes = new MODE_INFO[nm];
        if (QueryDisplayConfig(2, ref np, paths, ref nm, modes, IntPtr.Zero) != 0) return map;
        for (int i = 0; i < np; i++) {
            var s = new SOURCE_NAME();
            s.header.type = 1; s.header.size = (uint)Marshal.SizeOf(typeof(SOURCE_NAME));
            s.header.adapterId = paths[i].sourceInfo.adapterId; s.header.id = paths[i].sourceInfo.id;
            var t = new TARGET_NAME();
            t.header.type = 2; t.header.size = (uint)Marshal.SizeOf(typeof(TARGET_NAME));
            t.header.adapterId = paths[i].targetInfo.adapterId; t.header.id = paths[i].targetInfo.id;
            if (DisplayConfigGetDeviceInfo(ref s) == 0 && DisplayConfigGetDeviceInfo(ref t) == 0)
                map[s.viewGdiDeviceName] = t.monitorFriendlyDeviceName;
        }
        return map;
    }

    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct MONITORINFOEX { public int cbSize; public RECT rcMonitor; public RECT rcWork; public uint dwFlags; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string szDevice; }
    delegate bool MonitorEnumProc(IntPtr hMon, IntPtr hdc, IntPtr rc, IntPtr data);
    [DllImport("user32.dll")] static extern bool EnumDisplayMonitors(IntPtr hdc, IntPtr clip, MonitorEnumProc cb, IntPtr data);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool GetMonitorInfo(IntPtr hMon, ref MONITORINFOEX mi);
    [DllImport("shcore.dll")] static extern int GetDpiForMonitor(IntPtr hMon, int type, out uint dx, out uint dy);
    [DllImport("user32.dll")] static extern bool SetProcessDpiAwarenessContext(IntPtr v);

    public class Monitor { public string Device; public string Name; public int Width; public int Height; public double Scale; public bool Primary; }

    public static List<Monitor> Monitors() {
        SetProcessDpiAwarenessContext(new IntPtr(-4)); // per-monitor v2 -> physical pixels
        var names = FriendlyNames();
        var list = new List<Monitor>();
        EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, (h, dc, r, d) => {
            var mi = new MONITORINFOEX(); mi.cbSize = Marshal.SizeOf(typeof(MONITORINFOEX));
            GetMonitorInfo(h, ref mi);
            uint dx, dy; GetDpiForMonitor(h, 0, out dx, out dy);
            string fn; names.TryGetValue(mi.szDevice, out fn);
            list.Add(new Monitor {
                Device = mi.szDevice, Name = fn,
                Width = mi.rcMonitor.Right - mi.rcMonitor.Left, Height = mi.rcMonitor.Bottom - mi.rcMonitor.Top,
                Scale = dx / 96.0, Primary = (mi.dwFlags & 1) != 0 });
            return true;
        }, IntPtr.Zero);
        return list;
    }
}
"@

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$cfgPath = Join-Path $here 'QT-screenrescaler.json'
$cfg = if (Test-Path $cfgPath) { Get-Content $cfgPath -Raw | ConvertFrom-Json } else { $null }

function Get-MinWidth([string]$exeName) {
    $w = 1080
    if ($cfg) {
        if ($cfg.default -and $cfg.default.minLogicalWidth) { $w = [double]$cfg.default.minLogicalWidth }
        if ($exeName -and $cfg.apps -and $cfg.apps.PSObject.Properties[$exeName]) {
            $w = [double]$cfg.apps.$exeName.minLogicalWidth
        }
    }
    return $w
}

function Get-Factors([string]$exeName) {
    $minW = Get-MinWidth $exeName
    foreach ($m in [QtFitDisplay]::Monitors()) {
        $f = [Math]::Min($m.Scale, $m.Width / $minW)
        $f = [Math]::Max(0.5, [Math]::Floor($f * 20) / 20)   # step 0.05, never below 0.5
        [pscustomobject]@{
            Device = $m.Device; Name = $m.Name; Physical = "$($m.Width)x$($m.Height)"
            WindowsScale = $m.Scale; QtFactor = $f
            LogicalWidth = [int]($m.Width / $f); Primary = $m.Primary
        }
    }
}

if ($List) {
    $exeName = if ($Exe -eq 'ncu-ui') { 'ncu-ui.exe' } elseif ($Exe) { [IO.Path]::GetFileName($Exe) } else { $null }
    "MinLogicalWidth = $(Get-MinWidth $exeName)"
    Get-Factors $exeName | Format-Table -AutoSize
    return
}

if (-not $Exe) { throw "Usage: QT-screenrescaler.ps1 <exe> [args...]   or   QT-screenrescaler.ps1 -List" }

# Alias "ncu-ui": newest installed Nsight Compute, so upgrades don't break shortcuts.
if ($Exe -eq 'ncu-ui') {
    $Exe = Get-ChildItem 'C:\Program Files\NVIDIA Corporation' -Directory -Filter 'Nsight Compute *' |
        Sort-Object { [version]($_.Name -replace '^Nsight Compute ', '') } |
        ForEach-Object { Join-Path $_.FullName 'host\windows-desktop-win7-x64\ncu-ui.exe' } |
        Where-Object { Test-Path $_ } | Select-Object -Last 1
}
if (-not $Exe -or -not (Test-Path $Exe)) { throw "Not found: $Exe" }

$factors = Get-Factors ([IO.Path]::GetFileName($Exe)) | Where-Object Name
# Qt 6 on Windows names screens by monitor friendly name; '=' and ';' are separators.
$env:QT_SCREEN_SCALE_FACTORS = ($factors | ForEach-Object { "{0}={1}" -f $_.Name, $_.QtFactor.ToString([Globalization.CultureInfo]::InvariantCulture) }) -join ';'
$env:QT_SCALE_FACTOR_ROUNDING_POLICY = 'PassThrough'
Remove-Item Env:QT_SCALE_FACTOR -ErrorAction SilentlyContinue

$sp = @{ FilePath = $Exe; WorkingDirectory = (Split-Path -Parent $Exe) }
if ($AppArgs) {
    # Start-Process joins an array without quoting, so quote each argument ourselves
    # (file paths like "C:\My Reports\x.ncu-rep" contain spaces).
    $sp.ArgumentList = ($AppArgs | ForEach-Object {
        if ($_ -match '[\s"]') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ }
    }) -join ' '
}
Start-Process @sp
