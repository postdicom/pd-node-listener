# Publishes the nltest_* profiles that go INTO the installer with the dotnet CLI so the NLTEST define reaches every project.
# (Visual Studio publish may build without the profile name, producing a live build.)
# SetupConnector: nltest_osx-arm64, nltest_osx-x64 | MedicServer: nltest_osx-arm64-net6, nltest_osx-x64-net6
param([string]$Root = 'C:\PostdicomProjects\PdServers')
$ErrorActionPreference = 'Stop'
$targets = @(
    @{ Project = 'SetupConnector'; Profile = 'nltest_osx-arm64' },
    @{ Project = 'SetupConnector'; Profile = 'nltest_osx-x64' },
    @{ Project = 'MedicServer';    Profile = 'nltest_osx-arm64-net6' },
    @{ Project = 'MedicServer';    Profile = 'nltest_osx-x64-net6' }
)
$publishDirs = @()
foreach ($t in $targets) {
    $project = $t.Project
    $name = $t.Profile
    [xml]$x = Get-Content "$Root\$project\Properties\PublishProfiles\$name.pubxml"
    $cfg = $x.Project.PropertyGroup.Configuration
    $plat = $x.Project.PropertyGroup.Platform
    $dir = $x.Project.PropertyGroup.PublishDir
    Write-Host "=== $project $name ($cfg|$plat) ===" -ForegroundColor Cyan
    if (Test-Path $dir) { Remove-Item $dir -Recurse -Force }
    dotnet clean "$Root\$project\$project.csproj" -c $cfg "-p:Platform=$plat" -v q | Out-Null
    dotnet publish "$Root\$project\$project.csproj" -c $cfg "-p:Platform=$plat" "-p:PublishProfile=$name"
    if ($LASTEXITCODE -ne 0) { throw "Publish failed: $project $name" }
    $publishDirs += $dir
}
# Keep the installer's production Configurations.xml: remove it from the publish output
foreach ($dir in $publishDirs) {
    foreach ($file in 'Configurations.xml', 'Configuration.xml') {
        $path = Join-Path $dir $file
        if (Test-Path $path) { Remove-Item $path -Force; Write-Host "Removed $path" }
    }
}
Write-Host 'Done. Check C:\PostdicomPublishes\<Project>\nltest_*' -ForegroundColor Green
