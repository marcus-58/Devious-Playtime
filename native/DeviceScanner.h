#pragma once

#include "ExprMatcher.h"

namespace dpt
{
    struct PresetRule
    {
        std::vector<std::string> includeModsLower;
        std::vector<std::string> excludeModsLower;
        std::string matchExpr;
        bool matchOr = false; // false = "and" (default), true = "or"
    };

    struct DevicePreset
    {
        std::string id;
        std::string label;
        bool autoTheme = false;
        bool fallbackToAny = true;
        PresetRule mainRule;
        // key = short slot name (e.g. "belt", "gag", "suit")
        std::unordered_map<std::string, PresetRule> slotOverrides;
    };

    struct ExclusionConfig
    {
        bool excludeMaleCages = true;
        std::vector<std::string> excludeModsLower;
        std::vector<std::string> excludePatterns;
    };

    struct ScannedDevice
    {
        RE::TESObjectARMO* inv = nullptr;
        RE::TESObjectARMO* rend = nullptr;
        RE::BGSKeyword* primarySlotKw = nullptr;
        uint32_t renderSlotMask = 0;

        bool isChastity = false;
        bool isHeavy = false;
        bool isSensory = false;
        bool isPlugVag = false;
        bool isPlugAnal = false;
        bool permitOral = false;
        bool permitVaginal = false;
        bool permitAnal = false;

        bool hasKey = false;
        bool disableLockManip = false;
        bool allowLockPick = true;
        float baseEscapeChance = 0.0f;
        float lockPickEscapeChance = 0.0f;
        float cutEscapeChance = 0.0f;

        std::string nameLower;
        std::string edidLower;
        std::string sourceModExact;
        std::string sourceModLower;
        std::string overrideModLower;

        std::unordered_set<RE::BGSKeyword*> slotKeywords;

        MatchTarget AsMatchTarget() const
        {
            return MatchTarget{ nameLower, edidLower, sourceModLower, overrideModLower };
        }
    };

    class DeviceScanner
    {
    public:
        static DeviceScanner& Get();

        void OnDataLoaded();
        int ReloadAndRescan();

        bool IsAvailable() const;
        int GetTotalScannedCount() const;
        int GetPresetMatchCount(std::string_view presetId) const;
        std::vector<std::string> GetPresetIds() const;
        std::vector<std::string> GetPresetLabels() const;
        std::string PickRandomAutoThemePreset();

        RE::TESObjectARMO* PickScannedDevice(
            RE::Actor* target,
            RE::BGSKeyword* slotKw,
            std::string_view presetId,
            std::string_view extraTag,
            bool allowChastity,
            bool allowHeavy,
            bool allowSensory,
            bool requireEscapable);

        bool DoesDeviceMatchPreset(RE::TESObjectARMO* invDevice, std::string_view presetId) const;
        bool IsDeviceExcluded(RE::TESObjectARMO* invDevice) const;

    private:
        DeviceScanner();

        void EnsureDefaultConfigs() const;
        void LoadExclusionsLocked();
        void LoadPreferencesLocked();
        void ResolveKeywordsLocked();
        void ScanAllDevicesLocked();
        void WriteDiagnosticLogLocked(double elapsedMs,
                                      size_t totalArmors,
                                      const std::map<std::string, std::pair<size_t, size_t>>& modStats,
                                      const std::map<std::string, size_t>& skipStats) const;

        const DevicePreset* FindPresetLocked(std::string_view presetId) const;
        bool MatchesRuleLocked(const ScannedDevice& dev, const PresetRule& rule) const;
        bool MatchesPresetForSlotLocked(const ScannedDevice& dev, const DevicePreset& preset, const std::string& slotShort) const;
        bool MatchesExtraTagLocked(const ScannedDevice& dev, std::string_view extraLower) const;

        mutable std::mutex _mutex;
        std::mt19937 _rng;
        bool _apiLoaded = false;
        bool _scannedOnce = false;

        ExclusionConfig _exclusions;
        std::vector<DevicePreset> _presets;
        std::vector<ScannedDevice> _devices;
        std::unordered_map<RE::BGSKeyword*, std::vector<size_t>> _slotBuckets;
        std::unordered_map<RE::TESObjectARMO*, size_t> _invToIndex;
        std::unordered_map<RE::BGSKeyword*, std::string> _kwToShortName;
        std::unordered_map<std::string, RE::BGSKeyword*> _nameToKw;
    };
}
