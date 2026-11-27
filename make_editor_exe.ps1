# Build MapEditor.exe (the map editor as one program) into this folder.
# Rebuild it when the game's tiles change (tools/gen.py, tools/art.py), so the
# editor shows them, and when tools/map_editor_help.txt (its Help, F1) changes:
# the help is packed into the exe. Needs PyInstaller: py -m pip install --user pyinstaller
$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    # (PyInstaller prints its progress on stderr: judge it by its exit code)
    $ErrorActionPreference = 'Continue'
    py -m PyInstaller --noconfirm --onefile --windowed --name MapEditor --paths tools `
        --add-data "$PSScriptRoot\tools\map_editor_help.txt;." `
        --distpath . --workpath build\pyi --specpath build\pyi tools\map_editor.py 2>&1 | Out-Null
    $ErrorActionPreference = 'Stop'
    if ($LASTEXITCODE -ne 0) { throw 'PyInstaller failed' }
    Write-Host "OK: $PSScriptRoot\MapEditor.exe"
}
finally { Pop-Location }
