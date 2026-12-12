#include "ExprMatcher.h"

namespace dpt
{
    std::string ToLowerAscii(std::string_view input)
    {
        std::string out;
        out.reserve(input.size());
        for (unsigned char ch : input) {
            if (ch >= 'A' && ch <= 'Z') {
                out.push_back(static_cast<char>(ch - 'A' + 'a'));
            } else {
                out.push_back(static_cast<char>(ch));
            }
        }
        return out;
    }

    std::string TrimAscii(std::string_view input)
    {
        size_t start = 0;
        while (start < input.size() && std::isspace(static_cast<unsigned char>(input[start]))) {
            ++start;
        }
        size_t end = input.size();
        while (end > start && std::isspace(static_cast<unsigned char>(input[end - 1]))) {
            --end;
        }
        return std::string(input.substr(start, end - start));
    }

    namespace
    {
        constexpr size_t kMaxExprLen = 1024;
        constexpr int kMaxRecursionDepth = 32;

        class Parser
        {
        public:
            Parser(std::string_view src, const MatchTarget& target)
                : _src(src), _target(target)
            {
            }

            bool Parse(bool& outMatched, std::string* outError = nullptr)
            {
                outMatched = false;
                if (_src.size() > kMaxExprLen) {
                    SetError("expression exceeds maximum length (1024)");
                    if (outError) *outError = _error;
                    return false;
                }
                SkipWs();
                if (_pos >= _src.size()) {
                    outMatched = true;
                    return true;
                }
                bool result = ParseOr(0);
                if (!_ok) {
                    if (outError) *outError = _error;
                    return false;
                }
                SkipWs();
                if (_pos < _src.size()) {
                    SetError(std::string("unexpected trailing token at offset ") + std::to_string(_pos));
                    if (outError) *outError = _error;
                    return false;
                }
                outMatched = result;
                return true;
            }

        private:
            std::string_view _src;
            const MatchTarget& _target;
            size_t _pos = 0;
            bool _ok = true;
            std::string _error;

            void SetError(std::string msg)
            {
                if (_ok) {
                    _ok = false;
                    _error = std::move(msg);
                }
            }

            void SkipWs()
            {
                while (_pos < _src.size() && std::isspace(static_cast<unsigned char>(_src[_pos]))) {
                    ++_pos;
                }
            }

            bool Peek(char c)
            {
                SkipWs();
                return _pos < _src.size() && _src[_pos] == c;
            }

            bool Consume(char c)
            {
                if (Peek(c)) {
                    ++_pos;
                    return true;
                }
                return false;
            }

            bool ParseOr(int depth)
            {
                bool lhs = ParseAnd(depth);
                while (_ok && Consume('|')) {
                    Consume('|');
                    bool rhs = ParseAnd(depth);
                    lhs = lhs || rhs;
                }
                return lhs;
            }

            bool ParseAnd(int depth)
            {
                bool lhs = ParseUnary(depth);
                while (_ok && Consume('&')) {
                    Consume('&');
                    bool rhs = ParseUnary(depth);
                    lhs = lhs && rhs;
                }
                return lhs;
            }

            bool ParseUnary(int depth)
            {
                if (!_ok) {
                    return false;
                }
                if (Consume('!')) {
                    if (depth + 1 > kMaxRecursionDepth) {
                        SetError("maximum recursion depth exceeded");
                        return false;
                    }
                    return !ParseUnary(depth + 1);
                }
                return ParsePrimary(depth);
            }

            bool ParsePrimary(int depth)
            {
                if (!_ok) {
                    return false;
                }
                if (Consume('(')) {
                    if (depth + 1 > kMaxRecursionDepth) {
                        SetError("maximum recursion depth exceeded");
                        return false;
                    }
                    bool val = ParseOr(depth + 1);
                    if (!_ok) {
                        return false;
                    }
                    if (!Consume(')')) {
                        SetError("unclosed '('");
                        return false;
                    }
                    return val;
                }

                SkipWs();
                if (_pos >= _src.size()) {
                    SetError("unexpected end of expression");
                    return false;
                }

                if (_src[_pos] == ')' || _src[_pos] == '&' || _src[_pos] == '|') {
                    SetError(std::string("unexpected operator '") + _src[_pos] + "'");
                    return false;
                }

                // Read atom until operator or closing paren
                size_t start = _pos;
                if (_src[_pos] == '"' || _src[_pos] == '\'') {
                    char q = _src[_pos++];
                    start = _pos;
                    while (_pos < _src.size() && _src[_pos] != q) {
                        ++_pos;
                    }
                    if (_pos >= _src.size()) {
                        SetError("unterminated quoted token");
                        return false;
                    }
                    std::string_view raw = _src.substr(start, _pos - start);
                    ++_pos; // consume closing quote
                    if (TrimAscii(raw).empty()) {
                        SetError("empty quoted token");
                        return false;
                    }
                    return EvalAtom(raw);
                }

                while (_pos < _src.size()) {
                    char c = _src[_pos];
                    if (c == '(' || c == ')' || c == '&' || c == '|' || c == '!') {
                        break;
                    }
                    ++_pos;
                }
                std::string token = TrimAscii(_src.substr(start, _pos - start));
                if (token.empty()) {
                    SetError("empty token");
                    return false;
                }
                return EvalAtom(token);
            }

            bool EvalAtom(std::string_view rawToken) const
            {
                std::string tok = ToLowerAscii(TrimAscii(rawToken));
                if (tok.empty()) {
                    return false;
                }
                if (tok.starts_with("name:")) {
                    std::string_view sub = std::string_view(tok).substr(5);
                    return !sub.empty() && _target.nameLower.find(sub) != std::string_view::npos;
                }
                if (tok.starts_with("edid:")) {
                    std::string_view sub = std::string_view(tok).substr(5);
                    return !sub.empty() && _target.edidLower.find(sub) != std::string_view::npos;
                }
                if (tok.starts_with("mod:")) {
                    std::string_view sub = std::string_view(tok).substr(4);
                    return !sub.empty() && (
                        _target.sourceModLower.find(sub) != std::string_view::npos ||
                        _target.overrideModLower.find(sub) != std::string_view::npos
                    );
                }
                return _target.nameLower.find(tok) != std::string_view::npos ||
                       _target.edidLower.find(tok) != std::string_view::npos ||
                       _target.sourceModLower.find(tok) != std::string_view::npos ||
                       _target.overrideModLower.find(tok) != std::string_view::npos;
            }
        };
    }

    bool ValidateMatchExpr(std::string_view expr, std::string* outError)
    {
        static const MatchTarget kDummy{ "", "", "", "" };
        Parser p(expr, kDummy);
        bool ignored = false;
        return p.Parse(ignored, outError);
    }

    bool EvaluateMatchExpr(std::string_view expr, const MatchTarget& target)
    {
        Parser p(expr, target);
        bool matched = false;
        if (!p.Parse(matched)) {
            return false;
        }
        return matched;
    }
}
