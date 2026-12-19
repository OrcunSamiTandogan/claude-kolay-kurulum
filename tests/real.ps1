# Real installs with the official installer, real drives and a real Recycle Bin.
# The user profile is moved to a small test drive (V:), which then plays the role of a full C:.
param([ValidateSet('home', 'turkish', 'bin', 'fallback', 'nodrive', 'offline', 'firstrun')][string]$Scenario)
. "$PSScriptRoot\common.ps1"

function Invoke-InConsole {
    python "$PSScriptRoot\pty_run.py" | Out-Host
    Assert 'Claude Code opened in the console' ($LASTEXITCODE -eq 0)
}
function Assert-Installed([string]$Root) {
    $exe = "$Root\.local\bin\claude.exe"
    Assert "claude.exe exists: $exe" (Test-Path -LiteralPath $exe)
    if (Test-Path -LiteralPath $exe) {
        $version = & $exe --version
        Assert "--version runs: $version" ($version -match '^\d+\.\d+\.\d+')
        $signature = Get-AuthenticodeSignature -LiteralPath $exe
        Assert 'signed by Anthropic' ($signature.Status -eq 'Valid' -and $signature.SignerCertificate.Subject -match 'Anthropic, PBC')
    }
}

if ($Scenario -eq 'home') {
    Invoke-InConsole
    Assert-Installed $env:USERPROFILE
    Complete-Tests; return
}
if ($Scenario -eq 'firstrun') {
    # Walks through the first-run questions. A made-up key replaces the sign-in, so no answer can come back.
    $env:ANTHROPIC_API_KEY = 'made-up-value-for-this-test'
    python "$PSScriptRoot\pty_run.py" walk | Out-Host
    Assert 'first prompt is submitted after the first-run questions' ($LASTEXITCODE -eq 0)
    Complete-Tests; return
}
if ($Scenario -eq 'turkish') {
    $env:USERPROFILE = Join-Path $env:RUNNER_TEMP (-join [char[]](0x15E, 0xFC, 0x6B, 0x72, 0xFC, 0x20, 0xC7, 0x61, 0x11F, 0x6C, 0x131))
    $null = New-Item -ItemType Directory $env:USERPROFILE
    Invoke-InConsole
    Assert-Installed $env:USERPROFILE
    Complete-Tests; return
}

& "$PSScriptRoot\new-vhd.ps1" -Letter V -SizeMB 40000 | Out-Null
$env:USERPROFILE = 'V:\Users\Test'
$null = New-Item -ItemType Directory $env:USERPROFILE
$recycled = if ($Scenario -in 'bin', 'offline') { 1500 } else { 20 }
Add-RecycledFile V $recycled
Assert 'test file is in the Recycle Bin' ((Get-RecycledBytes V) -eq $recycled * 1MB)
Set-FreeSpace V 300

switch ($Scenario) {
    'bin' {
        Invoke-InConsole
        Assert 'Recycle Bin was emptied' ((Get-RecycledBytes V) -eq 0)
        Assert-Installed $env:USERPROFILE
    }
    'fallback' {
        Invoke-InConsole
        Assert 'nothing installed on the full drive' (-not (Test-Path "$env:USERPROFILE\.local\bin\claude.exe"))
        Assert 'filler files untouched' (@(Get-ChildItem V:\filler-*.bin).Count -eq 1)
        Assert-Installed 'D:\ClaudeKolayKurulum'
        (Get-Acl D:\ClaudeKolayKurulum).Access | Format-Table IdentityReference, FileSystemRights | Out-String | Write-Host
        Assert 'folder is private' (@((Get-Acl D:\ClaudeKolayKurulum).Access).Count -eq 3)
        # Second double-click: the copy on D: is found and used again.
        Invoke-InConsole
    }
    'nodrive' {
        # C: and D: of the runner are the only other candidates. Leave too little room on both.
        Set-FreeSpace D 900
        Set-FreeSpace C 900
        Invoke-CmdFile
        Assert 'stops with the no space code' ($CmdExitCode -eq 14)
        Assert 'nothing created on other drives' (-not (Test-Path D:\ClaudeKolayKurulum) -and -not (Test-Path C:\ClaudeKolayKurulum))
    }
    'offline' {
        Add-Content "$env:SystemRoot\System32\drivers\etc\hosts" "`r`n127.0.0.1 claude.ai`r`n127.0.0.1 downloads.claude.ai"
        Clear-DnsClientCache
        Invoke-CmdFile
        Assert 'stops with the no network code' ($CmdExitCode -eq 13)
        Assert 'Recycle Bin was NOT emptied' ((Get-RecycledBytes V) -eq $recycled * 1MB)
        Assert 'other drives untouched' (-not (Test-Path D:\ClaudeKolayKurulum))
    }
}
Complete-Tests
