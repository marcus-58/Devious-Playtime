#pragma once

#include <algorithm>
#include <charconv>
#include <cmath>
#include <filesystem>
#include <fstream>
#include <map>
#include <string>
#include <string_view>
#include <system_error>
#include <spdlog/spdlog.h>

namespace modini
{
inline std::string_view trim(std::string_view value)
{
    const auto begin = value.find_first_not_of(" \t\r\n\f\v");
    if (begin == value.npos)
        return {};
    return value.substr(begin, value.find_last_not_of(" \t\r\n\f\v") - begin + 1);
}

inline std::string lower(std::string_view value)
{
    std::string result(value);
    for (auto &c : result)
        if (c >= 'A' && c <= 'Z')
            c += 'a' - 'A';
    return result;
}

class File
{
public:
    explicit File(const std::filesystem::path &path)
    {
        std::ifstream stream(path, std::ios::binary);
        if (!stream)
        {
            std::error_code error;
            const bool exists = std::filesystem::exists(path, error);
            failure = exists || error ? "Defaults (INI unreadable)" : "Defaults (INI not found)";
            spdlog::warn("{}: {}", path.string(), failure);
            return;
        }

        std::string section;
        std::string line;
        for (size_t number = 1; std::getline(stream, line); ++number)
        {
            std::string_view entry(line);
            if (number == 1 && entry.starts_with("\xEF\xBB\xBF"))
                entry.remove_prefix(3);
            entry = trim(entry);
            if (entry.empty() || entry.front() == '#' || entry.front() == ';')
                continue;
            if (entry.front() == '[')
            {
                section.clear();
                if (entry.back() == ']')
                    section = lower(trim(entry.substr(1, entry.size() - 2)));
                if (section.empty())
                    spdlog::warn("{}:{}: invalid INI section", path.string(), number);
                continue;
            }
            const auto equal = entry.find('=');
            const auto key = trim(entry.substr(0, equal));
            if (section.empty() || equal == entry.npos || key.empty())
            {
                spdlog::warn("{}:{}: invalid INI entry", path.string(), number);
                continue;
            }
            values[{section, lower(key)}] = trim(entry.substr(equal + 1));
        }
        if (stream.bad())
        {
            values.clear();
            failure = "Defaults (INI unreadable)";
            spdlog::warn("{}: {}", path.string(), failure);
        }
    }

    bool loaded() const { return failure.empty(); }

    std::string status() const
    {
        return loaded() ? "Loaded (" + std::to_string(accepted) + " keys)" : failure;
    }

    const std::string *find(std::string_view section, std::string_view key) const
    {
        const auto value = values.find({lower(section), lower(key)});
        return value == values.end() ? nullptr : &value->second;
    }

    template <class T>
    T number(std::string_view section, std::string_view key, T fallback, T min, T max)
    {
        if (loaded())
        {
            if (const auto *raw = find(section, key))
            {
                std::string_view value(*raw);
                if (value.starts_with('+'))
                    value.remove_prefix(1);
                T parsed{};
                if (!value.empty() && !(raw->starts_with('+') && value.starts_with('-')))
                {
                    const auto end = value.data() + value.size();
                    const auto result = std::from_chars(value.data(), end, parsed);
                    if (result.ec == std::errc{} && result.ptr == end && std::isfinite(parsed))
                    {
                        ++accepted;
                        return std::clamp(parsed, min, max);
                    }
                }
            }
            warnDefault(section, key);
        }
        return fallback;
    }

    void accept() { ++accepted; }

    static void warnDefault(std::string_view section, std::string_view key)
    {
        spdlog::warn("[{}] {}: missing or invalid INI value; using default", section, key);
    }

private:
    std::map<std::pair<std::string, std::string>, std::string> values;
    std::string failure;
    size_t accepted{};
};
} // namespace modini
