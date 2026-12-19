@echo off
rem Claude Kolay Kurulum: installs Claude Code on a PC with a full disk, then opens it.
rem Unofficial. Source and license: https://github.com/OrcunSamiTandogan/claude-kolay-kurulum
rem The batch part is ASCII only. The PowerShell part below the marker is read as UTF-8.
setlocal DisableDelayedExpansion
title Claude Kolay Kurulum
set "CKK_SELF=%~f0"
set "CKK_PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if defined PROCESSOR_ARCHITEW6432 set "CKK_PS=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
"%CKK_PS%" -NoProfile -ExecutionPolicy Bypass -Command "$t=[IO.File]::ReadAllText($env:CKK_SELF,[Text.Encoding]::UTF8); Invoke-Expression $t.Substring($t.LastIndexOf('#CKK-POWERSHELL#'))"
set "CKK_RC=%ERRORLEVEL%"
echo.
echo Bu pencereyi kapatmak icin bir tusa bas.
pause >nul
exit /b %CKK_RC%

#CKK-POWERSHELL#
$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'

$FolderName = 'ClaudeKolayKurulum'
$ReleaseUrl = 'https://downloads.claude.ai/claude-code-releases'
$InstallerUrl = 'https://claude.ai/install.ps1'
$InstallTimeoutMinutes = 90
$SmallConfigBytes = 200MB

# No double quotes and no trailing backslash: PowerShell 5.1 does not escape them for native programs.
$FirstPrompt = @'
Merhaba Claude. Bu Windows bilgisayarın diski dolu ve ben bilgisayardan hiç anlamıyorum. Benimle kısa cümlelerle, basit Türkçe konuş, teknik kelime kullanma. Bir izin penceresi ya da onay sorusu çıkacaksa önce ne olduğunu ve neye basacağımı söyle. Sırayla iki işi yap.

BİRİNCİ İŞ, yer aç:
1. Önce hiçbir şeyi silmeden C: diskinde neyin yer kapladığını ölç ve bana kısaca anlat. Diğer disklere de bak.
2. Güvenli temizlik öner: geçici dosyalar, önbellekler, Windows güncelleme artıkları, Geri Dönüşüm Kutusu. Ne kadar yer açılacağını söyle, onayımı al, sonra temizle.
3. Fotoğraf, video, belge, masaüstü ve indirilenler gibi kişisel dosyalarımı bana listeyi göstermeden ve ben açıkça evet demeden asla silme ya da başka diske taşıma. Programları da listeyi gösterip açık evet almadan kaldırma. Emin olmadığın hiçbir şeye dokunma.
4. Sonunda kaç GB yer açıldığını söyle.

