# Fetch benchmark instances from the authors' repository.
#
# Clones https://github.com/rchen234/SIP_LAG (shallow) and links/copies
# Instances/ into external/SIP_LAG/Instances, which is the default
# --instances-dir of the cpp binaries.
#
# Usage:  powershell -ExecutionPolicy Bypass -File scripts/fetch_instances.ps1
#         (run from the repository root)

$ErrorActionPreference = "Stop"

$dest = Join-Path $PSScriptRoot "..\external\SIP_LAG"
$dest = [System.IO.Path]::GetFullPath($dest)

if (Test-Path (Join-Path $dest "Instances")) {
    Write-Host "Instances already present at $dest\Instances - nothing to do."
    exit 0
}

Write-Host "Cloning rchen234/SIP_LAG (shallow)..."
git clone --depth 1 https://github.com/rchen234/SIP_LAG.git $dest

if (-not (Test-Path (Join-Path $dest "Instances"))) {
    Write-Error "Clone succeeded but Instances/ not found - check the upstream repository."
    exit 1
}

Write-Host "Instances ready at $dest\Instances"
Write-Host "Point the binaries at this directory via --instances-dir, or copy it to .\instances\"
