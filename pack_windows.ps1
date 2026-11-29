param(
    [Parameter(Mandatory = $true)][string]$AirSdk,
    [Parameter(Mandatory = $true)][string]$Keystore,
    [string]$Client = (Join-Path $PSScriptRoot 'dist\client'),
    [string]$Destination = (Join-Path $PSScriptRoot 'dist\windows')
)

$ErrorActionPreference = 'Stop'
$adt = Join-Path (Resolve-Path -LiteralPath $AirSdk).Path 'bin\adt.bat'
$keystorePath = (Resolve-Path -LiteralPath $Keystore).Path
$descriptor = Join-Path $PSScriptRoot 'application.xml'
$assetRoot = (Resolve-Path -LiteralPath $Client).Path
$entries = @(
    'NinjaSage.swf', 'consumables', 'enemy', 'essentials', 'game_data',
    'items', 'materials', 'mission', 'npcs', 'pets', 'skills', 'sounds', 'swfpanels'
)

if (-not (Test-Path -LiteralPath $adt -PathType Leaf)) {
    throw "ADT was not found at $adt"
}
if (Test-Path -LiteralPath $Destination) {
    throw "Choose a fresh output path for the Windows bundle."
}
foreach ($entry in $entries) {
    if (-not (Test-Path -LiteralPath (Join-Path $assetRoot $entry))) {
        throw "Missing application entry $entry"
    }
}

& $adt -package -storetype pkcs12 -keystore $keystorePath -target bundle $Destination $descriptor -C $assetRoot @entries
if ($LASTEXITCODE -ne 0) {
    throw "AIR packaging failed with exit code $LASTEXITCODE"
}