İKİNCİ İŞ, Claude Desktop uygulamasını kur:
1. Yalnızca resmî adresi kullan: https://claude.com/download . Önce C: diskine kurmayı dene. C: diskinde en az 2 GB boş yer olsun.
2. C: diskinde yer yetmezse ve bilgisayarın içinde NTFS biçimli, en az 2 GB boş yeri olan başka bir disk (örneğin D:) varsa oraya kur. USB bellek, harici disk ve DVD kullanma. Yolu şu: resmî MSIX paketini o diske indir (https://claude.ai/api/desktop/win32/x64/msix/latest/redirect , ARM işlemcide x64 yerine arm64), imzasının geçerli ve Anthropic, PBC adına olduğunu kontrol et, sonra yönetici PowerShell içinde Add-AppxVolume -Path D:\WindowsApps ve Add-AppxPackage -Path paketin-yolu -Volume D:\ komutlarını çalıştır. Paketi kurulumdan sonra sil. Bu yol için Windows 10 sürüm 2004 ya da daha yenisi gerekir.
3. Uygulama D: diskine kurulsa bile ayarları ve sohbet verileri C: diskinde kalır. Bunu bana açıkça söyle ve C: diskinde biraz boş yer bırak.
4. Uygulamayı aç, gerçekten açıldığını kontrol et ve bana nasıl açacağımı anlat.

Şimdi birinci işin ilk adımıyla başla.
'@

function Write-Line([string]$Text, [string]$Color = 'White') {
    Write-Host $Text -ForegroundColor $Color
}

function Write-Failure([string]$Cause) {
    Write-Host ''
    switch ($Cause) {
        'network' {
            Write-Line 'Claude sunucusuna ulaşılamadı.' 'Yellow'
            Write-Line 'İnternet bağlantını kontrol et, sonra aynı dosyaya tekrar çift tıkla.'
        }
        'space' {
            Write-Line 'Diskte yeterli boş yer yok.' 'Yellow'
            Write-Line 'Şimdi Windows Depolama ayarları açılıyor. Orada "Geçici dosyalar" bölümüne gir,'
            Write-Line 'listeyi kontrol et ve temizle. "İndirilenler" kutusunu işaretleme.'
            Write-Line 'En az 2 GB yer açılınca aynı dosyaya tekrar çift tıkla.'
        }
        'unsupported' {
            Write-Line 'Bu Windows sürümünde Claude Code çalışmıyor.' 'Yellow'
            Write-Line 'En az 64 bit Windows 10 (sürüm 1809) gerekiyor.'
        }
        'running' {
            Write-Line 'Kurulum zaten başka bir pencerede açık.' 'Yellow'
            Write-Line 'Görev çubuğundan o pencereye geç, bu pencereyi kapat.'
        }
        default {
            Write-Line 'Claude Code kurulamadı.' 'Yellow'
            Write-Line 'Bilgisayarı yeniden başlat, sonra aynı dosyaya tekrar çift tıkla.'
            Write-Line 'Yine olmazsa bu pencerenin fotoğrafını çekip yardım iste.'
        }
    }
}

function Test-SupportedWindows {
    [Environment]::Is64BitOperatingSystem -and [Environment]::OSVersion.Version.Build -ge 17763
}

# Free bytes for the current user on the drive that holds $Path.
function Get-FreeBytes([string]$Path) {
    try { ([IO.DriveInfo]$Path.Substring(0, 1)).AvailableFreeSpace } catch { [long]::MaxValue }
}

# Size of the current claude.exe, or 0 when the official servers cannot be reached.
function Get-ReleaseSize {
    foreach ($try in 1..2) {
        try {
            $null = Invoke-WebRequest -UseBasicParsing -TimeoutSec 30 -Uri $InstallerUrl -ErrorAction Stop
            $version = ([string](Invoke-RestMethod -TimeoutSec 30 -Uri "$ReleaseUrl/latest" -ErrorAction Stop)).Trim()
            $manifest = Invoke-RestMethod -TimeoutSec 30 -Uri "$ReleaseUrl/$version/manifest.json" -ErrorAction Stop
            $platform = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'win32-arm64' } else { 'win32-x64' }
            $size = [long]$manifest.platforms.$platform.size
            if ($size -gt 0) { return $size }
        } catch { }
        Start-Sleep -Seconds 2
    }
    return 0
}

function Test-ClaudeExe([string]$Path) {
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
    try { $output = & $Path --version 2>$null | Out-String } catch { return $false }
    return $output -match '^\s*\d+\.\d+\.\d+'
}

function Get-ClaudePath([string]$Root) {
    [IO.Path]::Combine($Root, '.local\bin\claude.exe')
}

# True only for an internal NTFS disk. External disks report "Fixed" too, so the bus is checked.
function Test-InternalDrive($Drive) {
    try {
        if ($Drive.DriveType -ne 'Fixed' -or -not $Drive.IsReady -or $Drive.DriveFormat -ne 'NTFS') { return $false }
        $disk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$($Drive.Name.Substring(0, 2))'" -ErrorAction Stop |
            Get-CimAssociatedInstance -ResultClassName Win32_DiskPartition -ErrorAction Stop |
            Get-CimAssociatedInstance -ResultClassName Win32_DiskDrive -ErrorAction Stop | Select-Object -First 1
        if (-not $disk -or $disk.InterfaceType -in 'USB', '1394' -or $disk.MediaType -match 'External|Removable') { return $false }
        # USB, FireWire, iSCSI and SD numbers of MSFT_Disk.BusType.
        $physical = Get-CimInstance -Namespace root/Microsoft/Windows/Storage -ClassName MSFT_Disk -ErrorAction SilentlyContinue |
            Where-Object { $_.Number -eq $disk.Index }
        return -not ($physical -and $physical.BusType -in 4, 7, 9, 12)
    } catch { return $false }
}

