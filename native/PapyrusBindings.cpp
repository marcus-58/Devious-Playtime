#include "PapyrusBindings.h"
#include "DeviceScanner.h"
#include "IniConfig.h"
#include <spdlog/spdlog.h>

namespace dpt
{
    namespace
    {
        using Tag = RE::StaticFunctionTag;

        void TraceInteraction(Tag*, int attempt, RE::BSFixedString message)
        {
            spdlog::info("[interaction {}] {}", attempt, message.c_str());
        }

        bool PapyrusReloadIni(Tag*)
        {
            return dpt::ReloadIni();
        }

        RE::BSFixedString PapyrusGetIniStatus(Tag*)
        {
            return RE::BSFixedString(dpt::GetIniStatus());
        }

        float PapyrusGetIniFloat(Tag*, RE::BSFixedString section, RE::BSFixedString key, float fallback)
        {
            return dpt::GetIniFloat(section.c_str(), key.c_str(), fallback);
        }

        int PapyrusGetIniInt(Tag*, RE::BSFixedString section, RE::BSFixedString key, int fallback)
        {
            return dpt::GetIniInt(section.c_str(), key.c_str(), fallback);
        }

        bool PapyrusGetIniBool(Tag*, RE::BSFixedString section, RE::BSFixedString key, bool fallback)
        {
            return dpt::GetIniBool(section.c_str(), key.c_str(), fallback);
        }

        bool IsAvailable(Tag*)
        {
            return DeviceScanner::Get().IsAvailable();
        }

        int ReloadAndRescan(Tag*)
        {
            return DeviceScanner::Get().ReloadAndRescan();
        }

        int GetTotalScannedCount(Tag*)
        {
            return DeviceScanner::Get().GetTotalScannedCount();
        }

        int GetPresetMatchCount(Tag*, RE::BSFixedString presetId)
        {
            return DeviceScanner::Get().GetPresetMatchCount(presetId.c_str());
        }

        std::vector<RE::BSFixedString> GetPresetIds(Tag*)
        {
            auto ids = DeviceScanner::Get().GetPresetIds();
            std::vector<RE::BSFixedString> out;
            out.reserve(ids.size());
            for (const auto& s : ids) {
                out.emplace_back(s);
            }
            return out;
        }

        std::vector<RE::BSFixedString> GetPresetLabels(Tag*)
        {
            auto labels = DeviceScanner::Get().GetPresetLabels();
            std::vector<RE::BSFixedString> out;
            out.reserve(labels.size());
            for (const auto& s : labels) {
                out.emplace_back(s);
            }
            return out;
        }

        RE::BSFixedString PickRandomAutoThemePreset(Tag*)
        {
            return RE::BSFixedString(DeviceScanner::Get().PickRandomAutoThemePreset());
        }

        RE::TESObjectARMO* PickScannedDevice(
            Tag*,
            RE::Actor* target,
            RE::BGSKeyword* slotKw,
            RE::BSFixedString presetId,
            RE::BSFixedString extraTag,
            bool allowChastity,
            bool allowHeavy,
            bool allowSensory,
            bool requireEscapable)
        {
            return DeviceScanner::Get().PickScannedDevice(
                target,
                slotKw,
                presetId.c_str(),
                extraTag.c_str(),
                allowChastity,
                allowHeavy,
                allowSensory,
                requireEscapable);
        }

        bool DoesDeviceMatchPreset(Tag*, RE::TESObjectARMO* invDevice, RE::BSFixedString presetId)
        {
            return DeviceScanner::Get().DoesDeviceMatchPreset(invDevice, presetId.c_str());
        }

        bool IsDeviceExcluded(Tag*, RE::TESObjectARMO* invDevice)
        {
            return DeviceScanner::Get().IsDeviceExcluded(invDevice);
        }
    }

    bool RegisterPapyrusFunctions(RE::BSScript::IVirtualMachine* vm)
    {
        if (!vm) {
            return false;
        }
        constexpr auto kScript = "DPTNative"sv;
        vm->RegisterFunction("TraceInteraction"sv, kScript, TraceInteraction);
        vm->RegisterFunction("ReloadIni"sv, kScript, PapyrusReloadIni);
        vm->RegisterFunction("GetIniStatus"sv, kScript, PapyrusGetIniStatus);
        vm->RegisterFunction("GetIniFloat"sv, kScript, PapyrusGetIniFloat);
        vm->RegisterFunction("GetIniInt"sv, kScript, PapyrusGetIniInt);
        vm->RegisterFunction("GetIniBool"sv, kScript, PapyrusGetIniBool);
        vm->RegisterFunction("IsAvailable"sv, kScript, IsAvailable);
        vm->RegisterFunction("ReloadAndRescan"sv, kScript, ReloadAndRescan);
        vm->RegisterFunction("GetTotalScannedCount"sv, kScript, GetTotalScannedCount);
        vm->RegisterFunction("GetPresetMatchCount"sv, kScript, GetPresetMatchCount);
        vm->RegisterFunction("GetPresetIds"sv, kScript, GetPresetIds);
        vm->RegisterFunction("GetPresetLabels"sv, kScript, GetPresetLabels);
        vm->RegisterFunction("PickRandomAutoThemePreset"sv, kScript, PickRandomAutoThemePreset);
        vm->RegisterFunction("PickScannedDevice"sv, kScript, PickScannedDevice);
        vm->RegisterFunction("DoesDeviceMatchPreset"sv, kScript, DoesDeviceMatchPreset);
        vm->RegisterFunction("IsDeviceExcluded"sv, kScript, IsDeviceExcluded);
        return true;
    }
}
