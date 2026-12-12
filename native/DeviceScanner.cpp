#include "DeviceScanner.h"
#include "DDNG_API.h"
#include "json.hpp"

#include <spdlog/spdlog.h>

namespace dpt
{
    namespace
    {
        using json = nlohmann::json;

        constexpr const char* kConfigDir = "Data/SKSE/Plugins/DeviousPlaytime";
        constexpr const char* kExclusionsPath = "Data/SKSE/Plugins/DeviousPlaytime/device_exclusions.json";
        constexpr const char* kPreferencesPath = "Data/SKSE/Plugins/DeviousPlaytime/device_preferences.json";
        constexpr const char* kDiagnosticLogPath = "Data/SKSE/Plugins/DeviousPlaytime_Scanner.log";

        template <class SlotMask>
        uint32_t SlotMaskBits(SlotMask mask)
        {
            if constexpr (requires { mask.underlying(); }) {
                return mask.underlying();
            } else {
                return static_cast<uint32_t>(mask);
            }
        }

        struct SlotKeywordSpec
        {
            const char* kwName;
            const char* shortName;
        };

        constexpr std::array<SlotKeywordSpec, 20> kSlotSpecs = { {
            { "zad_DeviousBelt", "belt" },
            { "zad_DeviousBra", "bra" },
            { "zad_DeviousCollar", "collar" },
            { "zad_DeviousGag", "gag" },
            { "zad_DeviousBlindfold", "blindfold" },
            { "zad_DeviousHood", "hood" },
            { "zad_DeviousCorset", "corset" },
            { "zad_DeviousHarness", "harness" },
            { "zad_DeviousSuit", "suit" },
            { "zad_DeviousHeavyBondage", "heavy" },
            { "zad_DeviousArmCuffs", "armcuffs" },
            { "zad_DeviousLegCuffs", "legcuffs" },
            { "zad_DeviousBoots", "boots" },
            { "zad_DeviousGloves", "gloves" },
            { "zad_DeviousBondageMittens", "mittens" },
            { "zad_DeviousAnkleShackles", "shackles" },
            { "zad_DeviousPlugVaginal", "plug_vag" },
            { "zad_DeviousPlugAnal", "plug_anal" },
            { "zad_DeviousPiercingsVaginal", "piercing_vag" },
            { "zad_DeviousPiercingsNipple", "piercing_nipple" },
        } };

        constexpr std::array<const char*, 9> kHeavySubKeywords = {
            "zad_DeviousHeavyBondage",
            "zad_DeviousArmbinder",
            "zad_DeviousArmbinderElbow",
            "zad_DeviousStraitJacket",
            "zad_DeviousYoke",
            "zad_DeviousYokeBB",
            "zad_DeviousElbowTie",
            "zad_DeviousCuffsFront",
            "zad_DeviousPetSuit",
        };

        constexpr std::array<const char*, 12> kAllHeavyKeywords = {
            "zad_DeviousHeavyBondage",
            "zad_DeviousArmbinder",
            "zad_DeviousArmbinderElbow",
            "zad_DeviousStraitJacket",
            "zad_DeviousYoke",
            "zad_DeviousYokeBB",
            "zad_DeviousElbowTie",
            "zad_DeviousCuffsFront",
            "zad_DeviousPetSuit",
            "zad_DeviousHobbleSkirt",
            "zad_DeviousBondageMittens",
            "zad_DeviousAnkleShackles",
        };

        bool BothHasKW(const RE::TESObjectARMO* inv, const RE::TESObjectARMO* rend, std::string_view kw)
        {
            return (inv && inv->HasKeywordString(kw)) || (rend && rend->HasKeywordString(kw));
        }

        std::string SafeGetName(const RE::TESForm* f)
        {
            if (!f) return {};
            const char* n = f->GetName();
            return n ? std::string(n) : std::string{};
        }

        std::string SafeGetEdid(const RE::TESForm* f)
        {
            if (!f) return {};
            const char* e = f->GetFormEditorID();
            return e ? std::string(e) : std::string{};
        }

        std::string SafeGetFile(const RE::TESForm* f, bool lastOverride)
        {
            if (!f) return {};
            const RE::TESFile* file = lastOverride ? f->GetDescriptionOwnerFile() : f->GetFile(0);
            if (!file) return {};
            auto fn = file->GetFilename();
            return std::string(fn);
        }

        bool IsGenericDDKey(RE::TESForm* keyForm)
        {
            if (!keyForm) {
                return true;
            }
            auto* key = keyForm->As<RE::TESKey>();
            if (!key) {
                return false;
            }
            uint32_t localId = key->GetLocalFormID();
            if (localId != 0x008A4F && localId != 0x01775F && localId != 0x0409A4) {
                return false;
            }
            std::string modLower = ToLowerAscii(SafeGetFile(key, false));
            return modLower.empty() || modLower.find("devious devices") != std::string::npos;
        }

        bool ModListMatches(std::string_view sourceLower, std::string_view overrideLower, const std::vector<std::string>& modsLower)
        {
            for (const auto& m : modsLower) {
                if (m.empty()) continue;
                if ((!sourceLower.empty() && (sourceLower == m || sourceLower.find(m) != std::string_view::npos)) ||
                    (!overrideLower.empty() && (overrideLower == m || overrideLower.find(m) != std::string_view::npos))) {
                    return true;
                }
            }
            return false;
        }

