# Shared helpers. Dot-source from the other test scripts (Windows PowerShell 5.1).
$ErrorActionPreference = 'Stop'
$script:Failures = 0
$script:CmdFile = Join-Path (Split-Path $PSScriptRoot) 'claude-kolay-kurulum.cmd'

function Assert([string]$Name, [bool]$Condition) {
    if ($Condition) { Write-Host "PASS  $Name" } else { Write-Host "FAIL  $Name"; $script:Failures++ }
}

function Get-EmbeddedScript {
    $text = [IO.File]::ReadAllText($script:CmdFile, [Text.Encoding]::UTF8)
    $text.Substring($text.LastIndexOf('#CKK-POWERSHELL#'))
}

function Complete-Tests {
    if ($script:Failures) { throw "$script:Failures check(s) failed" }
    # Expected failure codes of the tested file must not become the result of the CI step.
    $global:LASTEXITCODE = 0
}

# Fills a drive until about $LeaveMB are free. Allocates without writing data.
function Set-FreeSpace([string]$Letter, [int]$LeaveMB) {
    $size = ([IO.DriveInfo]$Letter).AvailableFreeSpace - $LeaveMB * 1MB
    if ($size -gt 0) { fsutil file createnew "${Letter}:\filler-$([guid]::NewGuid()).bin" $size | Out-Null }
    Write-Host "${Letter}: free MB: $([int](([IO.DriveInfo]$Letter).AvailableFreeSpace / 1MB))"
}

# Puts a file of $SizeMB on the drive and sends it to the Recycle Bin.
function Add-RecycledFile([string]$Letter, [int]$SizeMB) {
    Add-Type -AssemblyName Microsoft.VisualBasic
    $file = "${Letter}:\recycle-me.bin"
    fsutil file createnew $file ($SizeMB * 1MB) | Out-Null
    [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($file, 'OnlyErrorDialogs', 'SendToRecycleBin')
}

function Get-RecycledBytes([string]$Letter) {
    $sum = (Get-ChildItem "${Letter}:\`$Recycle.Bin" -Recurse -Force -File -Filter '$R*' -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
    if ($sum) { [long]$sum } else { [long]0 }
}

# Runs the real file without a console, as a check for branches that never reach claude.
function Invoke-CmdFile {
    $output = cmd /d /c "`"$script:CmdFile`" < nul" | Out-String
    $script:CmdExitCode = $LASTEXITCODE
    Write-Host $output
    Write-Host "exit code: $script:CmdExitCode"
}
