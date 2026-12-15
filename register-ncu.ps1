<#
Make double-clicking .ncu-rep / .ncu-proj open Nsight Compute through QT-screenrescaler.
Writes only to HKCU\Software\Classes (current user, no admin needed).

  register-ncu.ps1              # register (uses newest installed Nsight Compute)
  register-ncu.ps1 -Uninstall   # remove, back to Windows' "Open with" behaviour
#>
param([switch]$Uninstall)
$ErrorActionPreference = 'Stop'

$root  = Split-Path -Parent $MyInvocation.MyCommand.Path
$progId = 'QT-screenrescaler.ncu'
$exts  = '.ncu-rep', '.ncu-proj'
$cls   = 'HKCU:\Software\Classes'

if ($Uninstall) {
    foreach ($e in $exts) {
        if ((Get-ItemProperty "$cls\$e" -ErrorAction SilentlyContinue).'(default)' -eq $progId) {
            Remove-Item "$cls\$e" -Recurse -Force
        }
    }
    Remove-Item "$cls\$progId" -Recurse -Force -ErrorAction SilentlyContinue
    "Removed."
} else {
    $ncu = Get-ChildItem 'C:\Program Files\NVIDIA Corporation' -Directory -Filter 'Nsight Compute *' |
        Sort-Object { [version]($_.Name -replace '^Nsight Compute ', '') } |
        ForEach-Object { Join-Path $_.FullName 'host\windows-desktop-win7-x64\ncu-ui.exe' } |
        Where-Object { Test-Path $_ } | Select-Object -Last 1
    if (-not $ncu) { throw 'ncu-ui.exe not found' }
    $pwsh = (Get-Command pwsh).Source
    # "ncu-ui" alias: QT-screenrescaler resolves the newest Nsight Compute at launch time.
    $cmd = "`"$pwsh`" -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$root\QT-screenrescaler.ps1`" ncu-ui `"%1`""

    New-Item "$cls\$progId\shell\open\command" -Force | Out-Null
    Set-Item "$cls\$progId" -Value 'Nsight Compute Report'
    New-Item "$cls\$progId\DefaultIcon" -Force | Out-Null
    # Icon path is versioned; re-run this script after an Nsight upgrade to refresh it.
    Set-Item "$cls\$progId\DefaultIcon" -Value "`"$ncu`",0"
    Set-Item "$cls\$progId\shell\open\command" -Value $cmd
    foreach ($e in $exts) {
        New-Item "$cls\$e" -Force | Out-Null
        Set-Item "$cls\$e" -Value $progId
    }
    "Registered $($exts -join ', ') -> $cmd"
}

# Tell Explorer file associations changed (refresh icons).
Add-Type -Namespace Win32 -Name Shell -MemberDefinition '[DllImport("shell32.dll")] public static extern void SHChangeNotify(int e, uint f, System.IntPtr a, System.IntPtr b);'
[Win32.Shell]::SHChangeNotify(0x08000000, 0, [IntPtr]::Zero, [IntPtr]::Zero)