        PresetRule ParseRuleJson(const json& obj, std::string_view contextLabel, bool& outValid)
        {
            PresetRule rule;
            outValid = true;
            if (!obj.is_object()) {
                return rule;
            }
            if (auto it = obj.find("include_mods"); it != obj.end()) {
                if (it->is_array()) {
                    for (const auto& entry : *it) {
                        if (entry.is_string()) {
                            std::string v = ToLowerAscii(TrimAscii(entry.get<std::string>()));
                            if (!v.empty()) {
                                rule.includeModsLower.push_back(std::move(v));
                            }
                        } else {
                            spdlog::warn("Invalid non-string entry in {}.include_mods; skipping entry", contextLabel);
                        }
                    }
                } else {
                    spdlog::warn("Invalid type for {}.include_mods (expected array); ignoring field", contextLabel);
                }
            }
            if (auto it = obj.find("exclude_mods"); it != obj.end()) {
                if (it->is_array()) {
                    for (const auto& entry : *it) {
                        if (entry.is_string()) {
                            std::string v = ToLowerAscii(TrimAscii(entry.get<std::string>()));
                            if (!v.empty()) {
                                rule.excludeModsLower.push_back(std::move(v));
                            }
                        } else {
                            spdlog::warn("Invalid non-string entry in {}.exclude_mods; skipping entry", contextLabel);
                        }
                    }
                } else {
                    spdlog::warn("Invalid type for {}.exclude_mods (expected array); ignoring field", contextLabel);
                }
            }
            if (auto it = obj.find("match_expr"); it != obj.end()) {
                if (it->is_string()) {
                    std::string expr = TrimAscii(it->get<std::string>());
                    std::string err;
                    if (!ValidateMatchExpr(expr, &err)) {
                        spdlog::error("Invalid {}.match_expr '{}': {}; rejecting rule", contextLabel, expr, err);
                        outValid = false;
                        return rule;
                    }
                    rule.matchExpr = std::move(expr);
                } else {
                    spdlog::error("Invalid type for {}.match_expr (expected string); rejecting rule", contextLabel);
                    outValid = false;
                    return rule;
                }
            }
            if (auto it = obj.find("match_mode"); it != obj.end()) {
                if (it->is_string()) {
                    rule.matchOr = (ToLowerAscii(TrimAscii(it->get<std::string>())) == "or");
                } else {
                    spdlog::warn("Invalid type for {}.match_mode (expected string); using default 'and'", contextLabel);
                }
            }
            return rule;
        }

        const char* CheckDeviceSafetyRejection(
            DeviousDevicesAPI::DeviousDevicesAPI* api,
            RE::TESObjectARMO* inv,
            RE::TESObjectARMO* rend,
            const std::string& srcModLower,
            const std::string& ovModLower,
            const std::string& rendModLower,
            const std::string& nameLower,
            const std::string& edidLower,
            const ExclusionConfig& exclusions,
            RE::TESForm** outKeyForm = nullptr)
        {
            if (BothHasKW(inv, rend, "zad_BlockGeneric") ||
                BothHasKW(inv, rend, "zad_QuestItem") ||
                BothHasKW(inv, rend, "zad_EffectEdgeOnly")) {
                return "BlockGenericOrQuestOrEdgeOnly";
            }
            if (rend && rend->HasKeywordString("zadx_HR_ChainHarnessPart")) {
                return "ChainHarnessPart";
            }
            bool isPlugVag = BothHasKW(inv, rend, "zad_DeviousPlugVaginal");
            bool isPlugAnal = BothHasKW(inv, rend, "zad_DeviousPlugAnal");
            if (isPlugVag && isPlugAnal) {
                return "DualPlugSet";
            }
            if (ModListMatches(srcModLower, ovModLower, exclusions.excludeModsLower) ||
                ModListMatches(rendModLower, {}, exclusions.excludeModsLower)) {
                return "BlacklistedMod";
            }
            RE::TESForm* keyForm = nullptr;
            if (api) {
                keyForm = api->GetPropertyForm(inv, "deviceKey", nullptr, 0);
                if (keyForm && !IsGenericDDKey(keyForm)) {
                    return "NonGenericKey";
                }
                float lockDiff = api->GetPropertyFloat(inv, "LockAccessDifficulty", 0.0f, 0);
                if (!keyForm && lockDiff >= 100.0f) {
                    return "UnremovableLock100";
                }
            }
            if (outKeyForm) {
                *outKeyForm = keyForm;
            }
            if (exclusions.excludeMaleCages && BothHasKW(inv, rend, "zad_DeviousBelt")) {
                if (nameLower.find("cage") != std::string::npos ||
                    edidLower.find("cage") != std::string::npos ||
                    edidLower.find("vivis") != std::string::npos ||
                    nameLower.find("cock") != std::string::npos ||
                    edidLower.find("cock") != std::string::npos) {
                    return "MaleCage";
                }
            }
            MatchTarget mt{ nameLower, edidLower, srcModLower, ovModLower };
            for (const auto& pat : exclusions.excludePatterns) {
                if (EvaluateMatchExpr(pat, mt)) {
                    return "ExcludedPattern";
                }
            }
            return nullptr;
        }

        json BuildDefaultExclusionsJson()
        {
            return json{
                { "version", 1 },
                { "exclude_male_cages", true },
                { "exclude_mods", json::array({
                    "DeviousFollowers.esp",
                    "TheTrappingsOfFate.esp",
                    "DeviouslyAccessible.esp",
                    "Devious Curses.esp",
                    "Devious Curses UD.esp",
                    "SubmissiveLola.esp"
                }) },
                { "exclude_patterns", json::array({
                    "FrayEQ",
                    "DCurses_",
                    "UD_Abadon",
                    "UD_ArmorSet"
                }) }
            };
        }

        json BuildDefaultPreferencesJson()
        {
            return json{
                { "version", 1 },
                { "presets", json::array({
                    {
                        { "id", "none" },
                        { "label", "None (All Scanned)" },
                        { "auto_theme", false },
                        { "fallback_to_any", true }
                    },
                    {
                        { "id", "ebonite_black" },
                        { "label", "Black Ebonite / Latex" },
                        { "auto_theme", true },
                        { "match_expr", "(ebonite | latex | rubber) & black" },
                        { "fallback_to_any", true }
                    },
                    {
                        { "id", "ebonite_red" },
                        { "label", "Red Ebonite / Latex" },
                        { "auto_theme", true },
                        { "match_expr", "(ebonite | latex | rubber) & red" },
                        { "fallback_to_any", true }
                    },
                    {
                        { "id", "ebonite_white" },
                        { "label", "White Ebonite / Latex" },
                        { "auto_theme", true },
                        { "match_expr", "(ebonite | latex | rubber) & white" },
                        { "fallback_to_any", true }
                    },
                    {
                        { "id", "leather_black" },
                        { "label", "Black Leather" },
                        { "auto_theme", true },
                        { "match_expr", "leather & black" },
                        { "fallback_to_any", true }
                    },
                    {
                        { "id", "leather_red" },
                        { "label", "Red Leather" },
                        { "auto_theme", true },
                        { "match_expr", "leather & red" },
                        { "fallback_to_any", true }
                    },
                    {
                        { "id", "leather_white" },
                        { "label", "White Leather" },
                        { "auto_theme", true },
                        { "match_expr", "leather & white" },
                        { "fallback_to_any", true }
                    },
                    {
                        { "id", "metal_iron" },
                        { "label", "Metal & Iron" },
                        { "auto_theme", true },
                        { "match_expr", "metal | iron | steel | padded | chain | dwemer | dwarven" },
                        { "fallback_to_any", true }
                    },
                    {
                        { "id", "rope" },
                        { "label", "Rope" },
                        { "auto_theme", true },
                        { "match_expr", "rope | hemp" },
                        { "fallback_to_any", true }
                    }
                }) }
            };
        }

