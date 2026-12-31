#include "device/permissions_policy.h"

#include "net/fetch_metadata.h"

namespace mh::device {

namespace {

constexpr StringView kFeatureNames[] = { "geolocation", "accelerometer", "gyroscope", "magnetometer", "notifications", "fullscreen" };
constexpr u32 kNamedFeatureCount = sizeof(kFeatureNames) / sizeof(kFeatureNames[0]);

bool isPolicyFeature(u32 index)
{
    return kPolicyFeatures & maskOf(static_cast<Feature>(index));
}

bool findPolicyFeature(StringView name, Feature& feature)
{
    for (u32 index = 0; index < kNamedFeatureCount; ++index) {
        if (isPolicyFeature(index) && kFeatureNames[index] == name) {
            feature = static_cast<Feature>(index);
            return true;
        }
    }
    return false;
}

class HeaderReader {
public:
    explicit HeaderReader(StringView text)
        : m_text(text)
    {
    }

    bool atEnd() const { return m_offset >= m_text.length(); }
    char current() const { return atEnd() ? '\0' : m_text[m_offset]; }

    void skipSpaces()
    {
        while (current() == ' ' || current() == '\t')
            ++m_offset;
    }

    bool consume(char symbol)
    {
        if (atEnd() || current() != symbol)
            return false;
        ++m_offset;
        return true;
    }

    StringView token()
    {
        const usize start = m_offset;
        while (isTokenCharacter(current()))
            ++m_offset;
        return m_text.substring(start, m_offset - start);
    }

    bool quoted(StringView& value)
    {
        if (!consume('"'))
            return false;
        const usize start = m_offset;
        while (!atEnd() && current() != '"') {
            if (current() == '\\')
                return false;
            ++m_offset;
        }
        value = m_text.substring(start, m_offset - start);
        return consume('"');
    }

    bool skipParameters()
    {
        while (consume(';')) {
            skipSpaces();
            if (token().isEmpty())
                return false;
            if (consume('=')) {
                StringView value;
                if (current() == '"' ? !quoted(value) : token().isEmpty())
                    return false;
            }
        }
        return true;
    }

private:
    static bool isTokenCharacter(char c)
    {
        return isAsciiAlpha(c) || isAsciiDigit(c) || c == '-' || c == '_' || c == '.' || c == '*' || c == ':' || c == '/';
    }

    StringView m_text;
    usize m_offset { 0 };
};

StringView nextWord(StringView& text)
{
    text = text.trimmedAsciiWhitespace();
    usize end = 0;
    while (end < text.length() && !isAsciiWhitespace(text[end]))
        ++end;
    const StringView word = text.substring(0, end);
    text = text.substring(end);
    return word;
}

}

StringView featureName(Feature feature)
{
    return kFeatureNames[static_cast<u32>(feature)];
}

bool PermissionsPolicy::Allowlist::matches(const net::Url& origin) const
{
    if (everyone)
        return true;
    for (const net::Url& allowed : origins) {
        if (net::isSameOrigin(allowed, origin))
            return true;
    }
    return false;
}

const PermissionsPolicy::Allowlist* PermissionsPolicy::declared(Feature feature) const
{
    for (const Allowlist& list : m_declared) {
        if (list.feature == feature)
            return &list;
    }
    return nullptr;
}

void PermissionsPolicy::declare(StringView header)
{
    Vector<Allowlist> lists;
    HeaderReader reader(header);
    reader.skipSpaces();
    while (!reader.atEnd()) {
        const StringView name = reader.token();
        if (name.isEmpty())
            return;
        Allowlist list;
        const auto accept = [&] {
            if (reader.current() == '"') {
                StringView address;
                net::Url origin;
                if (!reader.quoted(address))
                    return false;
                if (net::Url::parse(address, nullptr, origin))
                    list.origins.push(move(origin));
                return reader.skipParameters();
            }
            const StringView token = reader.token();
            if (token.isEmpty())
                return false;
            list.everyone |= token == "*";
            list.self |= token == "self";
            return reader.skipParameters();
        };
        if (reader.consume('=')) {
            if (reader.consume('(')) {
                reader.skipSpaces();
                while (!reader.consume(')')) {
                    if (!accept())
                        return;
                    reader.skipSpaces();
                }
                if (!reader.skipParameters())
                    return;
            } else if (!accept()) {
                return;
            }
        } else if (!reader.skipParameters()) {
            return;
        }
        if (findPolicyFeature(name, list.feature)) {
            for (usize index = lists.size(); index; --index) {
                if (lists[index - 1].feature == list.feature)
                    lists.remove(index - 1);
            }
            lists.push(move(list));
        }
        reader.skipSpaces();
        if (reader.atEnd())
            break;
        if (!reader.consume(','))
            return;
        reader.skipSpaces();
        if (reader.atEnd())
            return;
    }
    for (Allowlist& list : lists) {
        if (declared(list.feature))
            continue;
        if (!list.everyone && !list.self)
            m_own &= static_cast<FeatureMask>(~maskOf(list.feature));
        m_declared.push(move(list));
    }
}

void PermissionsPolicy::inherit(const PermissionsPolicy& embedder, StringView allow, const net::Url& source, const FrameOrigin& origin)
{
    m_inherited = 0;
    FeatureMask available = 0;
    for (u32 index = 0; index < kNamedFeatureCount; ++index) {
        const Feature feature = static_cast<Feature>(index);
        if (!isPolicyFeature(index) || !embedder.allows(feature))
            continue;
        const Allowlist* list = embedder.declared(feature);
        if (!list || list->everyone || (list->self && origin.sharesEmbedder) || (!origin.opaque && list->matches(origin.url)))
            available |= maskOf(feature);
    }
    if (origin.sharesEmbedder)
        m_inherited = available;
    const bool matchesSource = origin.local || (source.isValid() && net::isSameOrigin(source, origin.url));
    FeatureMask mentioned = 0;
    for (usize start = 0; start < allow.length();) {
        usize end = start;
        while (end < allow.length() && allow[end] != ';')
            ++end;
        StringView directive = allow.substring(start, end - start);
        start = end + 1;
        Feature feature;
        if (!findPolicyFeature(nextWord(directive), feature) || mentioned & maskOf(feature))
            continue;
        mentioned |= maskOf(feature);
        m_inherited &= static_cast<FeatureMask>(~maskOf(feature));
        if (!(available & maskOf(feature)))
            continue;
        StringView word = nextWord(directive);
        bool matched = word.isEmpty() && matchesSource;
        for (; !word.isEmpty() && !matched; word = nextWord(directive)) {
            net::Url listed;
            if (word == "*")
                matched = true;
            else if (word.equalsIgnoringAsciiCase("'src'"))
                matched = matchesSource;
            else if (word.equalsIgnoringAsciiCase("'self'"))
                matched = origin.sharesEmbedder;
            else if (!origin.opaque && net::Url::parse(word, nullptr, listed))
                matched = net::isSameOrigin(listed, origin.url);
        }
        if (matched)
            m_inherited |= maskOf(feature);
    }
    if (origin.allowsFullscreen && !(mentioned & maskOf(Feature::Fullscreen)))
        m_inherited |= available & maskOf(Feature::Fullscreen);
}

}
