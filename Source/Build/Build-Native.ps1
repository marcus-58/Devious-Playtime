param(
    [string]$CoreModDir = $env:DEVIOUS_MECHANICS_DIR
)

$ErrorActionPreference = 'Stop'
if (-not $CoreModDir) { $CoreModDir = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path }
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$locator = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$vs = & $locator -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (!$vs) { throw 'Missing Visual Studio x64 C++ toolset' }
Import-Module "$vs\Common7\Tools\Microsoft.VisualStudio.DevShell.dll"
Enter-VsDevShell -VsInstallPath $vs -SkipAutomaticLocation -DevCmdArguments '-arch=x64 -host_arch=x64'

$library = Join-Path $CoreModDir 'external\CommonLibSSE-NG'
$packages = Join-Path $CoreModDir 'build\vcpkg_installed'
$prefix = Join-Path $packages 'x64-windows-static-md'
if (!(Test-Path "$prefix\share\spdlog\spdlogConfig.cmake")) {
    & "$vs\VC\vcpkg\vcpkg.exe" install "--x-manifest-root=$library" "--x-install-root=$packages" --triplet=x64-windows-static-md --x-no-default-features
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
}

$objects = Join-Path $root 'build\native'
$configure = @(
    '-S', $root, '-B', $objects, '-G', 'Ninja',
    '-DCMAKE_BUILD_TYPE=Release', '-DCOMMONLIB_PREBUILT=OFF',
    "-DCOMMONLIB=$library", "-DCMAKE_PREFIX_PATH=$prefix",
    '-DENABLE_SKYRIM_SE=ON', '-DENABLE_SKYRIM_AE=ON', '-DENABLE_SKYRIM_VR=OFF'
)
$minhook = Join-Path $CoreModDir 'build\vcpkg_cache_alandtse\minhook-v1.3.4'
if (Test-Path -LiteralPath "$minhook\src\hde\hde64.c") {
    $configure += "-DFETCHCONTENT_SOURCE_DIR_HDE64=$minhook"
}
cmake @configure
if ($LASTEXITCODE) { exit $LASTEXITCODE }
cmake --build $objects --target DeviousPlaytime --parallel 6
if ($LASTEXITCODE) { exit $LASTEXITCODE }

New-Item -ItemType Directory -Force "$root\SKSE\Plugins" | Out-Null
Copy-Item "$objects\DeviousPlaytime.dll" "$root\SKSE\Plugins\DeviousPlaytime.dll" -Force
Write-Host "Built SKSE\Plugins\DeviousPlaytime.dll successfully."
exit 0
