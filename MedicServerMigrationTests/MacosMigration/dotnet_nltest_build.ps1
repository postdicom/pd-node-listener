# Publishes all nltest_* profiles with the dotnet CLI so the NLTEST define is guaranteed to reach every project.
# (Visual Studio publish may build without the profile name, producing a live build.)
param([string]$Root = 'C:\PostdicomProjects\PdServers')
$ErrorActionPreference = 'Stop'
$publishDirs = @()
foreach ($project in 'MedicServer', 'SetupConnector') {
    $profiles = Get-ChildItem "$Root\$project\Properties\PublishProfiles\nltest_*.pubxml"
    foreach ($p in $profiles) {
        $name = $p.BaseName
        [xml]$x = Get-Content $p.FullName
        $cfg = $x.Project.PropertyGroup.Configuration
        $plat = $x.Project.PropertyGroup.Platform
        Write-Host "=== $project $name ($cfg|$plat) ===" -ForegroundColor Cyan
        dotnet clean "$Root\$project\$project.csproj" -c $cfg "-p:Platform=$plat" -v q | Out-Null
        dotnet publish "$Root\$project\$project.csproj" -c $cfg "-p:Platform=$plat" "-p:PublishProfile=$name"
        if ($LASTEXITCODE -ne 0) { throw "Publish failed: $project $name" }
        $publishDirs += $x.Project.PropertyGroup.PublishDir
    }
}
# Keep the installer's production Configurations.xml: remove it from the publish output
foreach ($dir in $publishDirs) {
    foreach ($file in 'Configurations.xml', 'Configuration.xml') {
        $path = Join-Path $dir $file
        if (Test-Path $path) { Remove-Item $path -Force; Write-Host "Removed $path" }
    }
}
Write-Host 'Done. Check C:\PostdicomPublishes\<Project>\nltest_*' -ForegroundColor Green
