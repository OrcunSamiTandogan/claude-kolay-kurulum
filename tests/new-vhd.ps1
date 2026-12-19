# Creates and mounts a dynamic VHD as an NTFS drive. Test runners only.
param([string]$Letter, [int]$SizeMB, [string]$FileSystem = 'ntfs')
$ErrorActionPreference = 'Stop'
$file = Join-Path $env:RUNNER_TEMP "disk-$Letter.vhdx"
$commands = @(
    "create vdisk file=""$file"" maximum=$SizeMB type=expandable"
    "select vdisk file=""$file"""
    'attach vdisk'
    'create partition primary'
    "format fs=$FileSystem quick label=TEST$Letter"
    "assign letter=$Letter"
)
$script = Join-Path $env:RUNNER_TEMP "disk-$Letter.txt"
Set-Content -LiteralPath $script -Value $commands -Encoding ASCII
diskpart /s $script
if (-not (Test-Path "${Letter}:\")) { throw "Drive ${Letter}: was not created" }