        struct WornSnapshot
        {
            uint32_t ddSlotMask = 0;
            bool hasHeavy = false;
            bool hasBelt = false;
            bool permitVaginal = false;
            bool permitAnal = false;
            bool hasBra = false;
            bool braNoBlockPiercings = false;
            bool hasLockpick = false;
            std::unordered_set<RE::BGSKeyword*> wornSlotKws;
        };

        WornSnapshot CaptureWornSnapshot(
            RE::Actor* target,
            const std::unordered_map<std::string, RE::BGSKeyword*>& nameToKw,
            bool checkLockpick)
        {
            WornSnapshot snap;
            if (!target) {
                return snap;
            }
            std::unordered_set<RE::TESObjectARMO*> seen;
            for (uint32_t bit = 0; bit < 32; ++bit) {
                auto slot = static_cast<RE::BGSBipedObjectForm::BipedObjectSlot>(1u << bit);
                auto* worn = target->GetWornArmor(slot);
                if (!worn || !seen.insert(worn).second) {
                    continue;
                }
                if (worn->HasKeywordString("zad_Lockable") || worn->HasKeywordString("zad_InventoryDevice")) {
                    snap.ddSlotMask |= SlotMaskBits(worn->GetSlotMask());
                }
                if (worn->HasKeywordString("zad_DeviousHeavyBondage")) snap.hasHeavy = true;
                if (worn->HasKeywordString("zad_DeviousBelt")) snap.hasBelt = true;
                if (worn->HasKeywordString("zad_PermitVaginal")) snap.permitVaginal = true;
                if (worn->HasKeywordString("zad_PermitAnal")) snap.permitAnal = true;
                if (worn->HasKeywordString("zad_DeviousBra")) snap.hasBra = true;
                if (worn->HasKeywordString("zad_BraNoBlockPiercings")) snap.braNoBlockPiercings = true;

                for (const auto& [kwName, kwPtr] : nameToKw) {
                    if (kwPtr && worn->HasKeyword(kwPtr)) {
                        snap.wornSlotKws.insert(kwPtr);
                    }
                }
            }

            if (checkLockpick) {
                auto counts = target->GetInventoryCounts([](RE::TESBoundObject& obj) {
                    return obj.GetFormID() == 0x0000000A;
                });
                for (const auto& [obj, cnt] : counts) {
                    if (cnt > 0) {
                        snap.hasLockpick = true;
                        break;
                    }
                }
                // Also inspect DD's persistent TheSafe (0x031C7C in Devious Devices - Integration.esm)
                // which temporarily holds confiscated player lockpicks while Heavy Bondage / Mittens are worn.
                if (!snap.hasLockpick && target->IsPlayerRef()) {
                    if (auto* handler = RE::TESDataHandler::GetSingleton()) {
                        if (auto* ddSafe = handler->LookupForm<RE::TESObjectREFR>(0x031C7C, "Devious Devices - Integration.esm")) {
                            auto safeCounts = ddSafe->GetInventoryCounts([](RE::TESBoundObject& obj) {
                                return obj.GetFormID() == 0x0000000A;
                            });
                            for (const auto& [obj, cnt] : safeCounts) {
                                if (cnt > 0) {
                                    snap.hasLockpick = true;
                                    break;
                                }
                            }
                        }
                    }
                }
            }
            return snap;
        }
    }

    DeviceScanner& DeviceScanner::Get()
    {
        static DeviceScanner instance;
        return instance;
    }

    DeviceScanner::DeviceScanner()
        : _rng(std::random_device{}())
    {
    }

    void DeviceScanner::EnsureDefaultConfigs() const
    {
        std::error_code ec;
        std::filesystem::create_directories(kConfigDir, ec);

        if (!std::filesystem::exists(kExclusionsPath, ec)) {
            std::ofstream out(kExclusionsPath, std::ios::binary | std::ios::trunc);
            if (out) {
                out << BuildDefaultExclusionsJson().dump(2) << "\n";
                spdlog::info("Created default exclusions file: {}", kExclusionsPath);
            }
        }
        if (!std::filesystem::exists(kPreferencesPath, ec)) {
            std::ofstream out(kPreferencesPath, std::ios::binary | std::ios::trunc);
            if (out) {
                out << BuildDefaultPreferencesJson().dump(2) << "\n";
                spdlog::info("Created default preferences file: {}", kPreferencesPath);
            }
        }
    }

    void DeviceScanner::OnDataLoaded()
    {
        std::lock_guard g(_mutex);
        EnsureDefaultConfigs();
        _apiLoaded = DeviousDevicesAPI::LoadAPI();
        if (!_apiLoaded) {
            spdlog::warn("DeviousDevices.dll API v2 not available; native DD scanner inactive (Papyrus fallback will run).");
            return;
        }
        ResolveKeywordsLocked();
        LoadExclusionsLocked();
        LoadPreferencesLocked();
        ScanAllDevicesLocked();
    }

    int DeviceScanner::ReloadAndRescan()
    {
        std::lock_guard g(_mutex);
        EnsureDefaultConfigs();
        if (!_apiLoaded) {
            _apiLoaded = DeviousDevicesAPI::LoadAPI();
        }
        if (!_apiLoaded) {
            return 0;
        }
        ResolveKeywordsLocked();
        LoadExclusionsLocked();
        LoadPreferencesLocked();
        ScanAllDevicesLocked();
        return static_cast<int>(_devices.size());
    }

