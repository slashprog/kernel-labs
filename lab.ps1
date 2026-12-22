# Windows PowerShell 5.1 or PowerShell 7. Run from a Windows checkout.
$ErrorActionPreference = 'Stop'
$Distro = 'KernelLab74'
$NativeArch = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
switch ($NativeArch) {
    'AMD64' {
        $Arch = 'amd64'
        $Digest = 'a496a960472ce474a59590b8987d3a1135d3cbef1991f3b1abe8cacfea8bf85a'
    }
    'ARM64' {
        Write-Warning 'Windows ARM64 support is experimental and untested.'
        $Arch = 'arm64'
        $Digest = '5a1906794ced63a71a8119c3f211ef5f0bbe0a243001b4bbd41fdf80c5b219fd'
    }
    default { throw 'Use Windows x64 or ARM64.' }
}
$State = Join-Path $env:LOCALAPPDATA 'KernelLab74'
$Marker = Join-Path $State 'imported.sha256'
$Drive = Join-Path $State 'Ubuntu'
if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) {
    throw 'Install WSL2 first. See WINDOWS.md.'
}

function Initialize-Workspace {
    if (Test-Path -LiteralPath $Marker) {
        if ((Get-Content -LiteralPath $Marker -Raw).Trim() -ne $Digest) {
            throw 'Existing Ubuntu import differs. Preserve the workspace and check WINDOWS.md.'
        }
        return
    }
    if (Test-Path -LiteralPath $Drive) {
        throw "Refusing to replace $Drive. Check WINDOWS.md."
    }
    $null = New-Item -ItemType Directory -Force -Path $State
    $File = "ubuntu-base-26.04.1-base-$Arch.tar.gz"
    $Archive = Join-Path $State $File
    if (-not (Test-Path -LiteralPath $Archive)) {
        $Url = "https://cdimage.ubuntu.com/ubuntu-base/releases/26.04/release/$File"
        Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile "$Archive.part"
        Move-Item -LiteralPath "$Archive.part" -Destination $Archive
    }
    if ((Get-FileHash -Algorithm SHA256 -LiteralPath $Archive).Hash -ne $Digest) {
        throw "Corrupt Ubuntu archive at $Archive. Check the download before retrying."
    }
    $Tar = Join-Path $State 'ubuntu-base.tar'
    $InputFile = [IO.File]::OpenRead($Archive)
    try {
        $Stream = [IO.Compression.GZipStream]::new($InputFile, [IO.Compression.CompressionMode]::Decompress)
        try {
            $OutputFile = [IO.File]::Create($Tar)
            try { $Stream.CopyTo($OutputFile) } finally { $OutputFile.Dispose() }
        } finally { $Stream.Dispose() }
    } finally { $InputFile.Dispose() }
    & wsl.exe --import $Distro $Drive $Tar --version 2
    if ($LASTEXITCODE -ne 0) {
        throw 'Import failed. Check WSL2 availability and whether KernelLab74 already exists.'
    }
    Set-Content -Encoding Ascii -LiteralPath $Marker -Value $Digest
    Remove-Item -LiteralPath $Tar
}

$LabArgs = @($args)
if ($LabArgs.Count -gt 0 -and $LabArgs[0] -eq 'setup') {
    if ($LabArgs.Count -ne 1) { throw 'Usage: .\lab.ps1 setup' }
    Initialize-Workspace
    & wsl.exe --distribution $Distro --user root --cd $PSScriptRoot --exec bash windows/setup.sh $Arch
    if ($LASTEXITCODE -ne 0) { throw 'Ubuntu provisioning failed. Retry setup after correcting the error.' }
    Write-Host 'Ready. Run .\lab.ps1 minimal or .\lab.ps1 day0.'
    exit 0
}
if (-not (Test-Path -LiteralPath $Marker) -or (Get-Content -LiteralPath $Marker -Raw).Trim() -ne $Digest) {
    throw 'Run .\lab.ps1 setup first.'
}
if ($LabArgs.Count -ge 3 -and $LabArgs[0] -in @('shell', 'reload')) {
    $Project = (Resolve-Path -LiteralPath $LabArgs[2]).ProviderPath
    $LinuxProject = & wsl.exe --distribution $Distro --user student --exec wslpath -a $Project
    if ($LASTEXITCODE -ne 0) { throw 'Could not map the project directory into WSL.' }
    $LabArgs[2] = $LinuxProject.Trim()
}
& wsl.exe --distribution $Distro --user student --cd $PSScriptRoot --exec env KERNELLAB_WSL=1 bash ./lab.sh @LabArgs
exit $LASTEXITCODE
