[CmdletBinding()]
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')

$ErrorActionPreference = 'Stop'
Push-Location (Resolve-Path "$PSScriptRoot/..")
try {
    foreach ($tool in 'dotnet', 'swiftc', 'git') {
        Get-Command $tool -ErrorAction Stop | Out-Null
    }
    $out = Join-Path $PWD ".build/publish/win-x64/$Configuration"
    dotnet publish GitX.Windows/App/GitX.Windows.csproj -c $Configuration -p:Platform=x64 -o $out
    if ($LASTEXITCODE -ne 0) { throw 'WinUI build failed' }
    $bridge = Join-Path $out 'GitXBridge.exe'
    if (!(Test-Path $bridge) -or !(Test-Path "$out/GitX.exe")) { throw 'Missing executable' }
    dotnet run --project GitX.Windows/Tests -c $Configuration -- $bridge
    if ($LASTEXITCODE -ne 0) { throw 'GitX integration tests failed' }
    Write-Host "Development build: $out/GitX.exe"
}
finally { Pop-Location }
