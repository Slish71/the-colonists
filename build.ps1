# Build the CPC disk image: build\game.dsk  (run with: RUN"COLONIST)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$rasm = 'C:\Users\stuart\rasm_w64.exe'

Push-Location $root
# the build number (shown on the title screen with version.txt) only goes up
# when the source has changed since the last good build, and a failed build
# gives its number back
$bnFile = Join-Path $root "build_number.txt"
$hashFile = Join-Path $root "build\source_hash.txt"
$bn = 0
if (Test-Path $bnFile) { $bn = [int](Get-Content $bnFile -TotalCount 1) }
$files = @(Get-ChildItem src, tools -Recurse -File -Include *.asm, *.py |
    Where-Object { $_.FullName -notmatch '\\(data|__pycache__)\\' } | Sort-Object FullName)
$files += Get-Item version.txt
$sha = [Security.Cryptography.SHA1]::Create()
$all = New-Object IO.MemoryStream
foreach ($f in $files) { $b = [IO.File]::ReadAllBytes($f.FullName); $all.Write($b, 0, $b.Length) }
$hash = [BitConverter]::ToString($sha.ComputeHash($all.ToArray()))
$last = ''
if (Test-Path $hashFile) { $last = Get-Content $hashFile -TotalCount 1 }
$changed = $hash -ne $last
$newBn = if ($changed) { $bn + 1 } else { $bn }
[IO.File]::WriteAllText($bnFile, "$newBn`n")
try {
    py -I tools\gen.py
    if ($LASTEXITCODE -ne 0) { throw 'Asset generation failed' }
    py -I tools\music.py asm
    if ($LASTEXITCODE -ne 0) { throw 'Music generation failed' }
    py -I tools\title.py
    if ($LASTEXITCODE -ne 0) { throw 'Title screen generation failed' }
    py -I tools\menu_gen.py
    if ($LASTEXITCODE -ne 0) { throw 'Menu graphics generation failed' }
    py -I tools\end_gen.py
    if ($LASTEXITCODE -ne 0) { throw 'End screen generation failed' }
    py -I tools\maplib.py build
    if ($LASTEXITCODE -ne 0) { throw 'Map building failed' }

    New-Item -ItemType Directory -Force build | Out-Null
    Remove-Item build\game.dsk -ErrorAction SilentlyContinue

    # -eo: replace COLONIST.BIN inside the disk image (WinAPE may still have it open)
    & $rasm src\main.asm -o build\game -s -sl -eo
    if ($LASTEXITCODE -ne 0) { throw "RASM failed (exit $LASTEXITCODE)" }
    # what a saved game holds comes from the symbols: if that changed,
    # assemble again with the new table (it only moves DISC.BIN's own code)
    $t = py -I tools\save_ranges.py table
    if ($LASTEXITCODE -ne 0) { throw 'Save table generation failed' }
    if ($t -eq 'changed') {
        & $rasm src\main.asm -o build\game -s -sl -eo
        if ($LASTEXITCODE -ne 0) { throw "RASM failed (exit $LASTEXITCODE)" }
        $t = py -I tools\save_ranges.py table
        if ($t -ne 'same') { throw 'The save table did not settle' }
    }
    if (-not (Test-Path build\game.dsk)) { throw 'build\game.dsk was not created' }
    [IO.File]::WriteAllText($hashFile, "$hash`n")
    Write-Host "OK: $root\build\game.dsk  (build $newBn$(if (-not $changed) { ', unchanged' }))"
}
catch {
    [IO.File]::WriteAllText($bnFile, "$bn`n")
    throw
}
finally { Pop-Location }
