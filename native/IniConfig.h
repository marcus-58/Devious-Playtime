#pragma once

#include <string>
#include <string_view>

namespace dpt
{
bool ReloadIni();
std::string GetIniStatus();
float GetIniFloat(std::string_view section, std::string_view key, float fallback);
int GetIniInt(std::string_view section, std::string_view key, int fallback);
bool GetIniBool(std::string_view section, std::string_view key, bool fallback);
} // namespace dpt
