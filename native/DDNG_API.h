#pragma once

#include <Windows.h>
#include <RE/Skyrim.h>
#include <cstdint>
#include <map>
#include <memory>
#include <string>
#include <vector>

#define DPT_DDNG_API_VERSION 2U

namespace DeviousDevicesAPI
{
    struct DeviceModPrototype
    {
        std::string name;
        uint8_t group_TES4[32];
        uint8_t group_ARMO[32];
        size_t size;
        uint8_t* rawdata = nullptr;
        std::vector<uint8_t[16]> devicerecords;
        std::vector<std::string> masters;
    };

    struct DeviceUnitPrototype
    {
        std::string scriptName;
        RE::BGSKeyword* kwd = nullptr;
        RE::BGSMessage* equipMenu = nullptr;
        RE::BGSMessage* zad_DD_OnPutOnDevice = nullptr;
        RE::BGSMessage* zad_EquipRequiredFailMsg = nullptr;
        RE::BGSMessage* zad_EquipConflictFailMsg = nullptr;
        std::vector<RE::BGSKeyword*> equipConflictingDeviceKwds;
        std::vector<RE::BGSKeyword*> requiredDeviceKwds;
        std::vector<RE::BGSKeyword*> unequipConflictingDeviceKwds;
        bool lockable;
        bool canManipulate;
        RE::TESObjectARMO* deviceInventory = nullptr;
        RE::TESObjectARMO* deviceRendered = nullptr;
        uint8_t padd_A[16];
        std::vector<RE::BGSKeyword*> keywords;
        std::shared_ptr<DeviceModPrototype> deviceMod;
        struct HistoryRecord
        {
            std::shared_ptr<DeviceModPrototype> deviceMod;
            uint8_t padd_CB[16];
            std::vector<RE::BGSKeyword*> keywords;
        };
        std::vector<HistoryRecord> history;
    };

    enum BondageState : uint32_t
    {
        sNone = 0x0000
    };

    class DeviousDevicesAPI
    {
    public:
        virtual size_t GetVersion() const;

        // Device Reader (vtable order MUST match DeviousDevices.dll v2 exactly)
        virtual const std::map<RE::TESObjectARMO*, DeviceUnitPrototype>& GetDatabase() const;
        virtual RE::TESObjectARMO* GetDeviceRender(RE::TESObjectARMO* a_invdevice) const;
        virtual RE::TESObjectARMO* GetDeviceInventory(RE::TESObjectARMO* a_renddevice) const;
        virtual RE::TESForm* GetPropertyForm(RE::TESObjectARMO* a_invdevice, std::string a_propertyname, RE::TESForm* a_defvalue, int a_mode) const;
        virtual int GetPropertyInt(RE::TESObjectARMO* a_invdevice, std::string a_propertyname, int a_defvalue, int a_mode) const;
        virtual float GetPropertyFloat(RE::TESObjectARMO* a_invdevice, std::string a_propertyname, float a_defvalue, int a_mode) const;
        virtual bool GetPropertyBool(RE::TESObjectARMO* a_invdevice, std::string a_propertyname, bool a_defvalue, int a_mode) const;
        virtual std::string GetPropertyString(RE::TESObjectARMO* a_invdevice, std::string a_propertyname, std::string a_defvalue, int a_mode) const;
    };

    inline DeviousDevicesAPI* g_API = nullptr;

    inline bool LoadAPI()
    {
        if (g_API != nullptr) {
            return true;
        }
        HMODULE dllHandle = GetModuleHandleW(L"DeviousDevices.dll");
        if (!dllHandle) {
            return false;
        }
        auto pGetAPI = reinterpret_cast<DeviousDevicesAPI* (*)()>(GetProcAddress(dllHandle, "GetAPI"));
        if (!pGetAPI) {
            return false;
        }
        auto* api = pGetAPI();
        if (api && api->GetVersion() == DPT_DDNG_API_VERSION) {
            g_API = api;
            return true;
        }
        return false;
    }
}
