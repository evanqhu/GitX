[CmdletBinding()]
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [switch]$Package,
    [string]$Version = ''
)

$ErrorActionPreference = 'Stop'
Push-Location (Resolve-Path "$PSScriptRoot/..")
try {
    foreach ($tool in 'dotnet', 'swiftc', 'git') {
        Get-Command $tool -ErrorAction Stop | Out-Null
    }
    if (-not [string]::IsNullOrWhiteSpace($Version)) {
        $version = $Version.Trim() -replace '^[vV]', ''
    }
    else {
        [xml]$project = Get-Content 'GitX.Windows/App/GitX.Windows.csproj'
        $version = ($project.Project.PropertyGroup.Version | Where-Object { $_ } | Select-Object -First 1)
    }
    if ([string]::IsNullOrWhiteSpace($version)) { throw 'Missing <Version> in GitX.Windows.csproj' }
    if ($version -notmatch '^\d+\.\d+\.\d+$') { throw "Invalid version '$version'. Expected SemVer format x.y.z." }

    $out = Join-Path $PWD ".build/publish/win-x64/$Configuration"
    if ($Package -and (Test-Path $out)) {
        Remove-Item -Path $out -Recurse -Force
    }
    dotnet publish GitX.Windows/App/GitX.Windows.csproj -c $Configuration -p:Platform=x64 "-p:Version=$version" "-p:AssemblyVersion=$version.0" "-p:FileVersion=$version.0" -o $out
    if ($LASTEXITCODE -ne 0) { throw 'WinUI build failed' }
    $bridge = Join-Path $out 'GitXBridge.exe'
    if (!(Test-Path $bridge) -or !(Test-Path "$out/GitX.exe")) { throw 'Missing executable' }
    dotnet run --project GitX.Windows/Tests -c $Configuration -- $bridge
    if ($LASTEXITCODE -ne 0) { throw 'GitX integration tests failed' }

    if ($Package) {
        $swiftRuntime = ($env:PATH -split [IO.Path]::PathSeparator |
            Where-Object { $_ -and (Test-Path (Join-Path $_.Trim('"') 'swiftCore.dll')) } |
            Select-Object -First 1)
        if ($swiftRuntime) {
            $swiftRuntime = $swiftRuntime.Trim('"')
            Write-Host "Bundling Swift runtime DLLs from: $swiftRuntime"
            Copy-Item -Path (Join-Path $swiftRuntime '*.dll') -Destination $out -Force
            dotnet run --project GitX.Windows/Tests -c $Configuration -- $bridge
            if ($LASTEXITCODE -ne 0) { throw 'GitX integration tests failed with bundled Swift runtime' }
        }
        else {
            Write-Warning 'swiftCore.dll was not found on PATH; installer may require Swift runtime on clean machines.'
        }

        $isccCommand = Get-Command iscc -ErrorAction SilentlyContinue
        $iscc = if ($isccCommand) { $isccCommand.Source } else { $null }
        if (-not $iscc) {
            $candidate = Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'
            if (Test-Path $candidate) { $iscc = $candidate }
        }
        if (-not $iscc) { throw 'Inno Setup 6 (ISCC.exe) not found. Please install Inno Setup 6 first.' }

        $dist = Join-Path $PWD '.build/dist'
        New-Item -ItemType Directory -Force -Path $dist | Out-Null
        & $iscc "/DAppVersion=$version" "/DSourceDir=$out" "/DOutputDir=$dist" 'GitX.Windows/installer.iss'
        if ($LASTEXITCODE -ne 0) { throw 'Inno Setup packaging failed' }

        $installerName = "GitX-v$version-Windows-x64.exe"
        $installer = Join-Path $dist $installerName
        if (!(Test-Path $installer)) { throw "Missing installer: $installer" }
        $hash = (Get-FileHash -Path $installer -Algorithm SHA256).Hash.ToLowerInvariant()
        Set-Content -Path "$installer.sha256" -Value "$hash  $installerName" -NoNewline -Encoding ascii
        Write-Host "Installer: $installer"
        Write-Host "SHA-256:   $hash"
    }
    else {
        Write-Host "Development build: $out/GitX.exe"
    }
}
finally { Pop-Location }
