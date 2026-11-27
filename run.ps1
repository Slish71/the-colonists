# Build, then open the disk in WinAPE and auto-run it.
$ErrorActionPreference = 'Stop'
# A running WinAPE keeps the disk image locked, so close it first.
Get-Process WinApe -ErrorAction SilentlyContinue | Stop-Process -Confirm:$false
Start-Sleep -Milliseconds 500
& "$PSScriptRoot\build.ps1"
Start-Process -FilePath 'D:\Win APE\WinApe.exe' -WorkingDirectory 'D:\Win APE' `
    -ArgumentList "`"$PSScriptRoot\build\game.dsk`"", '/A:COLONIST'