# Internal drives other than the one with the user profile, D: first.
function Get-OtherDrives {
    $own = $env:USERPROFILE.Substring(0, 1)
    [IO.DriveInfo]::GetDrives() | Where-Object { $_.Name.Substring(0, 1) -ne $own -and (Test-InternalDrive $_) } |
        Sort-Object @{ Expression = { $_.Name -ne 'D:\' } }, Name
}

# Creates our folder for this user only. Returns $null when it cannot be used safely.
function New-PrivateFolder([string]$DriveName) {
    $path = Join-Path $DriveName $FolderName
    try {
        if (Test-Path -LiteralPath $path) {
            $items = @(Get-ChildItem -LiteralPath $path -Force -ErrorAction Stop)
            if ($items.Count -gt 0 -and $items.Name -notcontains '.local' -and $items.Name -notcontains '.claude') { return $null }
        } else {
            $acl = New-Object Security.AccessControl.DirectorySecurity
            $acl.SetAccessRuleProtection($true, $false)
            $me = [Security.Principal.WindowsIdentity]::GetCurrent().User
            foreach ($sid in $me.Value, 'S-1-5-18', 'S-1-5-32-544') {
                $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule(
                    (New-Object Security.Principal.SecurityIdentifier($sid)), 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow')))
            }
            $null = [IO.Directory]::CreateDirectory($path, $acl)
        }
        $null = [IO.Directory]::CreateDirectory((Join-Path $path '.claude\temp'))
        $probe = Join-Path $path '.claude\temp\write-test'
        [IO.File]::WriteAllText($probe, 'ok')
        [IO.File]::Delete($probe)
        return $path
    } catch { return $null }
}

# Runs the official installer in its own process. Returns the lowest free space seen meanwhile.
# $Root is the user profile, or our folder on another drive: the installer places everything below it.
function Invoke-Installer([string]$Root) {
    # A download cut short by a closed window would keep hundreds of megabytes.
    Remove-Item -Path (Join-Path $Root '.claude\downloads\claude-*-win32-*.exe') -Force -ErrorAction SilentlyContinue
    $command = '$ProgressPreference = ''SilentlyContinue''; ' +
        '[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12; ' +
        "Invoke-RestMethod $InstallerUrl | Invoke-Expression"
    $info = New-Object Diagnostics.ProcessStartInfo
    $info.FileName = Join-Path $PSHOME 'powershell.exe'
    $info.Arguments = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -Command ""$command"""
    $info.UseShellExecute = $false
    $info.RedirectStandardInput = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    if ($Root -ne $env:USERPROFILE) {
        $temp = Join-Path $Root '.claude\temp'
        $info.EnvironmentVariables['USERPROFILE'] = $Root
        $info.EnvironmentVariables['TEMP'] = $temp
        $info.EnvironmentVariables['TMP'] = $temp
    }
    $lowest = Get-FreeBytes $Root
    try { $process = [Diagnostics.Process]::Start($info) } catch { return $lowest }
    $process.StandardInput.Close()
    $output = $process.StandardOutput.ReadToEndAsync()
    $errors = $process.StandardError.ReadToEndAsync()
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $tick = 0
    while (-not $process.WaitForExit(250)) {
        $lowest = [Math]::Min($lowest, (Get-FreeBytes $Root))
        if (++$tick % 12 -eq 0) { Write-Host '.' -NoNewline }
        if ($clock.Elapsed.TotalMinutes -ge $InstallTimeoutMinutes) {
            $null = & "$env:SystemRoot\System32\taskkill.exe" /T /F /PID $process.Id 2>&1
            break
        }
    }
    Write-Host ''
    if (-not (Test-Path -LiteralPath (Get-ClaudePath $Root)) -and $output.Wait(3000) -and $errors.Wait(3000)) {
        Write-Line (($output.Result + $errors.Result).Trim()) 'DarkGray'
    }
    return $lowest
}

function Clear-Bin {
    Write-Line 'Yer çok az. Geri Dönüşüm Kutusu boşaltılıyor...'
    # An already empty bin raises an error that does not matter here.
    try { Clear-RecycleBin -DriveLetter $env:USERPROFILE.Substring(0, 1) -Force -ErrorAction SilentlyContinue } catch { }
}

# Returns 'ok', 'network', 'space' or 'other', and sets $script:ClaudeRoot on success.
function Install-Claude {
    $cause = 'other'
    $binCleared = $false
    foreach ($attempt in 1..2) {
        # Checked before anything is deleted: an offline PC must keep its bin.
        $size = Get-ReleaseSize
        if ($size -eq 0) { return 'network' }
        # Measured: the installer keeps three full copies of claude.exe on the disk at its peak.
        $needed = 3 * $size
        if ((Get-FreeBytes $env:USERPROFILE) -lt $needed + 150MB -and -not $binCleared) { Clear-Bin; $binCleared = $true }
        if ((Get-FreeBytes $env:USERPROFILE) -lt $needed) { $cause = 'space'; break }

        Write-Line 'Claude Code indiriliyor ve kuruluyor. Birkaç dakika sürebilir, pencereyi kapatma.'
        $lowest = Invoke-Installer $env:USERPROFILE
        if (Test-ClaudeExe (Get-ClaudePath $env:USERPROFILE)) { $script:ClaudeRoot = $env:USERPROFILE; return 'ok' }
        if ((Get-ReleaseSize) -eq 0) { return 'network' }
        # Out of space if what was left at the lowest point could not hold one more copy.
        if ($lowest -ge $size + 150MB) { $cause = 'other'; continue }
        $cause = 'space'
        if ($binCleared) { break }
        Clear-Bin
        $binCleared = $true
    }
    if ($cause -ne 'space') { return $cause }

    foreach ($drive in Get-OtherDrives) {
        if ((Get-FreeBytes $drive.Name) -lt $needed + 650MB) { continue }
        $root = New-PrivateFolder $drive.Name
        if (-not $root) { continue }
        Write-Line "Bu diskte yer yetmedi. $($drive.Name.Substring(0, 2)) diskine kuruluyor, pencereyi kapatma."
        $null = Invoke-Installer $root
        if (Test-ClaudeExe (Get-ClaudePath $root)) { $script:ClaudeRoot = $root; return 'ok' }
        if ((Get-ReleaseSize) -eq 0) { return 'network' }
        return 'other'
    }
    return 'space'
}

# Looks for a working Claude Code. Sets $script:ClaudeRoot when it is one of our two locations.
function Find-Claude {
    $path = Get-ClaudePath $env:USERPROFILE
    if (Test-ClaudeExe $path) { $script:ClaudeRoot = $env:USERPROFILE; return $path }
    $command = Get-Command claude.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command -and (Test-ClaudeExe $command.Source)) { $script:ClaudeRoot = $env:USERPROFILE; return $command.Source }
    foreach ($drive in [IO.DriveInfo]::GetDrives()) {
        if ($drive.DriveType -ne 'Fixed') { continue }
        $root = Join-Path $drive.Name $FolderName
        $path = Get-ClaudePath $root
        if ((Test-Path -LiteralPath $path) -and (Test-InternalDrive $drive) -and (Test-ClaudeExe $path)) {
            $script:ClaudeRoot = $root
            return $path
        }
    }
    return $null
}

function Start-Claude([string]$Path) {
    if ($script:ClaudeRoot -ne $env:USERPROFILE) {
        # An update would go to the full drive, so this copy stays at its version.
        $env:DISABLE_AUTOUPDATER = '1'
        $env:CLAUDE_CODE_TMPDIR = Join-Path $script:ClaudeRoot '.claude\temp'
        # Sign-in must survive a completely full C:. Once used, this folder stays in use.
        $config = Join-Path $script:ClaudeRoot 'config'
        if ((Test-Path -LiteralPath $config) -or (Get-FreeBytes $env:USERPROFILE) -lt $SmallConfigBytes) {
            $null = [IO.Directory]::CreateDirectory($config)
            $env:CLAUDE_CONFIG_DIR = $config
        }
    }
    $folder = Join-Path $env:USERPROFILE $FolderName
    try { $null = [IO.Directory]::CreateDirectory($folder) } catch { $folder = $script:ClaudeRoot }
    Set-Location -LiteralPath $folder
    & $Path ($FirstPrompt.Trim())
}

# Sets $script:ExitCode instead of returning it: capturing the output would take the console away from claude.
function Invoke-Main {
    if (-not (Test-SupportedWindows)) { Write-Failure 'unsupported'; $script:ExitCode = 11; return }

    # Held until this window closes, so a second double-click cannot start a second setup.
    $script:Mutex = New-Object Threading.Mutex($false, 'Local\ClaudeKolayKurulum')
    try { $first = $script:Mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $first = $true }
    if (-not $first) { Write-Failure 'running'; $script:ExitCode = 12; return }

    Write-Line 'Claude Kolay Kurulum' 'Cyan'
    $path = Find-Claude
    if (-not $path) {
        $result = Install-Claude
        if ($result -ne 'ok') {
            Write-Failure $result
            if ($result -eq 'space') { Open-StorageSettings }
            $script:ExitCode = @{ network = 13; space = 14; other = 15 }[$result]
            return
        }
        $path = Get-ClaudePath $script:ClaudeRoot
    }
    Write-Line 'Claude Code hazır, açılıyor...' 'Green'
    Write-Line 'İlk açılışta İngilizce sorular çıkar. Sırayla şunları yap:'
    Write-Line '  - Renk sorusu (text style): Enter tuşuna bas.'
    Write-Line '  - Giriş sorusu (login): Enter tuşuna bas, açılan tarayıcıda Claude hesabınla gir.'
    Write-Line '  - "Press Enter to continue": Enter tuşuna bas.'
    Write-Line '  - "Trust this folder?": önce AŞAĞI OK tuşuna, sonra Enter tuşuna bas.' 'Yellow'
    Start-Claude $path
    Write-Host ''
    Write-Line 'Claude kapandı. Tekrar açmak için aynı dosyaya çift tıkla.'
    $script:ExitCode = 0
}

function Open-StorageSettings {
    try { Start-Process 'ms-settings:storagesense' } catch { }
}

# The tests load the functions without running them.
if ($env:CKK_LOAD_ONLY -ne '1') {
    try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    Remove-Item Env:CKK_SELF, Env:CKK_PS -ErrorAction SilentlyContinue
    $script:ExitCode = 1
    Invoke-Main
    exit $script:ExitCode
}
