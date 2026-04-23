param(
    [string]$WorkspaceRoot = $PSScriptRoot,
    [switch]$SkipBuildValidation
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$WorkspaceRoot = (Resolve-Path $WorkspaceRoot).Path
$ToolsRoot = Join-Path $WorkspaceRoot '.tools'

$VipsVersion = '8.18.2'
$VipsZipName = "vips-dev-x64-web-$VipsVersion.zip"
$VipsUrl = "https://github.com/libvips/build-win64-mxe/releases/download/v$VipsVersion/$VipsZipName"
$VipsZipPath = Join-Path $ToolsRoot 'vips.zip'
$VipsRoot = Join-Path $ToolsRoot 'vips'

$LlvmVersion = '20260421'
$LlvmDirName = "llvm-mingw-$LlvmVersion-ucrt-x86_64"
$LlvmZipName = "$LlvmDirName.zip"
$LlvmUrl = "https://github.com/mstorsjo/llvm-mingw/releases/download/$LlvmVersion/$LlvmZipName"
$LlvmZipPath = Join-Path $ToolsRoot 'llvm-mingw.zip'
$LlvmBase = Join-Path $ToolsRoot 'llvm-mingw'
$LlvmRoot = Join-Path $LlvmBase $LlvmDirName

$PkgConfigPath = 'C:\ProgramData\chocolatey\bin\pkg-config.exe'

function Write-Step {
    param([string]$Message)
    Write-Host "==> $Message" -ForegroundColor Cyan
}

function Ensure-Directory {
    param([string]$Path)
    if (-not (Test-Path $Path)) {
        New-Item -ItemType Directory -Path $Path | Out-Null
    }
}

function Download-IfMissing {
    param(
        [string]$Url,
        [string]$Destination
    )

    if (Test-Path $Destination) {
        Write-Step "Reusing $(Split-Path $Destination -Leaf)"
        return
    }

    Write-Step "Downloading $(Split-Path $Destination -Leaf)"
    Invoke-WebRequest -Uri $Url -OutFile $Destination
}

function Ensure-PkgConfig {
    $pkgConfig = Get-Command pkg-config -ErrorAction SilentlyContinue
    if ($pkgConfig) {
        return $pkgConfig.Source
    }

    $choco = Get-Command choco -ErrorAction SilentlyContinue
    if (-not $choco) {
        throw 'pkg-config is missing and Chocolatey is not available. Install pkgconfiglite manually first.'
    }

    Write-Step 'Installing pkgconfiglite with Chocolatey'
    & $choco.Source install pkgconfiglite -y

    if (-not (Test-Path $PkgConfigPath)) {
        throw 'pkgconfiglite install did not produce C:\ProgramData\chocolatey\bin\pkg-config.exe'
    }

    return $PkgConfigPath
}

function Expand-Vips {
    if (Test-Path $VipsRoot) {
        Write-Step 'Reusing extracted libvips'
        return
    }

    $tempExtract = Join-Path $ToolsRoot '_extract_vips'
    if (Test-Path $tempExtract) {
        Remove-Item -Path $tempExtract -Recurse -Force
    }

    Write-Step 'Extracting libvips'
    Expand-Archive -Path $VipsZipPath -DestinationPath $tempExtract -Force

    $sourceDir = Get-ChildItem -Path $tempExtract -Directory | Select-Object -First 1
    if (-not $sourceDir) {
        throw 'Could not find the extracted libvips directory.'
    }

    Move-Item -Path $sourceDir.FullName -Destination $VipsRoot
    Remove-Item -Path $tempExtract -Recurse -Force
}

function Expand-Llvm {
    Ensure-Directory -Path $LlvmBase

    if (Test-Path $LlvmRoot) {
        Write-Step 'Reusing extracted llvm-mingw'
        return
    }

    Write-Step 'Extracting llvm-mingw'
    Expand-Archive -Path $LlvmZipPath -DestinationPath $LlvmBase -Force

    if (-not (Test-Path $LlvmRoot)) {
        throw "Could not find the extracted llvm-mingw directory: $LlvmRoot"
    }
}

function Update-VipsPc {
    $vipsPcPath = Join-Path $VipsRoot 'lib\pkgconfig\vips.pc'
    if (-not (Test-Path $vipsPcPath)) {
        throw "Missing vips.pc: $vipsPcPath"
    }

    Write-Step 'Normalizing vips.pc'
    $content = Get-Content -Path $vipsPcPath -Raw
    $updated = [regex]::Replace($content, '^Libs\.private:.*$', 'Libs.private:', 'Multiline')
    Set-Content -Path $vipsPcPath -Value $updated -NoNewline
}

function Ensure-ImportLibraries {
    $libDir = Join-Path $VipsRoot 'lib'
    $pairs = @(
        @{ Lib = 'libvips.lib'; A = 'libvips.a' },
        @{ Lib = 'libglib-2.0.lib'; A = 'libglib-2.0.a' },
        @{ Lib = 'libgobject-2.0.lib'; A = 'libgobject-2.0.a' },
        @{ Lib = 'libgio-2.0.lib'; A = 'libgio-2.0.a' }
    )

    foreach ($pair in $pairs) {
        $libPath = Join-Path $libDir $pair.Lib
        $aPath = Join-Path $libDir $pair.A

        if (-not (Test-Path $libPath)) {
            throw "Missing import library: $libPath"
        }

        if (-not (Test-Path $aPath)) {
            Write-Step "Creating $($pair.A) from $($pair.Lib)"
            Copy-Item -Path $libPath -Destination $aPath
        }
    }
}

function Test-Toolchain {
    param([string]$ResolvedPkgConfigPath)

    $gccPath = Join-Path $LlvmRoot 'bin\x86_64-w64-mingw32-gcc.exe'
    $gxxPath = Join-Path $LlvmRoot 'bin\x86_64-w64-mingw32-g++.exe'
    $vipsBin = Join-Path $VipsRoot 'bin'
    $vipsPkgConfig = Join-Path $VipsRoot 'lib\pkgconfig'

    if (-not (Test-Path $gccPath)) {
        throw "Missing compiler: $gccPath"
    }

    if (-not (Test-Path $gxxPath)) {
        throw "Missing compiler: $gxxPath"
    }

    $env:CC = $gccPath
    $env:CXX = $gxxPath
    $env:CGO_ENABLED = '1'
    $env:CGO_CFLAGS = ''
    $env:CGO_CPPFLAGS = ''
    $env:CGO_CXXFLAGS = ''
    $env:CGO_LDFLAGS = "-L$($VipsRoot)\lib"
    $env:PKG_CONFIG = $ResolvedPkgConfigPath
    $env:PKG_CONFIG_PATH = $vipsPkgConfig
    $env:PKG_CONFIG_LIBDIR = $vipsPkgConfig
    $env:VIPS_HOME = $VipsRoot
    $env:PATH = "$($LlvmRoot)\bin;$vipsBin;$env:PATH"

    Write-Step 'Checking pkg-config and libvips'
    & $ResolvedPkgConfigPath --modversion vips
    & (Join-Path $vipsBin 'vips.exe') --version

    if ($SkipBuildValidation) {
        return
    }

    Write-Step 'Running go build validation'
    Push-Location $WorkspaceRoot
    try {
        go clean -cache
        go build -o target\debug_bin\govips-win.exe .
    }
    finally {
        Pop-Location
    }
}

Write-Step 'Preparing workspace tool directories'
Ensure-Directory -Path $ToolsRoot

$resolvedPkgConfig = Ensure-PkgConfig
Download-IfMissing -Url $VipsUrl -Destination $VipsZipPath
Download-IfMissing -Url $LlvmUrl -Destination $LlvmZipPath
Expand-Vips
Expand-Llvm
Update-VipsPc
Ensure-ImportLibraries
Test-Toolchain -ResolvedPkgConfigPath $resolvedPkgConfig

Write-Step 'Windows govips setup is ready'
Write-Host "Workspace: $WorkspaceRoot"
Write-Host "libvips:   $VipsRoot"
Write-Host "llvm-mingw: $LlvmRoot"
Write-Host "pkg-config: $resolvedPkgConfig"