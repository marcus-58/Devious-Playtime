#include "DeviceScanner.h"
#include "IniConfig.h"
#include "PapyrusBindings.h"

#include <spdlog/sinks/basic_file_sink.h>
#include <spdlog/spdlog.h>

namespace
{
    void OnSKSEMessage(SKSE::MessagingInterface::Message* msg)
    {
        if (!msg) return;
        switch (msg->type) {
            case SKSE::MessagingInterface::kDataLoaded:
                dpt::DeviceScanner::Get().OnDataLoaded();
                break;
            case SKSE::MessagingInterface::kPostLoadGame:
            case SKSE::MessagingInterface::kNewGame:
                if (!dpt::DeviceScanner::Get().IsAvailable() || dpt::DeviceScanner::Get().GetTotalScannedCount() == 0) {
                    dpt::DeviceScanner::Get().ReloadAndRescan();
                }
                break;
            default:
                break;
        }
    }
}

SKSEPluginLoad(const SKSE::LoadInterface* skse)
{
    SKSE::Init(skse);

    if (auto path = SKSE::log::log_directory()) {
        auto sink = std::make_shared<spdlog::sinks::basic_file_sink_mt>((*path / "DeviousPlaytime.log").string(), true);
        auto logger = std::make_shared<spdlog::logger>("DeviousPlaytime", sink);
        logger->set_level(spdlog::level::info);
        logger->flush_on(spdlog::level::info);
        spdlog::set_default_logger(std::move(logger));
    }

    spdlog::info("DeviousPlaytime native scanner plugin v" DPT_VERSION " loading...");

    dpt::ReloadIni();

    if (auto* messaging = SKSE::GetMessagingInterface()) {
        messaging->RegisterListener(OnSKSEMessage);
    }
    if (auto* papyrus = SKSE::GetPapyrusInterface()) {
        papyrus->Register(dpt::RegisterPapyrusFunctions);
    }
    return true;
}
