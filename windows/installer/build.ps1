param(
    [Parameter(Mandatory = $true)][string]$AppVersion,
    [Parameter(Mandatory = $true)][string]$OutputName
)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$source = Join-Path $repo 'build\windows\x64\runner\Release'
$out = Join-Path $repo 'out'
$icon = Join-Path $repo 'windows\runner\resources\app_icon.ico'
$langDir = Join-Path $PSScriptRoot 'languages'
$wizardSmallImage = Join-Path $PSScriptRoot 'installer_small.png'
$script = Join-Path $PSScriptRoot 'masiro.iss'

if (-not (Test-Path $source)) {
    throw "Windows build output not found: $source"
}

$candidates = @(
    (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'),
    (Join-Path $env:ProgramFiles 'Inno Setup 6\ISCC.exe')
)
$iscc = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) {
    throw 'Inno Setup 6 (ISCC.exe) not found'
}

New-Item -ItemType Directory -Force -Path $out | Out-Null
& $iscc "/DAppVersion=$AppVersion" "/DSourceDir=$source" "/DOutputDir=$out" `
    "/DOutputName=$OutputName" "/DAppIcon=$icon" "/DLangDir=$langDir" `
    "/DWizardSmallImage=$wizardSmallImage" $script
if ($LASTEXITCODE -ne 0) {
    throw "Inno Setup failed with exit code $LASTEXITCODE"
}
Get-ChildItem $out