    bool DeviceScanner::IsAvailable() const
    {
        std::lock_guard g(_mutex);
        return _apiLoaded && _scannedOnce;
    }

    int DeviceScanner::GetTotalScannedCount() const
    {
        std::lock_guard g(_mutex);
        return static_cast<int>(_devices.size());
    }

    int DeviceScanner::GetPresetMatchCount(std::string_view presetId) const
    {
        std::lock_guard g(_mutex);
        const DevicePreset* preset = FindPresetLocked(presetId);
        if (!preset) {
            return 0;
        }
        int matched = 0;
        for (const auto& dev : _devices) {
            std::string shortName;
            if (dev.primarySlotKw) {
                auto it = _kwToShortName.find(dev.primarySlotKw);
                if (it != _kwToShortName.end()) {
                    shortName = it->second;
                }
            }
            if (MatchesPresetForSlotLocked(dev, *preset, shortName)) {
                ++matched;
            }
        }
        return matched;
    }

    std::vector<std::string> DeviceScanner::GetPresetIds() const
    {
        std::lock_guard g(_mutex);
        std::vector<std::string> out;
        out.reserve(_presets.size());
        for (const auto& p : _presets) {
            out.push_back(p.id);
        }
        return out;
    }

    std::vector<std::string> DeviceScanner::GetPresetLabels() const
    {
        std::lock_guard g(_mutex);
        std::vector<std::string> out;
        out.reserve(_presets.size());
        for (const auto& p : _presets) {
            out.push_back(p.label);
        }
        return out;
    }

    std::string DeviceScanner::PickRandomAutoThemePreset()
    {
        std::lock_guard g(_mutex);
        std::vector<std::string> candidates;
        for (const auto& p : _presets) {
            if (!p.autoTheme || p.id == "none") {
                continue;
            }
            bool anyMatch = false;
            for (const auto& dev : _devices) {
                if (MatchesRuleLocked(dev, p.mainRule)) {
                    anyMatch = true;
                    break;
                }
            }
            if (anyMatch) {
                candidates.push_back(p.id);
            }
        }
        if (candidates.empty()) {
            return "none";
        }
        std::uniform_int_distribution<size_t> dist(0, candidates.size() - 1);
        return candidates[dist(_rng)];
    }

    void DeviceScanner::ResolveKeywordsLocked()
    {
        _kwToShortName.clear();
        _nameToKw.clear();

        auto* handler = RE::TESDataHandler::GetSingleton();
        if (!handler) {
            return;
        }

        std::unordered_map<std::string, std::string> wanted;
        for (const auto& spec : kSlotSpecs) {
            wanted.emplace(spec.kwName, spec.shortName);
        }

        for (auto* kw : handler->GetFormArray<RE::BGSKeyword>()) {
            if (!kw) continue;
            const char* edid = kw->GetFormEditorID();
            if (!edid || !edid[0]) continue;
            auto it = wanted.find(edid);
            if (it != wanted.end()) {
                _nameToKw[it->first] = kw;
                _kwToShortName[kw] = it->second;
            }
        }
    }

    void DeviceScanner::LoadExclusionsLocked()
    {
        _exclusions = ExclusionConfig{};
        json j;
        try {
            std::ifstream in(kExclusionsPath, std::ios::binary);
            if (in) {
                in >> j;
            } else {
                j = BuildDefaultExclusionsJson();
            }
        } catch (const std::exception& ex) {
            spdlog::error("Failed to parse {}: {} (using defaults)", kExclusionsPath, ex.what());
            j = BuildDefaultExclusionsJson();
        }

        ExclusionConfig nextExclusions;
        try {
            if (j.is_object()) {
                if (auto it = j.find("exclude_male_cages"); it != j.end()) {
                    if (it->is_boolean()) {
                        nextExclusions.excludeMaleCages = it->get<bool>();
                    } else {
                        spdlog::warn("Invalid type for {}.exclude_male_cages (expected boolean); using default true", kExclusionsPath);
                    }
                }
                if (auto it = j.find("exclude_mods"); it != j.end()) {
                    if (it->is_array()) {
                        for (const auto& entry : *it) {
                            if (entry.is_string()) {
                                std::string v = ToLowerAscii(TrimAscii(entry.get<std::string>()));
                                if (!v.empty()) {
                                    nextExclusions.excludeModsLower.push_back(std::move(v));
                                }
                            } else {
                                spdlog::warn("Invalid non-string entry in {}.exclude_mods; skipping", kExclusionsPath);
                            }
                        }
                    } else {
                        spdlog::warn("Invalid type for {}.exclude_mods (expected array); ignoring", kExclusionsPath);
                    }
                }
                if (auto it = j.find("exclude_patterns"); it != j.end()) {
                    if (it->is_array()) {
                        for (size_t idx = 0; idx < it->size(); ++idx) {
                            const auto& entry = (*it)[idx];
                            if (entry.is_string()) {
                                std::string v = TrimAscii(entry.get<std::string>());
                                if (!v.empty()) {
                                    std::string err;
                                    if (!ValidateMatchExpr(v, &err)) {
                                        spdlog::error("Invalid {} exclude_patterns[{}] '{}': {}; skipping rule", kExclusionsPath, idx, v, err);
                                    } else {
                                        nextExclusions.excludePatterns.push_back(std::move(v));
                                    }
                                }
                            } else {
                                spdlog::warn("Invalid non-string entry in {}.exclude_patterns[{}]; skipping", kExclusionsPath, idx);
                            }
                        }
                    } else {
                        spdlog::warn("Invalid type for {}.exclude_patterns (expected array); ignoring", kExclusionsPath);
                    }
                }
            } else {
                spdlog::error("Root of {} is not a JSON object; using defaults", kExclusionsPath);
            }
        } catch (const std::exception& ex) {
            spdlog::error("Unexpected error loading {}: {} (keeping partial/default exclusions)", kExclusionsPath, ex.what());
        }
        _exclusions = std::move(nextExclusions);
    }

