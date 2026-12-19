# File format, syntax, and decision logic with every outside effect replaced.
. "$PSScriptRoot\common.ps1"

$bytes = [IO.File]::ReadAllBytes($CmdFile)
$raw = [Text.Encoding]::UTF8.GetString($bytes)
$marker = $raw.LastIndexOf('#CKK-POWERSHELL#')
Assert 'no BOM' ($bytes[0] -eq [byte][char]'@')
Assert 'every line ends with CRLF' (-not [regex]::IsMatch($raw, '(?<!\r)\n'))
Assert 'batch part is ASCII' (-not [regex]::IsMatch($raw.Substring(0, $marker), '[^\x00-\x7F]'))
$parseErrors = $null
$null = [Management.Automation.Language.Parser]::ParseInput((Get-EmbeddedScript), [ref]$null, [ref]$parseErrors)
Assert 'PowerShell 5.1 parses the script' ($parseErrors.Count -eq 0)
$parseErrors | ForEach-Object { Write-Host $_ }
Assert 'no permission bypass flag' ($raw -notmatch 'dangerously|bypassPermissions')

$env:CKK_LOAD_ONLY = '1'
Invoke-Expression (Get-EmbeddedScript)
$ErrorActionPreference = 'Stop'
Assert 'prompt has no double quote' (-not $FirstPrompt.Contains('"'))
Assert 'prompt does not end with a backslash' (-not $FirstPrompt.Trim().EndsWith('\'))

# Real drive checks, before the functions are replaced.
Assert 'internal NTFS drive accepted' (Test-InternalDrive ([IO.DriveInfo]'C'))
if ($env:TEST_FAT_DRIVE) { Assert 'non-NTFS drive rejected' (-not (Test-InternalDrive ([IO.DriveInfo]$env:TEST_FAT_DRIVE))) }
if ($env:TEST_DVD_DRIVE) {
    $dvd = [IO.DriveInfo]$env:TEST_DVD_DRIVE
    Assert 'test DVD really is a CDRom drive' ($dvd.DriveType -eq 'CDRom' -and $dvd.IsReady)
    Assert 'DVD drive rejected' (-not (Test-InternalDrive $dvd))
}
foreach ($type in 'Removable', 'Network') {
    $fake = [pscustomobject]@{ Name = 'D:\'; DriveType = $type; IsReady = $true; DriveFormat = 'NTFS' }
    Assert "$type drive rejected" (-not (Test-InternalDrive $fake))
}

# External disks call themselves "Fixed"; only the bus or the media type gives them away.
$fake = [pscustomobject]@{ Name = 'D:\'; DriveType = 'Fixed'; IsReady = $true; DriveFormat = 'NTFS' }
function Get-CimInstance { param($ClassName, $Filter, $Namespace) if ($ClassName -eq 'MSFT_Disk') { $script:FakeBus } else { [pscustomobject]@{ Id = 1 } } }
function Get-CimAssociatedInstance { param([Parameter(ValueFromPipeline)]$InputObject, $ResultClassName) process { $script:FakeDisk } }
$internal = [pscustomobject]@{ Index = 1; InterfaceType = 'SCSI'; MediaType = 'Fixed hard disk media' }
$cases = @(
    @('internal SATA accepted', $internal, 11, $true),
    @('USB interface rejected', [pscustomobject]@{ Index = 1; InterfaceType = 'USB'; MediaType = 'Fixed hard disk media' }, 11, $false),
    @('external media rejected', [pscustomobject]@{ Index = 1; InterfaceType = 'SCSI'; MediaType = 'External hard disk media' }, 11, $false),
    @('USB bus behind SCSI rejected', $internal, 7, $false),
    @('iSCSI network disk rejected', $internal, 9, $false),
    @('unknown disk rejected', $null, 11, $false)
)
foreach ($case in $cases) {
    $script:FakeDisk = $case[1]; $script:FakeBus = [pscustomobject]@{ Number = 1; BusType = $case[2] }
    Assert $case[0] ((Test-InternalDrive $fake) -eq $case[3])
}
Remove-Item Function:Get-CimInstance, Function:Get-CimAssociatedInstance

# Decision logic. Each scenario scripts the free space, the network and the installer.
$size = 300MB
function Write-Line { }
function Write-Failure([string]$Cause) { $script:Shown = $Cause }
function Open-StorageSettings { $script:SettingsOpened = $true }
function Test-SupportedWindows { $script:S.Supported }
function Find-Claude { $script:S.Existing }
function Start-Claude([string]$Path) { $script:Started = $Path }
function Clear-Bin { $script:Log += 'bin'; $script:S.Free += $script:S.BinBytes }
function Get-ReleaseSize { $script:NetChecks++; if ($script:S.OfflineAt -and $script:NetChecks -ge $script:S.OfflineAt) { 0 } else { $size } }
function Get-FreeBytes([string]$Path) { if ($Path.StartsWith($env:USERPROFILE)) { $script:S.Free } else { $script:S.OtherFree } }
function Get-OtherDrives { if ($script:S.OtherFree -ge 0) { [pscustomobject]@{ Name = 'X:\' } } }
function New-PrivateFolder([string]$DriveName) { if ($script:S.OtherWritable) { "${DriveName}ClaudeKolayKurulum" } }
function Invoke-Installer([string]$Root) {
    if ($Root.StartsWith('X:')) { $script:Log += 'other'; if ($script:S.OtherWorks) { $script:Installed = $Root }; return $script:S.OtherFree }
    $script:Log += 'home'
    $script:HomeRuns++
    if ($script:S.HomeWorksAt -and $script:HomeRuns -ge $script:S.HomeWorksAt) { $script:Installed = $Root }
    return $script:S.Lowest
}
function Test-ClaudeExe([string]$Path) { $script:Installed -and $Path.StartsWith($script:Installed) }

function Test-Scenario([string]$Name, [hashtable]$Change, [string]$ExpectedLog, [int]$ExpectedExit) {
    $script:S = @{ Supported = $true; Existing = $null; Free = 50GB; BinBytes = 0; Lowest = 49GB; HomeWorksAt = 0
        OfflineAt = 0; OtherFree = -1; OtherWritable = $true; OtherWorks = $true }
    foreach ($key in $Change.Keys) { $script:S[$key] = $Change[$key] }
    $script:Log = @(); $script:NetChecks = 0; $script:HomeRuns = 0
    $script:Installed = $script:Started = $script:Shown = $script:SettingsOpened = $script:ClaudeRoot = $null
    Invoke-Main
    $script:Mutex.Dispose()
    $actual = $script:Log -join ','
    Assert "$Name [$actual] exit $script:ExitCode" ($actual -eq $ExpectedLog -and $script:ExitCode -eq $ExpectedExit -and
        ($ExpectedExit -eq 0) -eq [bool]$script:Started -and [bool]$script:SettingsOpened -eq ($ExpectedExit -eq 14))
}

Test-Scenario 'enough space' @{ HomeWorksAt = 1 } 'home' 0
Test-Scenario 'already installed' @{ Existing = 'C:\claude.exe' } '' 0
Test-Scenario 'low space, bin helps' @{ Free = 200MB; BinBytes = 5GB; HomeWorksAt = 1 } 'bin,home' 0
Test-Scenario 'install runs out of space, then bin helps' @{ Free = 1100MB; Lowest = 100MB; BinBytes = 2GB; HomeWorksAt = 2 } 'home,bin,home' 0
Test-Scenario 'C: full after bin, other drive works' @{ Free = 200MB; OtherFree = 50GB } 'bin,other' 0
Test-Scenario 'two C: attempts, then other drive' @{ Free = 1100MB; Lowest = 100MB; OtherFree = 50GB } 'home,bin,home,other' 0
Test-Scenario 'C: full, no other drive' @{ Free = 200MB } 'bin' 14
Test-Scenario 'C: full, other drive too small' @{ Free = 200MB; OtherFree = 1GB } 'bin' 14
Test-Scenario 'C: full, other drive not writable' @{ Free = 200MB; OtherFree = 50GB; OtherWritable = $false } 'bin' 14
Test-Scenario 'other drive install fails' @{ Free = 200MB; OtherFree = 50GB; OtherWorks = $false } 'bin,other' 15
Test-Scenario 'offline, full disk: bin kept' @{ Free = 10MB; OfflineAt = 1; OtherFree = 50GB } '' 13
Test-Scenario 'connection lost during install, low space: bin and D: untouched' @{ Free = 1100MB; Lowest = 100MB; OfflineAt = 2; OtherFree = 50GB } 'home' 13
Test-Scenario 'connection drops after the bin: D: untouched' @{ Free = 1000MB; BinBytes = 100MB; Lowest = 100MB; OfflineAt = 2; OtherFree = 50GB } 'bin,home' 13
Test-Scenario 'fails with plenty of space: retried, bin and D: untouched' @{ OtherFree = 50GB } 'home,home' 15
Test-Scenario 'unsupported Windows' @{ Supported = $false } '' 11

Remove-Item Env:CKK_LOAD_ONLY
Complete-Tests
