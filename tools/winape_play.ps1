# Play a sequence of keys in WinAPE, e.g.
#   powershell -File tools\winape_play.ps1 -keys "space,wait3,right*5,B,right,down*4,space"
# Names: space tab esc enter B F R D G up down left right; "x*N" repeats; "waitN" sleeps N s.
param([string]$keys)
$codes = @{ space = 0x39; tab = 0x0F; esc = 0x01; enter = 0x1C; B = 0x30; F = 0x21; R = 0x13;
            D = 0x20; G = 0x22; T = 0x14; comma = 0x33; dot = 0x34; up = 0x48; down = 0x50; left = 0x4B; right = 0x4D }
$ext = @('up', 'down', 'left', 'right')
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
foreach ($k in $keys.Split(',')) {
    $k = $k.Trim()
    if ($k -match '^wait([\d.]+)$') { Start-Sleep -Milliseconds ([double]$matches[1] * 1000); continue }
    $n = 1
    if ($k -match '^(\w+)\*(\d+)$') { $k = $matches[1]; $n = [int]$matches[2] }
    for ($i = 0; $i -lt $n; $i++) {
        if ($ext -contains $k) { & "$here\winape_key.ps1" -sc $codes[$k] -ms 50 -ext }
        else { & "$here\winape_key.ps1" -sc $codes[$k] -ms 60 }
        Start-Sleep -Milliseconds 260
    }
}