    void DeviceScanner::LoadPreferencesLocked()
    {
        json j;
        try {
            std::ifstream in(kPreferencesPath, std::ios::binary);
            if (in) {
                in >> j;
            } else {
                j = BuildDefaultPreferencesJson();
            }
        } catch (const std::exception& ex) {
            spdlog::error("Failed to parse {}: {} (using defaults)", kPreferencesPath, ex.what());
            j = BuildDefaultPreferencesJson();
        }

        std::vector<DevicePreset> nextPresets;
        std::unordered_set<std::string> seenIds;
        try {
            if (j.is_object()) {
                if (auto it = j.find("presets"); it != j.end() && it->is_array()) {
                    for (size_t idx = 0; idx < it->size(); ++idx) {
                        const auto& item = (*it)[idx];
                        if (!item.is_object()) {
                            spdlog::warn("Skipping non-object preset at presets[{}]", idx);
                            continue;
                        }
                        auto itId = item.find("id");
                        auto itLabel = item.find("label");
                        if (itId == item.end() || !itId->is_string()) {
                            spdlog::error("Preset presets[{}] has missing or non-string 'id'; skipping", idx);
                            continue;
                        }
                        if (itLabel == item.end() || !itLabel->is_string()) {
                            spdlog::error("Preset presets[{}] has missing or non-string 'label'; skipping", idx);
                            continue;
                        }
                        std::string id = ToLowerAscii(TrimAscii(itId->get<std::string>()));
                        std::string label = TrimAscii(itLabel->get<std::string>());
                        if (id.empty() || label.empty() || !seenIds.insert(id).second) {
                            spdlog::warn("Preset presets[{}] ('{}') is empty or duplicate; skipping", idx, id);
                            continue;
                        }

                        DevicePreset p;
                        p.id = id;
                        p.label = label;

                        if (auto itAuto = item.find("auto_theme"); itAuto != item.end()) {
                            if (!itAuto->is_boolean()) {
                                spdlog::error("Preset '{}' has non-boolean 'auto_theme'; skipping preset", id);
                                seenIds.erase(id);
                                continue;
                            }
                            p.autoTheme = itAuto->get<bool>();
                        }
                        if (auto itFb = item.find("fallback_to_any"); itFb != item.end()) {
                            if (!itFb->is_boolean()) {
                                spdlog::error("Preset '{}' has non-boolean 'fallback_to_any'; skipping preset", id);
                                seenIds.erase(id);
                                continue;
                            }
                            p.fallbackToAny = itFb->get<bool>();
                        }

                        bool mainRuleOk = true;
                        p.mainRule = ParseRuleJson(item, std::string("preset '") + id + "'", mainRuleOk);
                        if (!mainRuleOk) {
                            seenIds.erase(id);
                            continue;
                        }

                        if (auto ov = item.find("slot_overrides"); ov != item.end()) {
                            if (ov->is_object()) {
                                for (auto oit = ov->begin(); oit != ov->end(); ++oit) {
                                    std::string slotKey = ToLowerAscii(TrimAscii(oit.key()));
                                    if (!slotKey.empty() && oit.value().is_object()) {
                                        bool ovOk = true;
                                        PresetRule ovRule = ParseRuleJson(
                                            oit.value(),
                                            std::string("preset '") + id + "'.slot_overrides." + slotKey,
                                            ovOk);
                                        if (ovOk) {
                                            p.slotOverrides.emplace(std::move(slotKey), std::move(ovRule));
                                        }
                                    } else {
                                        spdlog::warn("Preset '{}' has invalid slot_overrides entry '{}'; skipping override", id, oit.key());
                                    }
                                }
                            } else {
                                spdlog::warn("Preset '{}' has non-object 'slot_overrides'; ignoring overrides", id);
                            }
                        }
                        nextPresets.push_back(std::move(p));
                    }
                }
            } else {
                spdlog::error("Root of {} is not a JSON object; using fallback 'none' preset", kPreferencesPath);
            }
        } catch (const std::exception& ex) {
            spdlog::error("Unexpected error loading {}: {} (preserving valid parsed presets)", kPreferencesPath, ex.what());
        }

        // Always guarantee a "none" preset exists at index 0 if omitted
        if (!seenIds.contains("none")) {
            DevicePreset nonePreset;
            nonePreset.id = "none";
            nonePreset.label = "None (All Scanned)";
            nonePreset.autoTheme = false;
            nonePreset.fallbackToAny = true;
            nextPresets.insert(nextPresets.begin(), std::move(nonePreset));
        }
        _presets = std::move(nextPresets);
    }

