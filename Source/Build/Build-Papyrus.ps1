<#
.SYNOPSIS
    Compiles all Devious Playtime Papyrus scripts (.psc -> .pex) with 0 errors and 0 warnings.

.DESCRIPTION
    Prerequisites:
      1. Skyrim SE Creation Kit PapyrusCompiler.exe under -GameDir\Papyrus Compiler\PapyrusCompiler.exe
      2. MO2 mod source folders under -ModsDir (Devious Devices NG, SexLab Framework + Utility Plus,
         PapyrusUtil SE, PO3 Papyrus Extender, OSL Aroused, MfgFix NG, JContainers SE, OStim Standalone,
         ConsoleUtilSSE NG, XP32, SLIF)
      3. Devious Mechanics core repo (-CoreModDir) providing Source\Scripts\BSSNative.psc and the
         extracted import cache at build\papyrus-imports\ (Vanilla, BSA, DDlegacy, TESV_Papyrus_Flags.flg)
      4. Tracked compile-only stubs in Source\Build\Stubs\ (never deployed as runtime .pex files)
#>
param(
    [string]$ModsDir = $env:SKYRIM_MODS_DIR,
    [string]$CoreModDir = $env:DEVIOUS_MECHANICS_DIR,
    [string]$GameDir = $env:SKYRIM_SE_DIR,
    [string]$XP32Source = "$ModsDir\XP32 Maximum Skeleton Special Extended\scripts\source"
)

$mod = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$trackedStubs = Join-Path $mod 'Source\Build\Stubs'
$coreCache = Join-Path $CoreModDir 'build\papyrus-imports'

$compiler = Join-Path $GameDir 'Papyrus Compiler\PapyrusCompiler.exe'
$flagsFile = Join-Path $coreCache 'TESV_Papyrus_Flags.flg'
if (-not (Test-Path -LiteralPath $compiler)) {
    Write-Error "PapyrusCompiler.exe not found at: $compiler"
    exit 1
}
if (-not (Test-Path -LiteralPath $flagsFile)) {
    Write-Error "TESV_Papyrus_Flags.flg not found at: $flagsFile (build/extract core repo import cache first)"
    exit 1
}

$imports = @(
    "$mod\Source\Scripts",
    "$trackedStubs",
    "$CoreModDir\Source\Scripts",
    "$coreCache",
    "$ModsDir\Devious Devices NG\Source\Scripts",
    "$GameDir\Data\Scripts\Source",
    "$coreCache\Vanilla",
    "$ModsDir\SexLab Utility Plus\scripts\source",
    "$ModsDir\SexLabFrameworkSE_v163\scripts\Source",
    "$ModsDir\PapyrusUtil SE - Scripting Utility Functions\Source\Scripts",
    "$ModsDir\PapyrusUtil SE - Scripting Utility Functions\Scripts\Source",
    "$ModsDir\powerofthree's Papyrus Extender\Source\scripts",
    "$ModsDir\OSL Aroused\Scripts\Source",
    "$ModsDir\MfgFix NG\Source\Scripts",
    "$ModsDir\JContainers SE\Scripts\Source",
    "$coreCache\BSA",
    "$ModsDir\OStim Standalone\Scripts\Source",
    "$ModsDir\ConsoleUtilSSE NG\Scripts\Source",
    $XP32Source,
    "$ModsDir\SexLab Inflation Framework\Scripts\Source",
    "$coreCache\DDlegacy\Devious Devices [SE][AE][VR] 5.2. Beta 10 RC 1\90 Source Scripts\Scripts\Source"
)

New-Item -ItemType Directory -Force "$mod\build", "$mod\Scripts" | Out-Null
& $compiler "$mod\Source\Scripts" -all "-i=$($imports -join ';')" "-f=$flagsFile" "-o=$mod\Scripts" *> "$mod\build\papyrus.log"
$compileExit = $LASTEXITCODE
$log = Get-Content -LiteralPath "$mod\build\papyrus.log"
$log | Select-Object -Last 10
$warnings = $log | Where-Object { $_ -match 'error|warning|undefined|not a known|does not exist|not found|mismatch|function type|no viable|expecting' -and $_ -notmatch '0 error\(s\), 0 warning\(s\)' }
if ($warnings) {
    Write-Host "=== Diagnostics ==="
    $warnings | Select-Object -First 60
}
if ($compileExit -eq 0 -and ($log | Where-Object { $_ -match 'warning' -and $_ -notmatch '0 warning\(s\)' })) {
    Write-Error "Papyrus compilation produced warnings!"
    exit 1
}
exit $compileExit
