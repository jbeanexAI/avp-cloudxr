<#
.SYNOPSIS
Points SteamVR at CloudXR: registers the OpenVR-CloudXR driver and disables ALVR's driver. use-alvr.ps1 undoes it.

.DESCRIPTION
ALVR stays installed and registered; only driver_alvr_server.enable in steamvr.vrsettings changes (backed up first).
Lighthouse devices and other drivers such as Space Calibrator are left alone. Run with SteamVR closed.
#>
param([string]$Root = $PSScriptRoot)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "steamvr.ps1")

$driver = Join-Path ([IO.Path]::GetFullPath($Root).TrimEnd('\')) "driver"
if (-not (Test-Path (Join-Path $driver "bin\win64\openxr_cloudxr.dll"))) {
    throw "No CloudXR driver in $driver; run install.ps1"
}
Assert-SteamVRClosed

if (-not (Test-DriverRegistered $driver)) { Invoke-VrPathReg adddriver $driver }
Set-DriverEnabled alvr_server $false

Write-Host ""
Write-Host "SteamVR now starts CloudXR instead of ALVR. Order matters:"
Write-Host "  1. Start $(Join-Path $Root 'endpoint\FoveatedStreamingSample.exe')"
Write-Host "  2. Connect from AVP Stream on the headset"
Write-Host "  3. Start SteamVR"
