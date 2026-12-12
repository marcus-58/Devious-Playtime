# Devious Playtime

Consensual follower-Dom playtime, interactive bondage minigames, native dialogue trees, and an optional zero-ESP voice pack pipeline for Skyrim SE/AE, built on top of **Devious Devices NG** and [Devious Mechanics](https://github.com/marcus-58/Devious-Mechanics).

## Supported Game Versions
- Single multi-runtime SKSE DLL (`DeviousPlaytime.dll`) targeting **Skyrim SE 1.5.97**, **AE 1.6.1170**, and **1.7.104** (built with `alandtse/CommonLibSSE-NG` `ng` branch).
- Fully playtested on **1.5.97**; feedback for 1.6.1170 / 1.7.104 is welcome.
- Does **not** overwrite any Devious Devices scripts or records.

## Repository Contents
- `native/` — C++ SKSE native device scanner, expression matcher, and INI config (`DeviousPlaytime.dll`)
- `Source/Scripts/` — All 12 Papyrus scripts (`DPT*.psc`)
- `Source/Build/` — ESP builder (`build_plugin.py`), native & Papyrus build scripts, voice pack generator (`build_voicepack.py`), verifier (`verify_package.py`), and compile-only `Stubs/`
- `SKSE/Plugins/` — Default INI config, device preferences/exclusions, and dialogue/strategy JSON data
- `Interface/Translations/` — English and Simplified Chinese MCM translation files

## Building from Source
1. Clone [Devious Mechanics](https://github.com/marcus-58/Devious-Mechanics) and [alandtse/CommonLibSSE-NG](https://github.com/alandtse/CommonLibSSE-NG) (`ng` branch).
2. Run `Source/Build/Build-Native.ps1 -CoreModDir <path_to_Devious-Mechanics>` to build `DeviousPlaytime.dll`.
3. Run `Source/Build/Build-Papyrus.ps1 -ModsDir <mo2_mods_dir> -CoreModDir <path_to_Devious-Mechanics> -GameDir <skyrim_se_dir>` to compile Papyrus scripts.
4. Run `python Source/Build/build_plugin.py` to generate `DeviousPlaytime.esp`.

## Credits & AI Disclosure
- **Devious Devices** and **Devious Devices NG** teams.
- **IHateMyKite** and everyone behind **Unforgiving Devices** for design inspiration.
- The **SkyUI**, **SKSE**, **Address Library** (`meh321`), **CommonLibSSE-NG** (`CharmedBaryon` & `alandtse`), **SexLab**, **OSL Aroused**, and **UIExtensions** teams.
- **Fish Audio S2 Pro** / `audio.cpp` and **FaceFXWrapper** (`Nukem9`) for the optional voice pack pipeline.
- **AI disclosure:** Most of the design and planning was brainstormed with **Grok** and **Gemini**, most of the coding was done with **ChatGPT**, and the optional voice pack lines were generated locally with Fish Audio S2 Pro.

## License
Licensed under the **GNU General Public License v3.0** — see [LICENSE](LICENSE).
