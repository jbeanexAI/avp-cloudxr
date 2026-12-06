<#
.SYNOPSIS
Installs the CloudXR side of avp-cloudxr into a folder of its own, leaving SteamVR and ALVR as they are.

.DESCRIPTION
Layout under -Root:
  endpoint\  Apple's StreamingSession app with NVIDIA's Stream Manager, and the CloudXR runtime in
             Server\releases\<version> (the layout from StreamingSession-WindowsApp\README.md)
  driver\    The OpenVR-CloudXR SteamVR driver, with the CloudXR runtime next to driver_cloudxr.dll
  *.ps1      use-cloudxr.ps1 and use-alvr.ps1 switch SteamVR between CloudXR and ALVR

The builds and scripts come from a pc-* release of this repo and NVIDIA's files from NGC. Every download is checked
against its SHA-256: the release's SHA256SUMS.txt, and deps.json for NVIDIA's. Nothing is registered with SteamVR.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File install.ps1
#>
param(
    [string]$Root = "C:\avp-cloudxr",
    # A pc-* release tag; the newest by default.
    [string]$Tag
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$repo = "jbeanexAI/avp-cloudxr"
$Root = [IO.Path]::GetFullPath($Root).TrimEnd('\')
$scripts = "install.ps1", "steamvr.ps1", "use-cloudxr.ps1", "use-alvr.ps1"

$endpointRunning = Get-Process FoveatedStreamingSample, NvStreamManager, CloudXrService -ErrorAction SilentlyContinue
if ($endpointRunning) {
    throw "Close the CloudXR endpoint first ($(($endpointRunning.Name | Sort-Object -Unique) -join ', ') running)"
}
$openvrPaths = Join-Path $env:LOCALAPPDATA "openvr\openvrpaths.vrpath"
if ((Get-Process vrserver -ErrorAction SilentlyContinue) -and (Test-Path $openvrPaths)) {
    $registered = (Get-Content $openvrPaths -Raw -Encoding UTF8 | ConvertFrom-Json).external_drivers |
        Where-Object { $_.TrimEnd('\') -eq (Join-Path $Root "driver") }
    if ($registered) { throw "SteamVR is running with the CloudXR driver; close SteamVR first" }
}

if (-not $Tag) {
    $releases = Invoke-RestMethod "https://api.github.com/repos/$repo/releases?per_page=30"
    $Tag = ($releases | Where-Object { $_.tag_name -like "pc-*" } | Select-Object -First 1).tag_name
    if (-not $Tag) { throw "No pc-* release found in $repo" }
}
$releaseUrl = "https://github.com/$repo/releases/download/$Tag"
Write-Host "Installing $Tag into $Root"

$downloads = Join-Path $Root "downloads"
New-Item -ItemType Directory -Force $downloads | Out-Null

$sumsFile = Join-Path $downloads "$Tag-SHA256SUMS.txt"
Invoke-WebRequest -UseBasicParsing "$releaseUrl/SHA256SUMS.txt" -OutFile $sumsFile
$sums = @{}
foreach ($line in Get-Content $sumsFile) {
    if ($line -match '^([0-9a-fA-F]{64})\s+(\S+)$') { $sums[$Matches[2]] = $Matches[1] }
}
$releaseFiles = @("StreamingSession-Endpoint.zip", "OpenVR-CloudXR-driver.zip", "deps.json") + $scripts
foreach ($name in $releaseFiles) {
    if (-not $sums[$name]) { throw "Release $Tag has no $name; use a newer release" }
}

function Get-Verified([string]$Url, [string]$File, [string]$Sha256) {
    $path = Join-Path $downloads $File
    if ((Test-Path $path) -and (Get-FileHash $path -Algorithm SHA256).Hash -eq $Sha256) { return $path }
    Write-Host "Downloading $File"
    Invoke-WebRequest -UseBasicParsing $Url -OutFile $path
    $hash = (Get-FileHash $path -Algorithm SHA256).Hash
    if ($hash -ne $Sha256) {
        Remove-Item $path
        throw "${File}: SHA-256 is $hash, expected $Sha256"
    }
    $path
}

$release = @{}
foreach ($name in $releaseFiles) { $release[$name] = Get-Verified "$releaseUrl/$name" "$Tag-$name" $sums[$name] }
$deps = Get-Content $release["deps.json"] -Raw | ConvertFrom-Json
$runtime = $deps.nvidia.cloudxr_runtime
$manager = $deps.nvidia.stream_manager
$runtimeZip = Get-Verified $runtime.url $runtime.file $runtime.sha256
$managerZip = Get-Verified $manager.url $manager.file $manager.sha256

$staging = Join-Path $Root "staging"
if (Test-Path $staging) { Remove-Item $staging -Recurse -Force }
$unpacked = Join-Path $staging "unpacked"
Expand-Archive $runtimeZip (Join-Path $unpacked "runtime")
Expand-Archive $managerZip (Join-Path $unpacked "manager")
$endpoint = Join-Path $staging "endpoint"
$driver = Join-Path $staging "driver"
Expand-Archive $release["StreamingSession-Endpoint.zip"] $endpoint
Expand-Archive $release["OpenVR-CloudXR-driver.zip"] $driver

# The Stream Manager only finds a runtime inside a folder named after its version.
$server = Join-Path $endpoint "Server"
$runtimeDir = Join-Path $server "releases\$($runtime.version)"
New-Item -ItemType Directory -Force $runtimeDir | Out-Null
Copy-Item (Join-Path $unpacked "manager\Server\*") $server -Recurse
Copy-Item (Join-Path $unpacked "runtime\*") $runtimeDir -Recurse
Copy-Item (Join-Path $unpacked "manager\SampleClient\NvStreamManagerClient.dll"),
    (Join-Path $unpacked "manager\SampleClient\NvStreamManagerClient.h") $endpoint

# The driver loads openxr_cloudxr.dll and cloudxr.dll from its own folder.
Get-ChildItem (Join-Path $unpacked "runtime") -File | Where-Object Extension -ne ".lib" |
    Copy-Item -Destination (Join-Path $driver "bin\win64")

foreach ($part in "endpoint", "driver") {
    $target = Join-Path $Root $part
    if (Test-Path $target) { Remove-Item $target -Recurse -Force }
    Move-Item (Join-Path $staging $part) $target
}
foreach ($name in $scripts) { Copy-Item $release[$name] (Join-Path $Root $name) -Force }
Remove-Item $staging -Recurse -Force

[ordered]@{
    release        = $Tag
    cloudxr        = $runtime.version
    stream_manager = $manager.version
    installed      = (Get-Date).ToString("s")
} | ConvertTo-Json | Set-Content (Join-Path $Root "installed.json")

Write-Host ""
Write-Host "Installed $Tag (CloudXR $($runtime.version), Stream Manager $($manager.version)) in $Root."
Write-Host "SteamVR still starts ALVR. To stream with CloudXR, close SteamVR and run $Root\use-cloudxr.ps1."
