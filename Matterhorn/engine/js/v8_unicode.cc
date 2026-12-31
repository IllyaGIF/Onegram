#include "v8_access.h"
#include "src/regexp/unicode-tables.h"
#include "third_party/quickjs/libunicode.h"

#include <algorithm>
#include <cstdlib>
#include <cstring>
#include <vector>

namespace mh::js::access {

namespace {

constexpr uint32_t kLastCharacter = 0x10FFFF;

struct CaseMember {
    uint32_t canonical;
    uint32_t character;
    bool operator<(const CaseMember& other) const
    {
        return canonical != other.canonical ? canonical < other.canonical : character < other.character;
    }
};

struct Block {
    uint32_t first;
    uint32_t last;
};

constexpr Block kCasedBlocks[] = { { 0x41, 0x2183 }, { 0x2C00, 0x2D2D }, { 0xA640, 0xABBF }, { 0xFB00, 0xFF5A },
    { 0x10400, 0x10D85 }, { 0x118A0, 0x118DF }, { 0x16E40, 0x16EDF }, { 0x1E900, 0x1E943 } };

const std::vector<CaseMember>& caseMembers()
{
    static const std::vector<CaseMember> members = [] {
        std::vector<CaseMember> result;
        for (const Block& block : kCasedBlocks) {
            for (uint32_t character = block.first; character <= block.last; ++character) {
                const uint32_t canonical = lre_canonicalize(character, true);
                if (canonical == character)
                    continue;
                result.push_back({ canonical, character });
                result.push_back({ canonical, canonical });
            }
        }
        std::sort(result.begin(), result.end());
        const auto same = [](const CaseMember& a, const CaseMember& b) { return a.character == b.character && a.canonical == b.canonical; };
        result.erase(std::unique(result.begin(), result.end(), same), result.end());
        return result;
    }();
    return members;
}

bool covers(const uint32_t* bounds, int length, uint32_t character)
{
    for (int i = 0; i < length; i += 2) {
        if (character >= bounds[i] && character <= bounds[i + 1])
            return true;
    }
    return false;
}

void closeOverCase(const uint32_t* bounds, int length, void* opaque, v8::internal::UnicodeRangeCallback onRange)
{
    for (int i = 0; i < length; i += 2)
        onRange(opaque, bounds[i], bounds[i + 1]);
    const auto& members = caseMembers();
    const auto addGroup = [&](std::vector<CaseMember>::const_iterator group) {
        for (auto member = group; member != members.end() && member->canonical == group->canonical; ++member) {
            if (!covers(bounds, length, member->character))
                onRange(opaque, member->character, member->character);
        }
    };
    if (length == 2 && bounds[0] == bounds[1]) {
        const CaseMember wanted { static_cast<uint32_t>(lre_canonicalize(bounds[0], true)), 0 };
        const auto group = std::lower_bound(members.begin(), members.end(), wanted);
        if (group != members.end() && group->canonical == wanted.canonical)
            addGroup(group);
        return;
    }
    for (auto group = members.begin(); group != members.end();) {
        auto end = group;
        bool touched = false;
        for (; end != members.end() && end->canonical == group->canonical; ++end)
            touched |= covers(bounds, length, end->character);
        if (touched)
            addGroup(group);
        group = end;
    }
}

uint32_t foldCase(uint32_t character) { return lre_canonicalize(character, true); }

void* reallocate(void*, void* memory, size_t size)
{
    if (size)
        return std::realloc(memory, size);
    std::free(memory);
    return nullptr;
}

struct CharacterSet : CharRange {
    CharacterSet() { cr_init(this, nullptr, reallocate); }
    ~CharacterSet() { cr_free(this); }
};

int collectNamedValue(CharacterSet& set, const char* name, const char* value)
{
    if (!std::strcmp(name, "General_Category") || !std::strcmp(name, "gc"))
        return unicode_general_category(&set, value);
    if (!std::strcmp(name, "Script") || !std::strcmp(name, "sc"))
        return unicode_script(&set, value, false);
    if (!std::strcmp(name, "Script_Extensions") || !std::strcmp(name, "scx"))
        return unicode_script(&set, value, true);
    return -2;
}

struct SequenceSink {
    CharacterSet* single;
    void* opaque;
    v8::internal::UnicodeStringCallback onString;
};

void collectSequence(void* opaque, const uint32_t* text, int length)
{
    auto* sink = static_cast<SequenceSink*>(opaque);
    if (length == 1)
        cr_union_interval(sink->single, text[0], text[0]);
    else
        sink->onString(sink->opaque, text, length);
}

bool propertyClass(const char* name, const char* value, bool negate, bool closeCase, bool allowStrings, void* opaque,
    v8::internal::UnicodeRangeCallback onRange, v8::internal::UnicodeStringCallback onString)
{
    CharacterSet set;
    int status = value ? collectNamedValue(set, name, value) : unicode_general_category(&set, name);
    if (status == -2 && !value)
        status = unicode_prop(&set, name);
    if (status == -2 && !value && allowStrings && !negate) {
        CharacterSet scratch;
        SequenceSink sink { &set, opaque, onString };
        status = unicode_sequence_prop(name, collectSequence, &sink, &scratch);
    }
    if (status)
        return false;
    if (closeCase) {
        std::vector<uint32_t> bounds;
        for (int i = 0; i + 1 < set.len; i += 2) {
            bounds.push_back(set.points[i]);
            bounds.push_back(set.points[i + 1] - 1);
        }
        closeOverCase(bounds.data(), static_cast<int>(bounds.size()), &set,
            [](void* target, uint32_t from, uint32_t to) { cr_union_interval(static_cast<CharacterSet*>(target), from, to); });
    }
    if (negate && cr_invert(&set))
        return false;
    for (int i = 0; i + 1 < set.len; i += 2) {
        if (set.points[i] <= kLastCharacter)
            onRange(opaque, set.points[i], std::min(set.points[i + 1] - 1, kLastCharacter));
    }
    return true;
}

uint32_t* normalizeText(const uint32_t* text, int length, int form, int* resultLength)
{
    uint32_t* result = nullptr;
    const int count = unicode_normalize(&result, text, length, static_cast<UnicodeNormalizationEnum>(form), nullptr, reallocate);
    if (count < 0)
        return nullptr;
    *resultLength = count;
    return result;
}

void releaseText(uint32_t* text) { std::free(text); }

}

void installUnicodeTables()
{
    v8::internal::unicode_tables = { propertyClass, closeOverCase, foldCase, normalizeText, releaseText };
}

}
