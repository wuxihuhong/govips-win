param(
    [string]$WorkspaceRoot = $PSScriptRoot,
    [ValidateSet('Report', 'Clean')]
    [string]$Mode = 'Report',
    [switch]$AllSafe,
    [switch]$AllOptional,
    [switch]$IncludeWingetTemp,
    [switch]$IncludeWorkspaceArchives,
    [switch]$IncludeBuildOutput,
    [switch]$IncludeGoBuildCache,
    [switch]$IncludeWorkspaceTools,
    [switch]$IncludePkgConfigLite,
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$WorkspaceRoot = (Resolve-Path $WorkspaceRoot).Path
$ToolsRoot = Join-Path $WorkspaceRoot '.tools'

if ($AllSafe) {
    $IncludeWingetTemp = $true
    $IncludeWorkspaceArchives = $true
    $IncludeBuildOutput = $true
    $IncludeGoBuildCache = $true
}

if ($AllOptional) {
    $IncludeWorkspaceTools = $true
    $IncludePkgConfigLite = $true
}

function Write-Step {
    param([string]$Message)
    Write-Host "==> $Message" -ForegroundColor Cyan
}

function New-ChecklistItem {
    param(
        [string]$Category,
        [string]$TargetType,
        [string]$Target,
        [bool]$Selected,
        [string]$Risk,
        [string]$Reason,
        [bool]$Exists
    )

    [pscustomobject]@{
        Category = $Category
        TargetType = $TargetType
        Target = $Target
        Selected = $Selected
        Exists = $Exists
        Risk = $Risk
        Reason = $Reason
    }
}

function Test-PathOrCommand {
    param(
        [string]$TargetType,
        [string]$Target
    )

    if ($TargetType -eq 'path') {
        return Test-Path $Target
    }

    return $true
}

function Remove-ChecklistItem {
    param([pscustomobject]$Item)

    if (-not $Item.Selected) {
        return
    }

    if ($Item.TargetType -eq 'path') {
        if (-not (Test-Path $Item.Target)) {
            Write-Host "SKIP  $($Item.Target)" -ForegroundColor DarkYellow
            return
        }

        Remove-Item -Path $Item.Target -Recurse -Force
        Write-Host "REMOVED $($Item.Target)" -ForegroundColor Green
        return
    }

    if ($Item.TargetType -eq 'command') {
        Write-Host "RUN   $($Item.Target)" -ForegroundColor Green
        Invoke-Expression $Item.Target
    }
}

function Get-GoBuildCache {
    $go = Get-Command go -ErrorAction SilentlyContinue
    if (-not $go) {
        return $null
    }

    $cachePath = & $go.Source env GOCACHE
    if ([string]::IsNullOrWhiteSpace($cachePath)) {
        return $null
    }

    return $cachePath.Trim()
}

function Get-WingetResidualPaths {
    $results = @()
    $tempWinget = Join-Path $env:LOCALAPPDATA 'Temp\WinGet'
    if (Test-Path $tempWinget) {
        $matches = Get-ChildItem -Path $tempWinget -Recurse -Force -ErrorAction SilentlyContinue |
            Where-Object {
                $_.FullName -match 'MartinStorsjo\.LLVM-MinGW\.UCRT' -or
                $_.FullName -match 'llvm-mingw' -or
                $_.FullName -match 'LLVM-MinGW'
            } |
            Select-Object -ExpandProperty FullName -Unique
        $results += $matches
    }

    $manifestCache = Join-Path $env:LOCALAPPDATA 'Temp\WinGet\cache\V2_M\Microsoft.Winget.Source_8wekyb3d8bbwe\manifests\m\MartinStorsjo\LLVM-MinGW'
    if (Test-Path $manifestCache) {
        $results += $manifestCache
    }

    return $results | Sort-Object -Unique
}

$checklist = New-Object System.Collections.Generic.List[object]

foreach ($wingetPath in (Get-WingetResidualPaths)) {
    $checklist.Add((New-ChecklistItem -Category 'Failed winget attempt cache' -TargetType 'path' -Target $wingetPath -Selected $IncludeWingetTemp -Risk 'safe' -Reason 'This was created by the unsuccessful winget-based llvm-mingw attempt and is not needed for the final toolchain.' -Exists (Test-PathOrCommand -TargetType 'path' -Target $wingetPath)))
}

$workspaceArchivePaths = @(
    (Join-Path $ToolsRoot 'vips.zip'),
    (Join-Path $ToolsRoot 'llvm-mingw.zip')
)

foreach ($archivePath in $workspaceArchivePaths) {
    $checklist.Add((New-ChecklistItem -Category 'Workspace archive cache' -TargetType 'path' -Target $archivePath -Selected $IncludeWorkspaceArchives -Risk 'safe' -Reason 'This zip is only a local cache for reinstall/re-extract and is not needed for build or runtime once extraction is complete.' -Exists (Test-PathOrCommand -TargetType 'path' -Target $archivePath)))
}

$buildOutputPath = Join-Path $WorkspaceRoot 'target\debug_bin\govips-win.exe'
$checklist.Add((New-ChecklistItem -Category 'Build output' -TargetType 'path' -Target $buildOutputPath -Selected $IncludeBuildOutput -Risk 'safe' -Reason 'This executable can always be recreated by running the build task again.' -Exists (Test-PathOrCommand -TargetType 'path' -Target $buildOutputPath)))

$goCachePath = Get-GoBuildCache
if ($goCachePath) {
    $checklist.Add((New-ChecklistItem -Category 'Go build cache' -TargetType 'path' -Target $goCachePath -Selected $IncludeGoBuildCache -Risk 'optional' -Reason 'This is a shared Go compiler cache. It is safe to regenerate, but deleting it affects all Go projects on this machine.' -Exists (Test-PathOrCommand -TargetType 'path' -Target $goCachePath)))
}

$workspaceToolPaths = @(
    (Join-Path $ToolsRoot 'vips'),
    (Join-Path $ToolsRoot 'llvm-mingw')
)

foreach ($toolPath in $workspaceToolPaths) {
    $checklist.Add((New-ChecklistItem -Category 'Workspace native toolchain' -TargetType 'path' -Target $toolPath -Selected $IncludeWorkspaceTools -Risk 'high' -Reason 'Deleting this removes the final working native Windows dependency and will break govips build or runtime until setup is rerun.' -Exists (Test-PathOrCommand -TargetType 'path' -Target $toolPath)))
}

$pkgConfigCommand = 'choco uninstall pkgconfiglite -y'
$pkgConfigExists = [bool](Get-Command choco -ErrorAction SilentlyContinue) -and (Test-Path 'C:\ProgramData\chocolatey\bin\pkg-config.exe')
$checklist.Add((New-ChecklistItem -Category 'System package' -TargetType 'command' -Target $pkgConfigCommand -Selected $IncludePkgConfigLite -Risk 'high' -Reason 'This removes the globally installed pkg-config executable. It may affect other projects that depend on pkg-config.' -Exists $pkgConfigExists))

Write-Step 'Cleanup checklist'
$checklist |
    Sort-Object Category, Target |
    Format-Table Category, Selected, Exists, Risk, Target -AutoSize

Write-Host ''
Write-Step 'Reason summary'
foreach ($item in ($checklist | Sort-Object Category, Target)) {
    Write-Host "[$($item.Risk)] $($item.Target)"
    Write-Host "    $($item.Reason)"
}

if ($Mode -eq 'Report') {
    Write-Host ''
    Write-Step 'Report only; nothing was deleted'
    return
}

if (-not $Force) {
    throw 'Clean mode is destructive. Re-run with -Force after checking the report.'
}

Write-Host ''
Write-Step 'Executing selected cleanup items'
foreach ($item in ($checklist | Where-Object { $_.Selected -and $_.Exists })) {
    Remove-ChecklistItem -Item $item
}

Write-Host ''
Write-Step 'Cleanup complete'
