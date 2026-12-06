<#
.SYNOPSIS
Points SteamVR back at ALVR: unregisters the OpenVR-CloudXR driver and re-enables ALVR's driver.

.DESCRIPTION
Undoes use-cloudxr.ps1. The CloudXR files stay installed. Run with SteamVR closed.
#>
param([string]$Root = $PSScriptRoot)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "steamvr.ps1")

$driver = Join-Path ([IO.Path]::GetFullPath($Root).TrimEnd('\')) "driver"
Assert-SteamVRClosed

if (Test-DriverRegistered $driver) { Invoke-VrPathReg removedriver $driver }
if (Test-DriverRegistered $driver) { throw "vrpathreg left $driver registered" }
Set-DriverEnabled alvr_server $true

Write-Host ""
Write-Host "SteamVR starts ALVR again."
