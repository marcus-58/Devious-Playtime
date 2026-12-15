#include "IniConfig.h"
#include "IniFile.h"

#include <mutex>
#include <shared_mutex>
#include <variant>

namespace dpt
{
namespace
{
using Key = std::pair<std::string, std::string>;
using Value = std::variant<float, int, bool>;

Key MakeKey(std::string_view section, std::string_view key)
{
    return {modini::lower(modini::trim(section)), modini::lower(modini::trim(key))};
}

struct Config
{
    std::map<Key, Value> entries;
    std::string status{"Defaults (INI not loaded)"};
};

Config config;
std::shared_mutex configMutex;

template <class T>
T GetIniValue(std::string_view section, std::string_view key, T fallback)
{
    std::shared_lock lock(configMutex);
    const auto it = config.entries.find(MakeKey(section, key));
    if (it != config.entries.end())
        if (const auto *value = std::get_if<T>(&it->second))
            return *value;
    return fallback;
}
} // namespace

bool ReloadIni()
{
    modini::File file("Data/SKSE/Plugins/DeviousPlaytime.ini");
    Config next;
    auto read = [&](const char *section, const char *key, auto fallback, auto min, auto max) {
        next.entries.emplace(MakeKey(section, key), file.number(section, key, fallback, min, max));
    };
    auto readBool = [&](const char *section, const char *key, bool fallback) {
        if (file.loaded())
        {
            if (const auto *raw = file.find(section, key))
            {
                const auto value = modini::lower(*raw);
                if (value == "true" || value == "yes" || value == "on" || value == "1")
                {
                    next.entries.emplace(MakeKey(section, key), true);
                    file.accept();
                    return;
                }
                if (value == "false" || value == "no" || value == "off" || value == "0")
                {
                    next.entries.emplace(MakeKey(section, key), false);
                    file.accept();
                    return;
                }
            }
            modini::File::warnDefault(section, key);
        }
        next.entries.emplace(MakeKey(section, key), fallback);
    };

    read("General", "fDomNearbyDistance", 1500.0f, 0.0f, 20000.0f);
    read("General", "fApproachTouchDistance", 220.0f, 0.0f, 5000.0f);
    read("General", "fApproachMaxDistance", 1200.0f, 0.0f, 20000.0f);
    read("General", "fApproachTimeoutSec", 4.0f, 0.1f, 60.0f);
    read("General", "fDomAbsentEndSessionSec", 180.0f, 1.0f, 3600.0f);
    read("General", "fEdgeTauntCooldownSec", 30.0f, 0.0f, 600.0f);
    read("General", "fResistTauntCooldownSec", 40.0f, 0.0f, 600.0f);

    read("Director", "fFirstBeatDelayMinSec", 10.0f, 0.0f, 300.0f);
    read("Director", "fFirstBeatDelayMaxSec", 14.0f, 0.0f, 300.0f);
    read("Director", "iTravelMinigameChance", 20, 0, 100);
    read("Director", "iTravelVibrateChance", 35, 0, 100);
    read("Director", "iTravelInflateChance", 20, 0, 100);
    read("Director", "fReleaseUrgeBase", 45.0f, 0.0f, 500.0f);
    read("Director", "fReleaseUrgeDenialScale", 35.0f, 0.0f, 500.0f);
    read("Director", "fReleaseMinMeter", 70.0f, 0.0f, 100.0f);
    read("Director", "fReleaseUrgePerBeat", 10.0f, 0.0f, 100.0f);
    read("Director", "fReleaseUrgePerEdge", 14.0f, 0.0f, 100.0f);
    read("Director", "fReleaseUrgePerResist", 3.0f, 0.0f, 100.0f);
    read("Director", "fReleaseUrgePerWin", 25.0f, 0.0f, 100.0f);
    read("Director", "iPhase2ProactiveMinigameChance", 55, 0, 100);
    read("Director", "iPhase2ProactiveMinSteps", 5, 0, 100);
    read("Director", "fPhase2ProactiveMinMeter", 65.0f, 0.0f, 100.0f);
    read("Director", "fMidSessionGearWeight", 0.15f, 0.0f, 10.0f);
    read("Director", "iOpeningGagChanceExposed", 80, 0, 100);
    read("Director", "iOpeningBlindfoldChanceExposed", 50, 0, 100);
    read("Director", "iOpeningGagChanceChastity", 85, 0, 100);
    read("Director", "iOpeningBlindfoldChanceChastity", 60, 0, 100);
    read("Director", "iOpeningHeavyChanceExposed", 100, 0, 100);
    read("Director", "iOpeningMittenChanceExposed", 70, 0, 100);
    read("Director", "iOpeningShackleChanceExposed", 65, 0, 100);
    read("Director", "iOpeningHeavyChanceChastity", 75, 0, 100);
    read("Director", "iOpeningMittenChanceChastity", 55, 0, 100);
    read("Director", "iOpeningShackleChanceChastity", 55, 0, 100);

    read("Minigames", "fPublicTownAmbientStim", 1.1f, 0.0f, 100.0f);
    read("Minigames", "iPublicNpcVibStrength", 5, 1, 5);
    read("Minigames", "iPublicNpcVibDurationSec", 16, 1, 300);
    read("Minigames", "fPublicNpcMeterBurst", 9.0f, 0.0f, 100.0f);
    read("Minigames", "fPublicNpcSensBonus", 0.04f, 0.0f, 1.0f);
    read("Minigames", "fEdgeSurfMinMeter", 65.0f, 0.0f, 99.9f);
    read("Minigames", "fEdgeSurfMaxMeter", 95.0f, 0.0f, 99.9f);
    read("Minigames", "fEdgeSurfTargetResistRatio", 0.72f, 0.0f, 2.0f);
    read("Minigames", "fEdgeSurfLowFailSec", 8.0f, 0.1f, 300.0f);
    read("Minigames", "iRglRoundsMin", 3, 1, 20);
    read("Minigames", "iRglRoundsMax", 4, 1, 20);
    read("Minigames", "fRglPrepDelaySec", 3.5f, 0.0f, 120.0f);
    read("Minigames", "fRglSwitchGraceSec", 3.5f, 0.0f, 120.0f);
    read("Minigames", "fRglRedPhaseMinSec", 14.0f, 0.1f, 300.0f);
    read("Minigames", "fRglRedPhaseMaxSec", 20.0f, 0.1f, 300.0f);
    read("Minigames", "fRglGreenPhaseMinSec", 15.0f, 0.1f, 300.0f);
    read("Minigames", "fRglGreenPhaseMaxSec", 22.0f, 0.1f, 300.0f);
    read("Minigames", "fRglRedFailSec", 5.5f, 0.1f, 120.0f);
    read("Minigames", "fRglGreenPenaltySec", 3.0f, 0.1f, 120.0f);
    read("Minigames", "iRglMaxGreenPenalties", 3, 1, 20);
    read("Minigames", "fRglExternalStim", 2.0f, 0.0f, 100.0f);
    read("Minigames", "iRglSneakPulseChance", 45, 0, 100);
    read("Minigames", "iEscapeVibStrength", 3, 1, 5);
    read("Minigames", "iEscapeVibDurationSec", 25, 1, 300);

    read("Punishments", "fDenialDurationSec", 30.0f, 0.1f, 600.0f);
    read("Punishments", "fDenialFallbackStim", 4.5f, 0.0f, 100.0f);
    read("Punishments", "fOverloadExternalStim", 7.5f, 0.0f, 100.0f);
    read("Punishments", "iOverloadVibStrength", 5, 1, 5);
    read("Punishments", "iOverloadVibDurationSec", 16, 1, 300);
    read("Punishments", "fOverloadSafetyTimeoutSec", 180.0f, 1.0f, 600.0f);
    read("Punishments", "fContraptionVibIntervalSec", 40.0f, 0.1f, 600.0f);

    read("AntiTamper", "fTamperDelayGameMins", 1.0f, 0.0f, 720.0f);
    read("AntiTamper", "fTamperRetrySec", 1.0f, 0.1f, 120.0f);
    read("AntiTamper", "fDisciplinarySpankMeterCap", 92.0f, 0.0f, 99.9f);
    read("AntiTamper", "fDisciplinarySpankBaseDelta", 6.0f, 0.0f, 100.0f);
    read("AntiTamper", "fDisciplinarySpankSensDelta", 0.015f, 0.0f, 1.0f);

    read("Presentation", "fHornyAnimDurationSec", 5.0f, 0.1f, 30.0f);
    read("Presentation", "fRitualSettlePauseSec", 1.6f, 0.0f, 30.0f);
    readBool("Presentation", "bUseDirectActorSpeech", true);
    readBool("Presentation", "bTraceInteractions", false);
    read("Presentation", "fSpeechMinDisplaySec", 3.8f, 0.1f, 60.0f);
    read("Presentation", "fSpeechMaxDisplaySec", 9.0f, 0.1f, 60.0f);

    auto order = [&]<class T>(const char *section, const char *minKey, const char *maxKey, T) {
        const auto min = std::get<T>(next.entries.at(MakeKey(section, minKey)));
        auto &max = std::get<T>(next.entries.at(MakeKey(section, maxKey)));
        if (max < min)
        {
            spdlog::warn("[{}] {}: raised to match {}", section, maxKey, minKey);
            max = min;
        }
    };
    order("General", "fApproachTouchDistance", "fApproachMaxDistance", 0.f);
    order("Director", "fFirstBeatDelayMinSec", "fFirstBeatDelayMaxSec", 0.f);
    order("Minigames", "fEdgeSurfMinMeter", "fEdgeSurfMaxMeter", 0.f);
    order("Minigames", "iRglRoundsMin", "iRglRoundsMax", 0);
    order("Minigames", "fRglRedPhaseMinSec", "fRglRedPhaseMaxSec", 0.f);
    order("Minigames", "fRglGreenPhaseMinSec", "fRglGreenPhaseMaxSec", 0.f);
    order("Presentation", "fSpeechMinDisplaySec", "fSpeechMaxDisplaySec", 0.f);

    next.status = file.status();
    std::unique_lock lock(configMutex);
    std::swap(config, next);
    return file.loaded();
}

std::string GetIniStatus()
{
    std::shared_lock lock(configMutex);
    return config.status;
}

float GetIniFloat(std::string_view section, std::string_view key, float fallback)
{
    return GetIniValue(section, key, fallback);
}

int GetIniInt(std::string_view section, std::string_view key, int fallback)
{
    return GetIniValue(section, key, fallback);
}

bool GetIniBool(std::string_view section, std::string_view key, bool fallback)
{
    return GetIniValue(section, key, fallback);
}
} // namespace dpt
