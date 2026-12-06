# Helpers for use-cloudxr.ps1 and use-alvr.ps1. SteamVR rewrites its settings when it exits, so only edit them while it
# is closed.

function Get-OpenVrPaths {
    $path = Join-Path $env:LOCALAPPDATA "openvr\openvrpaths.vrpath"
    if (-not (Test-Path $path)) { throw "$path is missing; run SteamVR once first" }
    Get-Content $path -Raw -Encoding UTF8 | ConvertFrom-Json
}

function Test-DriverRegistered([string]$Path) {
    $want = $Path.TrimEnd('\')
    [bool]((Get-OpenVrPaths).external_drivers | Where-Object { $_.TrimEnd('\') -eq $want })
}

function Assert-SteamVRClosed {
    $running = Get-Process vrserver, vrmonitor, vrcompositor, vrdashboard -ErrorAction SilentlyContinue
    if ($running) { throw "Close SteamVR first ($(($running.Name | Sort-Object -Unique) -join ', ') running)" }
}

function Invoke-VrPathReg {
    $exe = Join-Path (Get-OpenVrPaths).runtime[0] "bin\win64\vrpathreg.exe"
    & $exe @args | Out-Host
    if ($LASTEXITCODE) { throw "vrpathreg $args exited with $LASTEXITCODE" }
}

# Sets driver_<Name>.enable in steamvr.vrsettings. Enabled is SteamVR's default, so enabling removes the key (and the
# section when nothing else is in it) rather than writing true.
function Set-DriverEnabled([string]$Name, [bool]$Enabled) {
    $path = Join-Path (Get-OpenVrPaths).config[0] "steamvr.vrsettings"
    $settings = Get-Content $path -Raw -Encoding UTF8 | ConvertFrom-Json
    $section = "driver_$Name"
    $current = $settings.PSObject.Properties[$section]
    if ($Enabled) {
        if (-not $current -or -not $current.Value.PSObject.Properties["enable"]) { return }
        $current.Value.PSObject.Properties.Remove("enable")
        if (-not @($current.Value.PSObject.Properties).Count) { $settings.PSObject.Properties.Remove($section) }
    } else {
        if ($current -and $current.Value.enable -eq $false) { return }
        if (-not $current) {
            $settings | Add-Member -NotePropertyName $section -NotePropertyValue ([pscustomobject]@{})
        }
        $settings.$section | Add-Member -NotePropertyName enable -NotePropertyValue $false -Force
    }

    $backup = "$path.bak-avp-cloudxr-$(Get-Date -Format yyyyMMdd-HHmmss)"
    if (-not (Test-Path $backup)) { Copy-Item $path $backup }
    # Without this, Windows PowerShell writes arrays as {"value": [...], "Count": n}.
    Remove-TypeData System.Array -ErrorAction SilentlyContinue
    $json = $settings | ConvertTo-Json -Depth 32
    [IO.File]::WriteAllText($path, $json, (New-Object Text.UTF8Encoding $false))
    Write-Host "steamvr.vrsettings: $section $(if ($Enabled) { 'enabled' } else { 'disabled' })"
}
