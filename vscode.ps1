# Windows PowerShell 5.1 / PowerShell 7. Only target the existing course import.
param([string]$ProfileName = 'debug', [switch]$Verify)
$ErrorActionPreference = 'Stop'
if ($args.Count -or $ProfileName -cnotin @('minimal','standard','debug')) {
    Write-Error 'Usage: .\vscode.ps1 [minimal|standard|debug] [-Verify]' -ErrorAction Continue
    exit 2
}
$arch = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
switch ($arch) {
    AMD64 { $machine = 'x86_64' }
    ARM64 { $machine = 'aarch64'; Write-Warning 'Windows ARM64 is experimental and untested.' }
    default { throw 'Use Windows x64 or ARM64.' }
}
if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) { throw 'Install current WSL2 first. See WINDOWS.md.' }
$distro = 'KernelLab74'
$entry = @(Get-ChildItem 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss' -ErrorAction SilentlyContinue |
    Get-ItemProperty | Where-Object DistributionName -eq $distro)
$base = Join-Path $env:LOCALAPPDATA 'KernelLab74\Ubuntu'
if ($entry.Count -ne 1 -or $entry[0].Version -ne 2 -or
    ($entry[0].BasePath -replace '^\\\\\?\\','') -ne $base) {
    throw 'Expected the dedicated KernelLab74 WSL2 import. Check wsl -l -v and WINDOWS.md before running .\lab.ps1 setup.'
}
$target = @('-d', $distro)
& wsl.exe @target -u student --cd $PSScriptRoot --exec env KERNELLAB_WSL=1 bash vscode/wsl.sh $machine $ProfileName
if ($LASTEXITCODE) { throw 'Workspace preparation failed. Check .\lab.ps1 setup and prepare the profile first.' }
if ($Verify) {
    & wsl.exe @target -u student --cd $PSScriptRoot --exec python3 -u vscode/verify.py $ProfileName
    exit $LASTEXITCODE
}
$cli = Get-Command code.cmd -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
$code = if ($cli) { $cli.Source } else {
    foreach ($dir in @("$env:LOCALAPPDATA\Programs", $env:ProgramFiles)) {
        $path = Join-Path $dir 'Microsoft VS Code\bin\code.cmd'
        if (Test-Path -LiteralPath $path) { $path; break }
    }
}
if (!$code) { throw 'Install Visual Studio Code for Windows and add its bin directory to PATH.' }
# Remote WSL starts as the registered default user. Never launch a root editor.
$user = & wsl.exe @target --exec id -un
if ($LASTEXITCODE) { throw 'Cannot determine the WSL default account.' }
if ($user -eq 'root') {
    # --manage can stop an active distribution. Only change a quiet import.
    $processes = & wsl.exe @target --exec ps -eo comm=
    if ($LASTEXITCODE -or !$processes -or
        ($processes -notmatch '^(init(\(.*)?|SessionLeader|Relay\(\d+\)|ps)$')) {
        throw 'First launch changes the default account and may stop KernelLab74. Finish builds and close lab sessions first.'
    }
    & wsl.exe --manage $distro --set-default-user student
    if ($LASTEXITCODE) { throw 'Update WSL for --set-default-user and retry.' }
    $user = & wsl.exe @target --exec id -un
}
if ($LASTEXITCODE -or $user -cne 'student') {
    throw 'Expected student. Check the KernelLab74 default user and /etc/wsl.conf. Close lab sessions before restarting this distro.'
}
$extension = 'ms-vscode-remote.remote-wsl'
$installed = & $code --list-extensions
if ($LASTEXITCODE) { throw 'Cannot list Windows VS Code extensions.' }
if ($extension -notin $installed) {
    & $code --install-extension $extension
    if ($LASTEXITCODE) { throw 'Install Microsoft WSL in VS Code on Windows and retry.' }
}
$uri = "vscode-remote://wsl+$distro/home/student/KernelLab/.editor/KernelLab-$ProfileName.code-workspace"
& $code --new-window --file-uri $uri
if ($LASTEXITCODE) { throw 'VS Code launch failed. Check the WSL extension log.' }
Write-Host "Check WSL: $distro, install rust-lang.rust-analyzer there and open Labs/hello_lab/hello_lab.rs."
