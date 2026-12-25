param([Parameter(Mandatory=$true)][string]$Godot)
$ErrorActionPreference = 'Stop'
$project = $PSScriptRoot
& $Godot --headless --path $project --editor --import --quit 2>&1 | Tee-Object -FilePath "$project\import.log"
if ($LASTEXITCODE -ne 0 -or (Select-String -Path "$project\import.log" -Pattern 'SCRIPT ERROR|Parse Error|ERROR:' -Quiet)) { throw 'Import failed; inspect import.log' }
& $Godot --headless --path $project --quit-after 1800 2>&1 | Tee-Object -FilePath "$project\runtime.log"
if ($LASTEXITCODE -ne 0 -or (Select-String -Path "$project\runtime.log" -Pattern 'SCRIPT ERROR|Parse Error|ERROR:' -Quiet)) { throw 'Runtime failed; inspect runtime.log' }
Write-Host 'Headless smoke test passed. Interactive behavior remains to be tested.'
