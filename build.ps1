param([string]$Godot = "godot")
$ErrorActionPreference = "Stop"
& $Godot --headless --path "$PSScriptRoot/viewer" --import
if ($LASTEXITCODE) { throw "Import failed" }
& $Godot --headless --path "$PSScriptRoot/viewer" --export-release "Windows Desktop" "$PSScriptRoot/Papertrail.exe"
if ($LASTEXITCODE) { throw "Export failed" }