    void DeviceScanner::ScanAllDevicesLocked()
    {
        auto t0 = std::chrono::steady_clock::now();
        _devices.clear();
        _slotBuckets.clear();
        _invToIndex.clear();

        auto* api = DeviousDevicesAPI::g_API;
        auto* handler = RE::TESDataHandler::GetSingleton();
        if (!api || !handler) {
            return;
        }

        const auto& armors = handler->GetFormArray<RE::TESObjectARMO>();
        std::map<std::string, std::pair<size_t, size_t>> modStats; // mod -> (accepted, skipped)
        std::map<std::string, size_t> skipStats;

        RE::BGSKeyword* kwHeavyMain = nullptr;
        if (auto it = _nameToKw.find("zad_DeviousHeavyBondage"); it != _nameToKw.end()) {
            kwHeavyMain = it->second;
        }
        RE::BGSKeyword* kwShackles = nullptr;
        if (auto it = _nameToKw.find("zad_DeviousAnkleShackles"); it != _nameToKw.end()) {
            kwShackles = it->second;
        }
        RE::BGSKeyword* kwMittens = nullptr;
        if (auto it = _nameToKw.find("zad_DeviousBondageMittens"); it != _nameToKw.end()) {
            kwMittens = it->second;
        }
        RE::BGSKeyword* kwSuit = nullptr;
        if (auto it = _nameToKw.find("zad_DeviousSuit"); it != _nameToKw.end()) {
            kwSuit = it->second;
        }

        for (auto* inv : armors) {
            if (!inv || !inv->HasKeywordString("zad_InventoryDevice")) {
                continue;
            }

            std::string srcMod = SafeGetFile(inv, false);
            if (srcMod.empty()) srcMod = "<Dynamic>";
            std::string srcModLower = ToLowerAscii(srcMod);
            std::string ovModLower = ToLowerAscii(SafeGetFile(inv, true));

            auto* rend = api->GetDeviceRender(inv);
            if (!rend) {
                ++modStats[srcMod].second;
                ++skipStats["NoRenderDevice"];
                continue;
            }
            std::string rendModLower = ToLowerAscii(SafeGetFile(rend, false));
            std::string nameLower = ToLowerAscii(SafeGetName(inv));
            std::string edidLower = ToLowerAscii(SafeGetEdid(inv));
            if (edidLower.empty()) {
                edidLower = ToLowerAscii(SafeGetEdid(rend));
            }

            bool isPlugVag = BothHasKW(inv, rend, "zad_DeviousPlugVaginal");
            bool isPlugAnal = BothHasKW(inv, rend, "zad_DeviousPlugAnal");
            RE::TESForm* keyForm = nullptr;
            if (const char* rejectReason = CheckDeviceSafetyRejection(
                    api, inv, rend, srcModLower, ovModLower, rendModLower, nameLower, edidLower, _exclusions, &keyForm)) {
                ++modStats[srcMod].second;
                ++skipStats[rejectReason];
                continue;
            }

            ScannedDevice dev;
            dev.inv = inv;
            dev.rend = rend;
            dev.renderSlotMask = SlotMaskBits(rend->GetSlotMask());
            dev.nameLower = std::move(nameLower);
            dev.edidLower = std::move(edidLower);
            dev.sourceModExact = srcMod;
            dev.sourceModLower = std::move(srcModLower);
            dev.overrideModLower = std::move(ovModLower);

            dev.isChastity = BothHasKW(inv, rend, "zad_DeviousBelt") || BothHasKW(inv, rend, "zad_DeviousBra");
            dev.isSensory = BothHasKW(inv, rend, "zad_DeviousGag") || BothHasKW(inv, rend, "zad_DeviousBlindfold") || BothHasKW(inv, rend, "zad_DeviousHood");
            for (const char* hkw : kAllHeavyKeywords) {
                if (BothHasKW(inv, rend, hkw)) {
                    dev.isHeavy = true;
                    break;
                }
            }
            dev.isPlugVag = isPlugVag;
            dev.isPlugAnal = isPlugAnal;
            dev.permitOral = BothHasKW(inv, rend, "zad_PermitOral");
            dev.permitVaginal = BothHasKW(inv, rend, "zad_PermitVaginal");
            dev.permitAnal = BothHasKW(inv, rend, "zad_PermitAnal");

            dev.hasKey = (keyForm != nullptr);
            dev.disableLockManip = api->GetPropertyBool(inv, "DisableLockManipulation", false, 0);
            dev.allowLockPick = api->GetPropertyBool(inv, "AllowLockPick", true, 0);
            dev.baseEscapeChance = api->GetPropertyFloat(inv, "BaseEscapeChance", 0.0f, 0);
            dev.lockPickEscapeChance = api->GetPropertyFloat(inv, "LockPickEscapeChance", 0.0f, 0);
            dev.cutEscapeChance = api->GetPropertyFloat(inv, "CutDeviceEscapeChance", 0.0f, 0);

            RE::TESForm* primForm = api->GetPropertyForm(inv, "zad_DeviousDevice", nullptr, 0);
            dev.primarySlotKw = primForm ? primForm->As<RE::BGSKeyword>() : nullptr;

            for (const auto& [kwName, kwPtr] : _nameToKw) {
                if (kwPtr && (inv->HasKeyword(kwPtr) || rend->HasKeyword(kwPtr))) {
                    dev.slotKeywords.insert(kwPtr);
                }
            }
            if (dev.primarySlotKw) {
                dev.slotKeywords.insert(dev.primarySlotKw);
            } else if (!dev.slotKeywords.empty()) {
                dev.primarySlotKw = *dev.slotKeywords.begin();
            }

            if (!dev.primarySlotKw) {
                ++modStats[srcMod].second;
                ++skipStats["NoSlotKeyword"];
                continue;
            }

            size_t idx = _devices.size();
            _invToIndex[inv] = idx;
            _devices.push_back(std::move(dev));
            const auto& stored = _devices[idx];

            // Primary slot bucket
            auto addBucket = [&](RE::BGSKeyword* bkw) {
                if (!bkw) return;
                auto& vec = _slotBuckets[bkw];
                if (vec.empty() || vec.back() != idx) {
                    vec.push_back(idx);
                }
            };

            addBucket(stored.primarySlotKw);

            // Also bucket heavy arm/upper-body restraints under zad_DeviousHeavyBondage
            // (excluding pure Suits/Mittens/Shackles whose primary slot is separate)
            if (kwHeavyMain && stored.primarySlotKw != kwSuit && stored.primarySlotKw != kwMittens && stored.primarySlotKw != kwShackles) {
                for (const char* hsub : kHeavySubKeywords) {
                    if (BothHasKW(stored.inv, stored.rend, hsub)) {
                        addBucket(kwHeavyMain);
                        break;
                    }
                }
            }
            if (kwShackles && stored.slotKeywords.contains(kwShackles)) {
                addBucket(kwShackles);
            }
            if (kwMittens && stored.slotKeywords.contains(kwMittens)) {
                addBucket(kwMittens);
            }

            ++modStats[srcMod].first;
        }

        _scannedOnce = true;
        double elapsedMs = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count();
        spdlog::info("DeviousPlaytime scanner indexed {} DD devices across {} plugins in {:.2f} ms.",
                     _devices.size(), modStats.size(), elapsedMs);
        WriteDiagnosticLogLocked(elapsedMs, armors.size(), modStats, skipStats);
    }

