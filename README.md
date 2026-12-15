# Devious Playtime 1.1.1

Playtime adds a consensual arrangement with a follower, two dialogue tones, three play styles and five challenges. Ask an active follower **“About our private playtime arrangement...”** to choose your rules, title and safeword. Dedicated Session focuses on escalating interactions. Travel Loop adds occasional interactions while adventuring.

## What you need

- **[Devious Mechanics 1.1.1 or later](https://github.com/marcus-58/Devious-Mechanics)** and its requirements. Install Mechanics first.
- **Skyrim SE 1.5.97** was tested in game. The same DLL targets **Steam AE 1.6.1170**, checked offline only. This combination does not support 1.7.104, VR or GOG.
- Matching SKSE64 and Address Library for SKSE Plugins, SkyUI, PapyrusUtil SE and SexLab Framework.
- **Devious Devices 5.2** and **DDNG 0.4.4** with their requirements, including ZaZ Animation Pack. Future DDNG versions may change device recognition or script compatibility.
- One compatible provider of `SexLabAroused.esm`. Mechanics handles readings. OSL Aroused was tested in game. SLO Aroused NG and Redux-style readings were checked offline only.
- Fuz Ro D'oh for silent dialogue and voice types outside the optional voice pack.

## Install or upgrade

1. Back up your profile, settings, save and matching SKSE co-save. Finish any session or challenge and quit the game. No new game is required for this update.
2. Install Mechanics 1.1.1, then **Devious Playtime v1.1.1.7z**. Replace the Playtime scripts, ESP and DLL together. Load `DeviousPlaytime.esp` after `DeviousMechanics.esp`. No patch generation is required.
3. Keep the optional **Devious Playtime - Voice Pack v1.0.0** as a separate mod. Its BSA still loads with the same ESP. Back up customized INI and JSON files and merge your changes into the new defaults, especially `animations.json`. Older settings still load but may lack the new fallback queries.
4. Launch through SKSE. Check both DD entries on the Mechanics Status page. Enable the Mechanics orgasm meter for meter-based challenges. Open Playtime **Status & Maintenance** to reload configuration and rescan devices. To roll back, restore both prior installations and your matching save.

## Playing

Choose Tease & Flirt for a lighter opening, Bound & Exposed for heavier restraints, or Chastity & Discipline for chastity gear. Use the dialogue or **Insert** to open active controls. The optional UIExtensions mod adds the radial menu. Use your safeword to stop play or **F11** for the emergency action. Hotkeys can be remapped in the MCM.

- **Escape Wager** challenges you to escape before the meter fills. **Edge Surfing** asks you to hold a target range. **Red Light, Green Light** tests when you resist.
- **Adventure Endurance** adds surges during travel. **Public Show** takes place in towns or inns.
- **Tease & Flirt** prefers an anal plug or either piercing when it needs a vibrator. A vaginal plug remains a last resort. Existing gear stays on. Special challenges and punishments have their own requirements.

## Short interactions and troubleshooting

During a Dedicated Session, ordinary paired scenes become eligible in phase two. The foreplay percentage controls the attempt after the action is chosen. Even at 100%, actions can repeat, verbal and nipple teasing stay light, and an unavailable actor, cooldown or device restriction can prevent a scene. A short scene ends at its configured stage limit. A full reward uses a separate path.

Install and register compatible two-person animations if you want more variety. In an FF pair, Kissing or Fingering entries need two female positions and multiple usable stages. SexLab Utility Plus is optional. A plug, closed suit or heavy restraint can rule out all matching entries. Playtime then uses the lighter reaction. Slap da Butt SE is optional and has separate control and camera checks.

To diagnose a missed interaction, temporarily enable `bTraceInteractions` under `[Presentation]` in `SKSE/Plugins/DeviousPlaytime.ini`, reload the configuration and look for the action in `DeviousPlaytime.log` in the SKSE log folder. Turn tracing off after testing. If the meter stays still, check **Player library** in Mechanics. An existing save may retain an older DD binding. Avoid combining Mechanics with Unforgiving Devices or another mod replacing the same library on `zadQuest`.

See [CHANGELOG.md](CHANGELOG.md) for the changes and [BUILD.md](BUILD.md) for the source build.

## Credits & AI Disclosure
- **Devious Devices** and **Devious Devices NG** teams.
- **IHateMyKite** and everyone behind **Unforgiving Devices** for design inspiration.
- The **SkyUI**, **SKSE**, **Address Library** (`meh321`), **CommonLibSSE-NG** (`CharmedBaryon` & `alandtse`), **SexLab**, **OSL Aroused**, and **UIExtensions** teams.
- **Fish Audio S2 Pro** / `audio.cpp` and **FaceFXWrapper** (`Nukem9`) for the optional voice pack pipeline.
- **AI disclosure:** Most of the design and planning was brainstormed with **Grok** and **Gemini**, most of the coding was done with **ChatGPT**, and the optional voice pack lines were generated locally with Fish Audio S2 Pro.

## License
Licensed under the **GNU General Public License v3.0** — see [LICENSE](LICENSE) and [THIRD-PARTY.txt](THIRD-PARTY.txt).
