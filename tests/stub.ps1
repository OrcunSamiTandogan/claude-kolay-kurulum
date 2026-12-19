# Runs the real file against a stub claude.exe: the prompt must arrive as one intact argument.
. "$PSScriptRoot\common.ps1"
$realProfile = $env:USERPROFILE
$source = @'
using System; using System.IO; using System.Text;
static class Stub {
    static int Main(string[] args) {
        if (args.Length == 1 && args[0] == "--version") { Console.WriteLine("9.9.9 (stub)"); return 0; }
        string o = Environment.GetEnvironmentVariable("STUB_OUT");
        File.WriteAllText(o + ".count", args.Length.ToString());
        File.WriteAllText(o + ".prompt", args.Length > 0 ? args[0] : "", new UTF8Encoding(false));
        File.WriteAllText(o + ".cwd", Environment.CurrentDirectory, new UTF8Encoding(false));
        File.WriteAllText(o + ".profile", Environment.GetEnvironmentVariable("USERPROFILE"), new UTF8Encoding(false));
        return 0;
    }
}
'@
$letters = -join [char[]](0x15E, 0xFC, 0x6B, 0x72, 0xFC, 0x20, 0xC7, 0x61, 0x11F, 0x6C, 0x131)
$profileDir = Join-Path $env:RUNNER_TEMP "profiles\$letters & Co"
$bin = Join-Path $profileDir '.local\bin'
$null = New-Item -ItemType Directory -Force $bin
Add-Type -TypeDefinition $source -OutputAssembly (Join-Path $env:RUNNER_TEMP 'stub.exe') -OutputType ConsoleApplication
Copy-Item (Join-Path $env:RUNNER_TEMP 'stub.exe') (Join-Path $bin 'claude.exe')
# The downloaded file also sits in a folder with a difficult name.
$copy = Join-Path $profileDir 'claude-kolay-kurulum (1).cmd'
Copy-Item $CmdFile $copy
$CmdFile = $copy
$env:STUB_OUT = Join-Path $env:RUNNER_TEMP 'stub-out'
$env:USERPROFILE = $profileDir
Invoke-CmdFile
$env:USERPROFILE = $realProfile

Assert 'exit code 0' ($CmdExitCode -eq 0)
$read = { param($part) [IO.File]::ReadAllText("$env:STUB_OUT.$part", [Text.Encoding]::UTF8) }
Assert 'one argument' ((& $read 'count') -eq '1')
$env:CKK_LOAD_ONLY = '1'; Invoke-Expression (Get-EmbeddedScript); Remove-Item Env:CKK_LOAD_ONLY
Assert 'prompt is byte for byte the same' ((& $read 'prompt') -ceq $FirstPrompt.Trim())
Assert 'prompt has real Turkish letters' ((& $read 'prompt').Contains([string][char]0x15F))
Assert 'runs in its own folder' ((& $read 'cwd') -eq (Join-Path $profileDir 'ClaudeKolayKurulum'))
Assert 'session sees the real profile' ((& $read 'profile') -eq $profileDir)

# Second double-click while the first window is open.
$mutex = New-Object Threading.Mutex($true, 'Local\ClaudeKolayKurulum')
Invoke-CmdFile
$mutex.ReleaseMutex()
Assert 'second window stops with code 12' ($CmdExitCode -eq 12)
Complete-Tests