    void DeviceScanner::WriteDiagnosticLogLocked(
        double elapsedMs,
        size_t totalArmors,
        const std::map<std::string, std::pair<size_t, size_t>>& modStats,
        const std::map<std::string, size_t>& skipStats) const
    {
        std::ofstream out(kDiagnosticLogPath, std::ios::binary | std::ios::trunc);
        if (!out) {
            return;
        }

        out << "=== Devious Playtime Native DD Scanner Report ===\n";
        out << "Total ARMO forms scanned : " << totalArmors << "\n";
        out << "Accepted DD devices      : " << _devices.size() << "\n";
        out << "Scan time                : " << elapsedMs << " ms\n\n";

        out << "[Skipped Breakdown]\n";
        for (const auto& [reason, count] : skipStats) {
            out << "  " << reason << " : " << count << "\n";
        }
        out << "\n";

        // Sort mods by accepted count descending
        std::vector<std::tuple<size_t, size_t, std::string>> sortedMods;
        sortedMods.reserve(modStats.size());
        for (const auto& [mod, pair] : modStats) {
            sortedMods.emplace_back(pair.first, pair.second, mod);
        }
        std::sort(sortedMods.begin(), sortedMods.end(), [](const auto& a, const auto& b) {
            if (std::get<0>(a) != std::get<0>(b)) return std::get<0>(a) > std::get<0>(b);
            return std::get<2>(a) < std::get<2>(b);
        });

        out << "[Mod Summary] (copy exact plugin filenames into device_preferences.json or device_exclusions.json)\n";
        for (const auto& [acc, skp, mod] : sortedMods) {
            out << "  " << mod << " : " << acc << " accepted (" << skp << " skipped)\n";
        }
        out << "\n";

        out << "[Slot Bucket Summary]\n";
        for (const auto& spec : kSlotSpecs) {
            auto itKw = _nameToKw.find(spec.kwName);
            size_t cnt = 0;
            if (itKw != _nameToKw.end()) {
                auto itB = _slotBuckets.find(itKw->second);
                if (itB != _slotBuckets.end()) {
                    cnt = itB->second.size();
                }
            }
            out << "  " << spec.shortName << " (" << spec.kwName << ") : " << cnt << "\n";
        }
        out << "\n";

        out << "[Preset Summary]\n";
        for (const auto& p : _presets) {
            size_t hits = 0;
            for (const auto& dev : _devices) {
                std::string shortName;
                if (dev.primarySlotKw) {
                    auto itS = _kwToShortName.find(dev.primarySlotKw);
                    if (itS != _kwToShortName.end()) shortName = itS->second;
                }
                if (MatchesPresetForSlotLocked(dev, p, shortName)) {
                    ++hits;
                }
            }
            out << "  " << p.id << " (\"" << p.label << "\", auto_theme=" << (p.autoTheme ? "true" : "false")
                << ", fallback=" << (p.fallbackToAny ? "true" : "false") << ") : " << hits << " matched\n";
        }
    }

    const DevicePreset* DeviceScanner::FindPresetLocked(std::string_view presetId) const
    {
        std::string key = ToLowerAscii(TrimAscii(presetId));
        for (const auto& p : _presets) {
            if (p.id == key) {
                return &p;
            }
        }
        return _presets.empty() ? nullptr : &_presets.front();
    }

    bool DeviceScanner::MatchesRuleLocked(const ScannedDevice& dev, const PresetRule& rule) const
    {
        if (!rule.excludeModsLower.empty() &&
            ModListMatches(dev.sourceModLower, dev.overrideModLower, rule.excludeModsLower)) {
            return false;
        }
        const bool hasInc = !rule.includeModsLower.empty();
        const bool hasExpr = !rule.matchExpr.empty();
        if (!hasInc && !hasExpr) {
            return true;
        }
        bool modOk = hasInc && ModListMatches(dev.sourceModLower, dev.overrideModLower, rule.includeModsLower);
        bool exprOk = hasExpr && EvaluateMatchExpr(rule.matchExpr, dev.AsMatchTarget());
        if (hasInc && hasExpr) {
            return rule.matchOr ? (modOk || exprOk) : (modOk && exprOk);
        }
        return hasInc ? modOk : exprOk;
    }

    bool DeviceScanner::MatchesPresetForSlotLocked(
        const ScannedDevice& dev,
        const DevicePreset& preset,
        const std::string& slotShort) const
    {
        if (!slotShort.empty()) {
            auto it = preset.slotOverrides.find(slotShort);
            if (it != preset.slotOverrides.end() && MatchesRuleLocked(dev, it->second)) {
                return true;
            }
        }
        return MatchesRuleLocked(dev, preset.mainRule);
    }

    bool DeviceScanner::MatchesExtraTagLocked(const ScannedDevice& dev, std::string_view extraLower) const
    {
        if (extraLower.empty()) {
            return true;
        }
        if (extraLower == "full") {
            return !dev.permitVaginal && !dev.permitAnal &&
                   dev.nameLower.find("open") == std::string::npos;
        }
        if (extraLower == "ring") {
            return dev.permitOral ||
                   dev.nameLower.find("ring") != std::string::npos ||
                   dev.edidLower.find("ring") != std::string::npos;
        }
        return dev.nameLower.find(extraLower) != std::string::npos ||
               dev.edidLower.find(extraLower) != std::string::npos;
    }

    bool DeviceScanner::DoesDeviceMatchPreset(RE::TESObjectARMO* invDevice, std::string_view presetId) const
    {
        std::lock_guard g(_mutex);
        if (!invDevice) {
            return false;
        }
        const DevicePreset* preset = FindPresetLocked(presetId);
        if (!preset || preset->id == "none") {
            return true;
        }
        auto it = _invToIndex.find(invDevice);
        if (it != _invToIndex.end()) {
            const auto& dev = _devices[it->second];
            std::string shortName;
            if (dev.primarySlotKw) {
                auto itS = _kwToShortName.find(dev.primarySlotKw);
                if (itS != _kwToShortName.end()) shortName = itS->second;
            }
            return MatchesPresetForSlotLocked(dev, *preset, shortName);
        }

        // Unscanned custom item (e.g. from follower inventory): evaluate ad-hoc
        ScannedDevice temp;
        temp.nameLower = ToLowerAscii(SafeGetName(invDevice));
        temp.edidLower = ToLowerAscii(SafeGetEdid(invDevice));
        temp.sourceModLower = ToLowerAscii(SafeGetFile(invDevice, false));
        temp.overrideModLower = ToLowerAscii(SafeGetFile(invDevice, true));
        return MatchesRuleLocked(temp, preset->mainRule);
    }

