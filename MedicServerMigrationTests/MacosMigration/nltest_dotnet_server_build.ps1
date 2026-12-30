# Builds the nltest MedicServer update packages (protected dlls, no Azure upload) by running the 4 nltest scripts in PdServers\MedicServer.
param([string]$Root = 'C:\PostdicomProjects\PdServers\MedicServer')
$ErrorActionPreference = 'Stop'
$scripts = 'nltest_MedicServerOsxPublishPs.ps1',
           'nltest_MedicServerOsxPublishPs-net6.ps1',
           'nltest_MedicServerOsxArm64PublishPs.ps1',
           'nltest_MedicServerOsxArm64PublishPs-net6.ps1'
foreach ($s in $scripts) {
    Write-Host "=== $s ===" -ForegroundColor Cyan
    & powershell.exe -ExecutionPolicy Bypass -File "$Root\$s" -NoPause
    if ($LASTEXITCODE -ne 0) { throw "Failed: $s" }
}
Write-Host 'Done. Update packages: C:\PostdicomPublishes\<yyyy-dd-MM>\MedicServer\nltest_*' -ForegroundColor Green
