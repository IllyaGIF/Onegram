#include "net/mime_type.h"

namespace mh::net {

namespace {

bool isHttpWhitespace(char c)
{
    return c == ' ' || c == '\t' || c == '\n' || c == '\r';
}

bool isQuotedStringCharacter(char c)
{
    u8 b = static_cast<u8>(c);
    return b == '\t' || (b >= 0x20 && b <= 0x7e) || b >= 0x80;
}

StringView trimHttpWhitespace(StringView text)
{
    usize start = 0;
    usize end = text.length();
    while (start < end && isHttpWhitespace(text[start]))
        ++start;
    while (end > start && isHttpWhitespace(text[end - 1]))
        --end;
    return text.substring(start, end - start);
}

int base64Value(char c)
{
    if (c >= 'A' && c <= 'Z')
        return c - 'A';
    if (c >= 'a' && c <= 'z')
        return c - 'a' + 26;
    if (c >= '0' && c <= '9')
        return c - '0' + 52;
    if (c == '+')
        return 62;
    if (c == '/')
        return 63;
    return -1;
}

}

bool MimeType::parse(StringView raw, MimeType& result, MimeInput kind)
{
    result.m_storage.clear();
    result.m_parameters.clear();
    StringView input = trimHttpWhitespace(raw);
    usize slash = input.find('/');
    if (slash == StringView::kNotFound)
        return false;
    StringView type = input.substring(0, slash);
    if (!isHttpToken(type))
        return false;
    usize position = slash + 1;
    usize semicolon = input.find(';', position);
    usize subtypeEnd = semicolon == StringView::kNotFound ? input.length() : semicolon;
    StringView subtype = input.substring(position, subtypeEnd - position);
    while (!subtype.isEmpty() && isHttpWhitespace(subtype[subtype.length() - 1]))
        subtype = subtype.substring(0, subtype.length() - 1);
    if (!isHttpToken(subtype))
        return false;

    result.m_typeOffset = 0;
    result.m_typeLength = static_cast<u32>(type.length());
    for (char c : type)
        result.m_storage.push(asciiToLower(c));
    result.m_storage.push('/');
    result.m_subtypeOffset = static_cast<u32>(result.m_storage.size());
    result.m_subtypeLength = static_cast<u32>(subtype.length());
    for (char c : subtype)
        result.m_storage.push(asciiToLower(c));

    position = subtypeEnd;
    Vector<char> value;
    while (position < input.length()) {
        ++position;
        while (position < input.length() && isHttpWhitespace(input[position]))
            ++position;
        usize nameStart = position;
        while (position < input.length() && input[position] != ';' && input[position] != '=')
            ++position;
        StringView name = input.substring(nameStart, position - nameStart);
        if (position < input.length()) {
            if (input[position] == ';')
                continue;
            ++position;
        }
        if (position >= input.length())
            break;
        value.clear();
        if (input[position] == '"') {
            ++position;
            while (position < input.length()) {
                char c = input[position];
                if (c == '"') {
                    ++position;
                    break;
                }
                if (c == '\\') {
                    ++position;
                    if (position >= input.length()) {
                        value.push('\\');
                        break;
                    }
                    value.push(input[position++]);
                    continue;
                }
                value.push(c);
                ++position;
            }
            while (position < input.length() && input[position] != ';')
                ++position;
        } else {
            usize valueStart = position;
            while (position < input.length() && input[position] != ';')
                ++position;
            StringView raw = input.substring(valueStart, position - valueStart);
            usize end = raw.length();
            while (end > 0 && isHttpWhitespace(raw[end - 1]))
                --end;
            if (end == 0)
                continue;
            value.append(raw.data(), end);
        }
        if (!isHttpToken(name))
            continue;
        bool valueOk = true;
        for (usize index = 0; index < value.size() && valueOk; ++index) {
            u8 b = static_cast<u8>(value[index]);
            if (kind == MimeInput::Utf8String && b >= 0x80) {
                bool latin1 = (b == 0xc2 || b == 0xc3) && index + 1 < value.size() && (static_cast<u8>(value[index + 1]) & 0xc0) == 0x80;
                valueOk = latin1;
                ++index;
                continue;
            }
            valueOk = isQuotedStringCharacter(value[index]);
        }
        if (!valueOk)
            continue;
        bool duplicate = false;
        for (const Parameter& existing : result.m_parameters) {
            if (StringView(result.m_storage.data() + existing.nameOffset, existing.nameLength).equalsIgnoringAsciiCase(name))
                duplicate = true;
        }
        if (duplicate)
            continue;
        result.addParameter(name, StringView(value.data(), value.size()));
    }
    return true;
}

void MimeType::addParameter(StringView name, StringView value)
{
    Parameter parameter;
    parameter.nameOffset = static_cast<u32>(m_storage.size());
    parameter.nameLength = static_cast<u32>(name.length());
    for (char c : name)
        m_storage.push(asciiToLower(c));
    parameter.valueOffset = static_cast<u32>(m_storage.size());
    parameter.valueLength = static_cast<u32>(value.length());
    if (!value.isEmpty())
        m_storage.append(value.data(), value.length());
    m_parameters.push(parameter);
}

bool MimeType::extract(StringView values, MimeType& result, MimeInput kind)
{
    bool found = false;
    usize start = 0;
    bool quoted = false;
    Vector<char> charset;
    for (usize index = 0; index <= values.length(); ++index) {
        if (index < values.length()) {
            if (quoted && values[index] == '\\') {
                ++index;
                continue;
            }
            if (values[index] == '"')
                quoted = !quoted;
            if (quoted || values[index] != ',')
                continue;
        }
        MimeType next;
        const usize end = index < values.length() ? index : values.length();
        const bool valid = parse(values.substring(start, end - start), next, kind) && next.essence() != "*/*";
        start = index + 1;
        if (!valid)
            continue;
        const StringView own = next.parameter("charset");
        if (!own.isEmpty() || !found || next.essence() != result.essence()) {
            charset.clear();
            if (!own.isEmpty())
                charset.append(own.data(), own.length());
        } else if (!charset.isEmpty()) {
            next.addParameter("charset", StringView(charset.data(), charset.size()));
        }
        result = move(next);
        found = true;
    }
    return found;
}

bool MimeType::extract(const HeaderList& headers, MimeType& result)
{
    Vector<char> values;
    headers.forEachValue("content-type", [&](StringView value) {
        if (!values.isEmpty())
            values.append(", ", 2);
        values.append(value.data(), value.length());
    });
    return extract(StringView(values.data(), values.size()), result);
}

StringView MimeType::parameter(StringView name) const
{
    for (const Parameter& parameter : m_parameters) {
        if (slice(parameter.nameOffset, parameter.nameLength).equalsIgnoringAsciiCase(name))
            return slice(parameter.valueOffset, parameter.valueLength);
    }
    return StringView();
}

void MimeType::serialize(Vector<char>& output) const
{
    output.clear();
    StringView essenceView = essence();
    output.append(essenceView.data(), essenceView.length());
    for (const Parameter& parameter : m_parameters) {
        output.push(';');
        StringView name = slice(parameter.nameOffset, parameter.nameLength);
        StringView value = slice(parameter.valueOffset, parameter.valueLength);
        output.append(name.data(), name.length());
        output.push('=');
        if (isHttpToken(value)) {
            output.append(value.data(), value.length());
            continue;
        }
        output.push('"');
        for (char c : value) {
            if (c == '"' || c == '\\')
                output.push('\\');
            output.push(c);
        }
        output.push('"');
    }
}

bool isJavaScriptMimeType(StringView essence)
{
    static constexpr StringView types[] = { "application/ecmascript", "application/javascript", "application/x-ecmascript", "application/x-javascript", "text/ecmascript", "text/javascript", "text/javascript1.0", "text/javascript1.1", "text/javascript1.2", "text/javascript1.3", "text/javascript1.4", "text/javascript1.5", "text/jscript", "text/livescript", "text/x-ecmascript", "text/x-javascript" };
    for (StringView type : types) {
        if (essence.equalsIgnoringAsciiCase(type))
            return true;
    }
    return false;
}

bool forgivingBase64Decode(StringView input, Vector<u8>& output)
{
    output.clear();
    Vector<char> cleaned;
    cleaned.reserve(input.length());
    for (char c : input) {
        if (c != ' ' && c != '\t' && c != '\n' && c != '\f' && c != '\r')
            cleaned.push(c);
    }
    usize length = cleaned.size();
    if (length % 4 == 0) {
        if (length && cleaned[length - 1] == '=') {
            --length;
            if (length && cleaned[length - 1] == '=')
                --length;
        }
    }
    if (length % 4 == 1)
        return false;
    u32 buffer = 0;
    u32 bits = 0;
    output.reserve(length * 3 / 4);
    for (usize index = 0; index < length; ++index) {
        int value = base64Value(cleaned[index]);
        if (value < 0)
            return false;
        buffer = (buffer << 6) | static_cast<u32>(value);
        bits += 6;
        if (bits >= 8) {
            bits -= 8;
            output.push(static_cast<u8>((buffer >> bits) & 0xff));
        }
    }
    return true;
}

}