    bool DeviceScanner::IsDeviceExcluded(RE::TESObjectARMO* invDevice) const
    {
        std::lock_guard g(_mutex);
        if (!invDevice) {
            return true;
        }
        if (_invToIndex.find(invDevice) != _invToIndex.end()) {
            return false;
        }
        auto* api = _apiLoaded ? DeviousDevicesAPI::g_API : nullptr;
        RE::TESObjectARMO* rend = api ? api->GetDeviceRender(invDevice) : nullptr;
        std::string srcModLower = ToLowerAscii(SafeGetFile(invDevice, false));
        std::string ovModLower = ToLowerAscii(SafeGetFile(invDevice, true));
        std::string rendModLower = rend ? ToLowerAscii(SafeGetFile(rend, false)) : std::string{};
        std::string nameLower = ToLowerAscii(SafeGetName(invDevice));
        std::string edidLower = ToLowerAscii(SafeGetEdid(invDevice));
        if (edidLower.empty() && rend) {
            edidLower = ToLowerAscii(SafeGetEdid(rend));
        }
        return CheckDeviceSafetyRejection(
            api, invDevice, rend, srcModLower, ovModLower, rendModLower, nameLower, edidLower, _exclusions) != nullptr;
    }

    RE::TESObjectARMO* DeviceScanner::PickScannedDevice(
        RE::Actor* target,
        RE::BGSKeyword* slotKw,
        std::string_view presetId,
        std::string_view extraTag,
        bool allowChastity,
        bool allowHeavy,
        bool allowSensory,
        bool requireEscapable)
    {
        std::lock_guard g(_mutex);
        if (!_apiLoaded || !_scannedOnce || !target || !slotKw) {
            return nullptr;
        }

        auto bucketIt = _slotBuckets.find(slotKw);
        if (bucketIt == _slotBuckets.end() || bucketIt->second.empty()) {
            return nullptr;
        }

        const auto worn = CaptureWornSnapshot(target, _nameToKw, requireEscapable);
        if (worn.wornSlotKws.contains(slotKw)) {
            return nullptr;
        }

        const DevicePreset* preset = FindPresetLocked(presetId);
        const bool isNonePreset = (!preset || preset->id == "none");
        const std::string extraLower = ToLowerAscii(TrimAscii(extraTag));

        std::string slotShort;
        if (auto itS = _kwToShortName.find(slotKw); itS != _kwToShortName.end()) {
            slotShort = itS->second;
        }
        const PresetRule* slotOverrideRule = nullptr;
        if (preset && !slotShort.empty()) {
            if (auto itO = preset->slotOverrides.find(slotShort); itO != preset->slotOverrides.end()) {
                slotOverrideRule = &itO->second;
            }
        }

        auto isCompliant = [&](const ScannedDevice& dev) -> bool {
            if (!allowChastity && dev.isChastity) return false;
            if (!allowHeavy && dev.isHeavy) return false;
            if (!allowSensory && dev.isSensory) return false;

            // Keyword overlap against currently worn DD items
            for (auto* dkw : dev.slotKeywords) {
                if (worn.wornSlotKws.contains(dkw)) {
                    return false;
                }
            }
            // Exact rendered biped slot-mask overlap check (e.g. Corset vs Harness Slot 58)
            if (dev.renderSlotMask != 0 && (dev.renderSlotMask & worn.ddSlotMask) != 0) {
                return false;
            }

            if (requireEscapable) {
                bool handsBound = worn.hasHeavy && !dev.isHeavy;
                bool directPlugOk = false;
                if ((dev.isPlugVag || dev.isPlugAnal) && !dev.hasKey && !handsBound) {
                    bool blocked = false;
                    if (worn.hasBelt) {
                        blocked = dev.isPlugAnal ? !worn.permitAnal : !worn.permitVaginal;
                    }
                    directPlugOk = !blocked;
                }
                bool struggleOk = (!handsBound && dev.baseEscapeChance > 0.0f);
                bool pickOk = (!handsBound && !dev.disableLockManip && dev.allowLockPick && dev.lockPickEscapeChance > 0.0f && worn.hasLockpick);
                bool cutOk = (!handsBound && dev.cutEscapeChance > 0.0f);
                if (!directPlugOk && !struggleOk && !pickOk && !cutOk) {
                    return false;
                }
            }
            return true;
        };

        std::vector<RE::TESObjectARMO*> tier1OverrideExtra;
        std::vector<RE::TESObjectARMO*> tier1OverrideAny;
        std::vector<RE::TESObjectARMO*> tier2PresetExtra;
        std::vector<RE::TESObjectARMO*> tier3PresetAny;
        std::vector<RE::TESObjectARMO*> tier4FallbackExtra;
        std::vector<RE::TESObjectARMO*> tier4FallbackAny;

        for (size_t idx : bucketIt->second) {
            const auto& dev = _devices[idx];
            if (!isCompliant(dev)) {
                continue;
            }

            const bool extOk = MatchesExtraTagLocked(dev, extraLower);

            if (slotOverrideRule && MatchesRuleLocked(dev, *slotOverrideRule)) {
                if (extOk) tier1OverrideExtra.push_back(dev.inv);
                tier1OverrideAny.push_back(dev.inv);
            }

            if (!isNonePreset && preset && MatchesRuleLocked(dev, preset->mainRule)) {
                if (extOk) tier2PresetExtra.push_back(dev.inv);
                tier3PresetAny.push_back(dev.inv);
            }

            if (isNonePreset || !preset || preset->fallbackToAny) {
                if (extOk) tier4FallbackExtra.push_back(dev.inv);
                tier4FallbackAny.push_back(dev.inv);
            }
        }

        auto pickUniform = [&](const std::vector<RE::TESObjectARMO*>& vec) -> RE::TESObjectARMO* {
            if (vec.empty()) return nullptr;
            std::uniform_int_distribution<size_t> dist(0, vec.size() - 1);
            return vec[dist(_rng)];
        };

        if (auto* a = pickUniform(tier1OverrideExtra)) return a;
        if (auto* a = pickUniform(tier1OverrideAny)) return a;
        if (auto* a = pickUniform(tier2PresetExtra)) return a;
        if (auto* a = pickUniform(tier3PresetAny)) return a;
        if (auto* a = pickUniform(tier4FallbackExtra)) return a;
        if (auto* a = pickUniform(tier4FallbackAny)) return a;
        return nullptr;
    }
}
