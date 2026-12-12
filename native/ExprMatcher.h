#pragma once

#include <string>
#include <string_view>

namespace dpt
{
    struct MatchTarget
    {
        std::string_view nameLower;
        std::string_view edidLower;
        std::string_view sourceModLower;
        std::string_view overrideModLower;
    };

    std::string ToLowerAscii(std::string_view input);
    std::string TrimAscii(std::string_view input);

    // Recursive-descent boolean expression matcher:
    //   Operators (highest to lowest precedence): ( ... ) > ! > & > |
    //   Atoms: plain token (matches name, edid, or mod) or prefixed:
    //          name:<sub>, edid:<sub>, mod:<sub>
    //   Empty expression evaluates to true.
    //   Enforces max length (1024), max recursion depth (32), balanced parens/quotes, and full input consumption.
    bool ValidateMatchExpr(std::string_view expr, std::string* outError = nullptr);
    bool EvaluateMatchExpr(std::string_view expr, const MatchTarget& target);
}
