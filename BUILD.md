# Building Devious Playtime 1.1.1

The player archive is ready for a mod manager. For a local source build use Windows x64, PowerShell 7, Python 3.10+ x64, Visual Studio C++ tools, CMake, Ninja and vcpkg.

## Native plugin

Use the [Mechanics 1.1.1 build instructions](https://github.com/marcus-58/Devious-Mechanics/blob/main/BUILD.md) to prepare its CommonLibSSE-NG checkout and vcpkg packages. The tested revision is `98f770bff0b3ea4e3be5be4a12b2cf385c270554`. Set `$core` to the Mechanics checkout. The native build uses `external/CommonLibSSE-NG-alandtse` and `build/vcpkg_installed_alandtse` underneath it.

```powershell
pwsh -NoProfile -File Source/Build/Build-Native.ps1 -CoreModDir $core
```

## Papyrus

Set `$game` to the Skyrim directory containing the Creation Kit compiler and `$mods` to your mod source root. Supply vanilla and SKSE scripts, the public Mechanics 1.1.1 sources and the dependency sources listed in `Source/Build/Build-Papyrus.ps1`. Provide `TESV_Papyrus_Flags.flg` and extracted imports under `$core/build/papyrus-imports` as listed there. Adjust import directories for your local folder names. If the XP32 mod directory has a different name, pass its Papyrus source directory with `-XP32Source`. Use Utility Plus source definitions before the base SexLab definitions to compile the optional device checks. These imports and the compile-only declarations in `Source/Build/Stubs` do not go into the player package.

```powershell
pwsh -NoProfile -File Source/Build/Build-Papyrus.ps1 -ModsDir $mods -CoreModDir $core -GameDir $game
python -B Source/Build/build_plugin.py
python -B Source/Build/stage_candidate.py
```

The last command creates a fresh directory and checks the rebuilt dialogue and plugin against your build. The verifier loads the local DLL to query its version. Run it only on a trusted build. Set `$candidate` to the printed path for the following checks.

```powershell
python -B Source/Build/verify_package.py $candidate
python -B Source/Build/test_interactions.py "$core/Source/Build" $candidate
python -B Source/Build/test_tease_gear.py "$core/Source/Build" $candidate
```

The replays use compiled scripts with simulated services. Live timing, device behavior and installed animation availability still require in-game checks. The voice pack is separate and is not rebuilt by these commands.
