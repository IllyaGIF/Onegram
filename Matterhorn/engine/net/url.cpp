#include "net/url.h"

#include "net/idna.h"
#include "net/text_encoder.h"

#include <string.h>

namespace mh::net {

namespace {

using Buffer = Vector<char>;

constexpr i32 kEnd = -1;

void append(Buffer& buffer, StringView text)
{
    if (!text.isEmpty())
        buffer.append(text.data(), text.length());
}

StringView viewOf(const Buffer& buffer)
{
    return StringView(buffer.data(), buffer.size());
}

void assign(Buffer& buffer, StringView text)
{
    buffer.clear();
    append(buffer, text);
}

bool isAsciiAlphanumeric(int c)
{
    return (c >= '0' && c <= '9') || ((c | 0x20) >= 'a' && (c | 0x20) <= 'z');
}

bool isHexDigit(int c)
{
    return (c >= '0' && c <= '9') || ((c | 0x20) >= 'a' && (c | 0x20) <= 'f');
}

int hexValue(int c)
{
    if (c >= '0' && c <= '9')
        return c - '0';
    return (c | 0x20) - 'a' + 10;
}

enum class EncodeSet : u8 {
    C0Control,
    Fragment,
    Query,
    SpecialQuery,
    Path,
    Userinfo,
};

bool inEncodeSet(u8 c, EncodeSet set)
{
    if (c < 0x20 || c > 0x7e)
        return true;
    switch (set) {
    case EncodeSet::C0Control:
        return false;
    case EncodeSet::Fragment:
        return c == ' ' || c == '"' || c == '<' || c == '>' || c == '`';
    case EncodeSet::Query:
        return c == ' ' || c == '"' || c == '#' || c == '<' || c == '>';
    case EncodeSet::SpecialQuery:
        return c == ' ' || c == '"' || c == '#' || c == '<' || c == '>' || c == '\'';
    case EncodeSet::Path:
        return c == ' ' || c == '"' || c == '#' || c == '<' || c == '>' || c == '?' || c == '^' || c == '`' || c == '{' || c == '}';
    case EncodeSet::Userinfo:
        return c == ' ' || c == '"' || c == '#' || c == '<' || c == '>' || c == '?' || c == '`' || c == '{' || c == '}' || c == '/' || c == ':' || c == ';' || c == '=' || c == '@' || (c >= '[' && c <= '^') || c == '|';
    }
    return false;
}

void percentEncodeByte(Buffer& output, u8 c, EncodeSet set)
{
    static const char kHex[] = "0123456789ABCDEF";
    if (!inEncodeSet(c, set)) {
        output.push(static_cast<char>(c));
        return;
    }
    output.push('%');
    output.push(kHex[c >> 4]);
    output.push(kHex[c & 15]);
}

void percentEncode(Buffer& output, StringView input, EncodeSet set)
{
    for (char c : input)
        percentEncodeByte(output, static_cast<u8>(c), set);
}

void percentDecode(Buffer& output, StringView input, bool plusIsSpace = false)
{
    for (usize index = 0; index < input.length(); ++index) {
        char c = input[index];
        if (c == '%' && index + 2 < input.length() && isHexDigit(input[index + 1]) && isHexDigit(input[index + 2])) {
            output.push(static_cast<char>(hexValue(input[index + 1]) * 16 + hexValue(input[index + 2])));
            index += 2;
            continue;
        }
        output.push(plusIsSpace && c == '+' ? ' ' : c);
    }
}

bool isSpecialScheme(StringView scheme)
{
    return scheme == StringView("http") || scheme == StringView("https") || scheme == StringView("ws") || scheme == StringView("wss") || scheme == StringView("ftp") || scheme == StringView("file");
}

bool isWindowsDriveLetter(StringView text)
{
    return text.length() == 2 && isAsciiAlpha(text[0]) && (text[1] == ':' || text[1] == '|');
}

bool isNormalizedWindowsDriveLetter(StringView text)
{
    return text.length() == 2 && isAsciiAlpha(text[0]) && text[1] == ':';
}

bool startsWithWindowsDriveLetter(StringView text)
{
    if (text.length() < 2 || !isWindowsDriveLetter(text.substring(0, 2)))
        return false;
    if (text.length() == 2)
        return true;
    char third = text[2];
    return third == '/' || third == '\\' || third == '?' || third == '#';
}

bool isSingleDotSegment(StringView text)
{
    return text == StringView(".") || text.equalsIgnoringAsciiCase("%2e");
}

bool isDoubleDotSegment(StringView text)
{
    return text == StringView("..") || text.equalsIgnoringAsciiCase(".%2e") || text.equalsIgnoringAsciiCase("%2e.") || text.equalsIgnoringAsciiCase("%2e%2e");
}

bool isForbiddenHostCodePoint(u8 c)
{
    switch (c) {
    case 0x00:
    case '\t':
    case '\n':
    case '\r':
    case ' ':
    case '#':
    case '/':
    case ':':
    case '<':
    case '>':
    case '?':
    case '@':
    case '[':
    case '\\':
    case ']':
    case '^':
    case '|':
        return true;
    default:
        return false;
    }
}

bool isForbiddenDomainCodePoint(u8 c)
{
    return isForbiddenHostCodePoint(c) || c < 0x20 || c == '%' || c == 0x7f;
}

struct Record {
    Buffer scheme;
    Buffer username;
    Buffer password;
    HostKind hostKind { HostKind::None };
    Buffer host;
    i32 port { -1 };
    bool opaquePath { false };
    Buffer path;
    Vector<u32> segments;
    bool hasQuery { false };
    Buffer query;
    bool hasFragment { false };
    Buffer fragment;

    bool special() const { return isSpecialScheme(viewOf(scheme)); }

    usize segmentCount() const { return segments.size(); }

    StringView segment(usize index) const
    {
        usize start = segments[index];
        usize end = index + 1 < segments.size() ? segments[index + 1] : path.size();
        return StringView(path.data() + start, end - start);
    }

    void appendSegment(StringView text)
    {
        segments.push(static_cast<u32>(path.size()));
        append(path, text);
    }

    void clearPath()
    {
        path.clear();
        segments.clear();
    }

    void shortenPath()
    {
        if (segments.isEmpty())
            return;
        if (viewOf(scheme) == StringView("file") && segments.size() == 1 && isNormalizedWindowsDriveLetter(segment(0)))
            return;
        path.resize(segments.last());
        segments.pop();
    }

    void copyPathFrom(const Record& other)
    {
        path.clear();
        path.append(other.path.data(), other.path.size());
        segments.clear();
        segments.append(other.segments.data(), other.segments.size());
        opaquePath = other.opaquePath;
    }
};

void recordFromUrl(const Url& url, Record& record)
{
    assign(record.scheme, url.scheme());
    assign(record.username, url.username());
    assign(record.password, url.password());
    record.hostKind = url.hostKind();
    assign(record.host, url.hostname());
    record.port = url.port();
    record.opaquePath = url.hasOpaquePath();
    record.clearPath();
    StringView path = url.pathname();
    if (record.opaquePath) {
        append(record.path, path);
    } else if (!path.isEmpty()) {
        usize start = 1;
        while (true) {
            usize slash = path.find('/', start);
            if (slash == StringView::kNotFound) {
                record.appendSegment(path.substring(start));
                break;
            }
            record.appendSegment(path.substring(start, slash - start));
            start = slash + 1;
        }
    }
    StringView search = url.search();
    record.hasQuery = !search.isEmpty();
    assign(record.query, record.hasQuery ? search.substring(1) : StringView());
    StringView hash = url.hash();
    record.hasFragment = !hash.isEmpty();
    assign(record.fragment, record.hasFragment ? hash.substring(1) : StringView());
}

void copyAuthority(Record& record, const Record& base)
{
    assign(record.username, viewOf(base.username));
    assign(record.password, viewOf(base.password));
    record.hostKind = base.hostKind;
    assign(record.host, viewOf(base.host));
    record.port = base.port;
}

bool parseIpv4Number(StringView input, u64& value)
{
    if (input.isEmpty())
        return false;
    u32 radix = 10;
    if (input.length() >= 2 && input[0] == '0' && (input[1] == 'x' || input[1] == 'X')) {
        radix = 16;
        input = input.substring(2);
    } else if (input.length() >= 2 && input[0] == '0') {
        radix = 8;
        input = input.substring(1);
    }
    value = 0;
    if (input.isEmpty())
        return true;
    for (char c : input) {
        u32 digit;
        if (radix == 16 && isHexDigit(c))
            digit = static_cast<u32>(hexValue(c));
        else if (radix == 10 && isAsciiDigit(c))
            digit = static_cast<u32>(c - '0');
        else if (radix == 8 && c >= '0' && c <= '7')
            digit = static_cast<u32>(c - '0');
        else
            return false;
        value = value * radix + digit;
        if (value > 0xffffffffffull)
            value = 0xffffffffffull;
    }
    return true;
}

bool endsInANumber(StringView input)
{
    usize end = input.length();
    if (end && input[end - 1] == '.')
        --end;
    usize start = end;
    while (start && input[start - 1] != '.')
        --start;
    StringView last = input.substring(start, end - start);
    if (last.isEmpty())
        return false;
    bool allDigits = true;
    for (char c : last)
        allDigits = allDigits && isAsciiDigit(c);
    if (allDigits)
        return true;
    u64 ignored;
    return parseIpv4Number(last, ignored);
}

bool parseIpv4(StringView input, u32& address)
{
    StringView parts[5];
    usize count = 0;
    usize start = 0;
    while (true) {
        usize dot = input.find('.', start);
        StringView part = dot == StringView::kNotFound ? input.substring(start) : input.substring(start, dot - start);
        if (count == 5)
            return false;
        parts[count++] = part;
        if (dot == StringView::kNotFound)
            break;
        start = dot + 1;
    }
    if (count > 1 && parts[count - 1].isEmpty())
        --count;
    if (count > 4)
        return false;
    u64 numbers[4];
    for (usize index = 0; index < count; ++index) {
        if (!parseIpv4Number(parts[index], numbers[index]))
            return false;
    }
    for (usize index = 0; index + 1 < count; ++index) {
        if (numbers[index] > 255)
            return false;
    }
    if (numbers[count - 1] >= (1ull << (8 * (5 - count))))
        return false;
    u64 result = numbers[count - 1];
    for (usize index = 0; index + 1 < count; ++index)
        result += numbers[index] << (8 * (3 - index));
    address = static_cast<u32>(result);
    return true;
}

void serializeIpv4(u32 address, Buffer& output)
{
    char text[16];
    usize length = 0;
    for (int shift = 24; shift >= 0; shift -= 8) {
        u32 part = (address >> shift) & 0xff;
        char digits[3];
        usize count = 0;
        do {
            digits[count++] = static_cast<char>('0' + part % 10);
            part /= 10;
        } while (part);
        while (count)
            text[length++] = digits[--count];
        if (shift)
            text[length++] = '.';
    }
    output.append(text, length);
}

bool parseIpv6(StringView input, u16 (&address)[8])
{
    for (u16& piece : address)
        piece = 0;
    usize pieceIndex = 0;
    usize compress = 8;
    bool hasCompress = false;
    usize pointer = 0;
    auto at = [&](usize position) -> int { return position < input.length() ? static_cast<u8>(input[position]) : kEnd; };

    if (at(pointer) == ':') {
        if (at(pointer + 1) != ':')
            return false;
        pointer += 2;
        ++pieceIndex;
        compress = pieceIndex;
        hasCompress = true;
    }
    while (at(pointer) != kEnd) {
        if (pieceIndex == 8)
            return false;
        if (at(pointer) == ':') {
            if (hasCompress)
                return false;
            ++pointer;
            ++pieceIndex;
            compress = pieceIndex;
            hasCompress = true;
            continue;
        }
        u32 value = 0;
        usize length = 0;
        while (length < 4 && at(pointer) != kEnd && isHexDigit(at(pointer))) {
            value = value * 16 + static_cast<u32>(hexValue(at(pointer)));
            ++pointer;
            ++length;
        }
        if (at(pointer) == '.') {
            if (length == 0)
                return false;
            pointer -= length;
            if (pieceIndex > 6)
                return false;
            usize numbersSeen = 0;
            while (at(pointer) != kEnd) {
                int ipv4Piece = -1;
                if (numbersSeen > 0) {
                    if (at(pointer) == '.' && numbersSeen < 4)
                        ++pointer;
                    else
                        return false;
                }
                if (at(pointer) == kEnd || !isAsciiDigit(static_cast<char>(at(pointer))))
                    return false;
                while (at(pointer) != kEnd && isAsciiDigit(static_cast<char>(at(pointer)))) {
                    int number = at(pointer) - '0';
                    if (ipv4Piece == -1)
                        ipv4Piece = number;
                    else if (ipv4Piece == 0)
                        return false;
                    else
                        ipv4Piece = ipv4Piece * 10 + number;
                    if (ipv4Piece > 255)
                        return false;
                    ++pointer;
                }
                address[pieceIndex] = static_cast<u16>(address[pieceIndex] * 0x100 + ipv4Piece);
                ++numbersSeen;
                if (numbersSeen == 2 || numbersSeen == 4)
                    ++pieceIndex;
            }
            if (numbersSeen != 4)
                return false;
            break;
        }
        if (at(pointer) == ':') {
            ++pointer;
            if (at(pointer) == kEnd)
                return false;
        } else if (at(pointer) != kEnd) {
            return false;
        }
        address[pieceIndex] = static_cast<u16>(value);
        ++pieceIndex;
    }
    if (hasCompress) {
        usize swaps = pieceIndex - compress;
        pieceIndex = 7;
        while (pieceIndex != 0 && swaps > 0) {
            swap(address[pieceIndex], address[compress + swaps - 1]);
            --pieceIndex;
            --swaps;
        }
    } else if (pieceIndex != 8) {
        return false;
    }
    return true;
}

void serializeIpv6(const u16 (&address)[8], Buffer& output)
{
    usize bestStart = 8;
    usize bestLength = 1;
    for (usize index = 0; index < 8;) {
        if (address[index]) {
            ++index;
            continue;
        }
        usize run = index;
        while (run < 8 && !address[run])
            ++run;
        if (run - index > bestLength) {
            bestStart = index;
            bestLength = run - index;
        }
        index = run;
    }
    static const char kHex[] = "0123456789abcdef";
    output.push('[');
    bool ignore0 = false;
    for (usize index = 0; index < 8; ++index) {
        if (ignore0 && !address[index])
            continue;
        ignore0 = false;
        if (index == bestStart) {
            append(output, index == 0 ? StringView("::") : StringView(":"));
            ignore0 = true;
            continue;
        }
        u16 piece = address[index];
        bool started = false;
        for (int shift = 12; shift >= 0; shift -= 4) {
            u32 nibble = (piece >> shift) & 15;
            if (nibble || started || shift == 0) {
                output.push(kHex[nibble]);
                started = true;
            }
        }
        if (index != 7)
            output.push(':');
    }
    output.push(']');
}

bool parseHost(StringView input, bool isOpaque, Record& record)
{
    record.host.clear();
    if (!input.isEmpty() && input[0] == '[') {
        if (input[input.length() - 1] != ']')
            return false;
        u16 address[8];
        if (!parseIpv6(input.substring(1, input.length() - 2), address))
            return false;
        serializeIpv6(address, record.host);
        record.hostKind = HostKind::Ipv6;
        return true;
    }
    if (isOpaque) {
        for (char c : input) {
            if (c != '%' && isForbiddenHostCodePoint(static_cast<u8>(c)))
                return false;
        }
        percentEncode(record.host, input, EncodeSet::C0Control);
        record.hostKind = record.host.isEmpty() ? HostKind::Empty : HostKind::Opaque;
        return true;
    }
    Buffer decoded;
    percentDecode(decoded, input);
    Buffer ascii;
    if (!domainToAscii(viewOf(decoded), ascii))
        return false;
    for (char c : ascii) {
        if (isForbiddenDomainCodePoint(static_cast<u8>(c)))
            return false;
    }
    if (endsInANumber(viewOf(ascii))) {
        u32 address;
        if (!parseIpv4(viewOf(ascii), address))
            return false;
        serializeIpv4(address, record.host);
        record.hostKind = HostKind::Ipv4;
        return true;
    }
    record.host = move(ascii);
    record.hostKind = HostKind::Domain;
    return true;
}

enum class State : u8 {
    SchemeStart,
    Scheme,
    NoScheme,
    SpecialRelativeOrAuthority,
    PathOrAuthority,
    Relative,
    RelativeSlash,
    SpecialAuthoritySlashes,
    SpecialAuthorityIgnoreSlashes,
    Authority,
    Host,
    Port,
    File,
    FileSlash,
    FileHost,
    PathStart,
    Path,
    OpaquePath,
    Query,
    Fragment,
};

bool isC0OrSpace(u8 c)
{
    return c <= 0x20;
}

enum class Override : u8 {
    None,
    Scheme,
    Host,
    Hostname,
    Port,
    Path,
    Query,
    Fragment,
};

State initialState(Override target)
{
    switch (target) {
    case Override::Host:
    case Override::Hostname:
        return State::Host;
    case Override::Port:
        return State::Port;
    case Override::Path:
        return State::PathStart;
    case Override::Query:
        return State::Query;
    case Override::Fragment:
        return State::Fragment;
    case Override::None:
    case Override::Scheme:
        break;
    }
    return State::SchemeStart;
}

bool replaceScheme(Record& url, Buffer& scheme)
{
    const StringView wanted = viewOf(scheme);
    const bool file = viewOf(url.scheme) == StringView("file");
    if (isSpecialScheme(wanted) != url.special()
        || (wanted == StringView("file") && (!url.username.isEmpty() || !url.password.isEmpty() || url.port >= 0))
        || (file && (url.hostKind == HostKind::None || url.hostKind == HostKind::Empty)))
        return true;
    url.scheme = move(scheme);
    if (url.port == defaultPortForScheme(viewOf(url.scheme)))
        url.port = -1;
    return true;
}

bool runParser(StringView raw, const Record* base, Record& url, Override target = Override::None, StringView queryEncoding = {})
{
    const bool overriding = target != Override::None;
    usize begin = 0;
    usize finish = raw.length();
    while (!overriding && begin < finish && isC0OrSpace(static_cast<u8>(raw[begin])))
        ++begin;
    while (!overriding && finish > begin && isC0OrSpace(static_cast<u8>(raw[finish - 1])))
        --finish;
    Buffer cleaned;
    cleaned.reserve(finish - begin);
    for (usize index = begin; index < finish; ++index) {
        char c = raw[index];
        if (c != '\t' && c != '\n' && c != '\r')
            cleaned.push(c);
    }
    StringView input = viewOf(cleaned);

    State state = initialState(target);
    Buffer buffer;
    bool atSignSeen = false;
    bool insideBrackets = false;
    bool passwordTokenSeen = false;
    isize pointer = 0;
    const isize length = static_cast<isize>(input.length());
    auto at = [&](isize position) -> int { return position >= 0 && position < length ? static_cast<u8>(input[static_cast<usize>(position)]) : kEnd; };
    auto remaining = [&](isize position) -> StringView { return position + 1 <= length ? input.substring(static_cast<usize>(position + 1)) : StringView(); };

    while (true) {
        int c = at(pointer);
        switch (state) {
        case State::SchemeStart:
            if (c != kEnd && isAsciiAlpha(static_cast<char>(c))) {
                buffer.push(asciiToLower(static_cast<char>(c)));
                state = State::Scheme;
            } else if (overriding) {
                return false;
            } else {
                state = State::NoScheme;
                --pointer;
            }
            break;

        case State::Scheme:
            if (c != kEnd && (isAsciiAlphanumeric(c) || c == '+' || c == '-' || c == '.')) {
                buffer.push(asciiToLower(static_cast<char>(c)));
            } else if (c == ':') {
                if (overriding)
                    return replaceScheme(url, buffer);
                url.scheme = move(buffer);
                buffer = Buffer();
                if (viewOf(url.scheme) == StringView("file")) {
                    state = State::File;
                } else if (url.special() && base && viewOf(base->scheme) == viewOf(url.scheme)) {
                    state = State::SpecialRelativeOrAuthority;
                } else if (url.special()) {
                    state = State::SpecialAuthoritySlashes;
                } else if (remaining(pointer).startsWith("/")) {
                    state = State::PathOrAuthority;
                    ++pointer;
                } else {
                    url.opaquePath = true;
                    url.clearPath();
                    state = State::OpaquePath;
                }
            } else if (overriding) {
                return false;
            } else {
                buffer.clear();
                state = State::NoScheme;
                pointer = -1;
            }
            break;

        case State::NoScheme:
            if (!base || (base->opaquePath && c != '#'))
                return false;
            if (base->opaquePath && c == '#') {
                assign(url.scheme, viewOf(base->scheme));
                url.copyPathFrom(*base);
                url.hasQuery = base->hasQuery;
                assign(url.query, viewOf(base->query));
                url.hasFragment = true;
                url.fragment.clear();
                state = State::Fragment;
            } else if (viewOf(base->scheme) != StringView("file")) {
                state = State::Relative;
                --pointer;
            } else {
                state = State::File;
                --pointer;
            }
            break;

        case State::SpecialRelativeOrAuthority:
            if (c == '/' && remaining(pointer).startsWith("/")) {
                state = State::SpecialAuthorityIgnoreSlashes;
                ++pointer;
            } else {
                state = State::Relative;
                --pointer;
            }
            break;

        case State::PathOrAuthority:
            if (c == '/') {
                state = State::Authority;
            } else {
                state = State::Path;
                --pointer;
            }
            break;

        case State::Relative:
            assign(url.scheme, viewOf(base->scheme));
            if (c == '/' || (url.special() && c == '\\')) {
                state = State::RelativeSlash;
            } else {
                copyAuthority(url, *base);
                url.copyPathFrom(*base);
                url.hasQuery = base->hasQuery;
                assign(url.query, viewOf(base->query));
                if (c == '?') {
                    url.hasQuery = true;
                    url.query.clear();
                    state = State::Query;
                } else if (c == '#') {
                    url.hasFragment = true;
                    url.fragment.clear();
                    state = State::Fragment;
                } else if (c != kEnd) {
                    url.hasQuery = false;
                    url.query.clear();
                    url.shortenPath();
                    state = State::Path;
                    --pointer;
                }
            }
            break;

        case State::RelativeSlash:
            if (url.special() && (c == '/' || c == '\\')) {
                state = State::SpecialAuthorityIgnoreSlashes;
            } else if (c == '/') {
                state = State::Authority;
            } else {
                copyAuthority(url, *base);
                state = State::Path;
                --pointer;
            }
            break;

        case State::SpecialAuthoritySlashes:
            if (c == '/' && remaining(pointer).startsWith("/")) {
                state = State::SpecialAuthorityIgnoreSlashes;
                ++pointer;
            } else {
                state = State::SpecialAuthorityIgnoreSlashes;
                --pointer;
            }
            break;

        case State::SpecialAuthorityIgnoreSlashes:
            if (c != '/' && c != '\\') {
                state = State::Authority;
                --pointer;
            }
            break;

        case State::Authority:
            if (c == '@') {
                if (atSignSeen) {
                    Buffer prefixed;
                    append(prefixed, "%40");
                    prefixed.append(buffer.data(), buffer.size());
                    buffer = move(prefixed);
                }
                atSignSeen = true;
                for (char b : buffer) {
                    if (b == ':' && !passwordTokenSeen) {
                        passwordTokenSeen = true;
                        continue;
                    }
                    percentEncodeByte(passwordTokenSeen ? url.password : url.username, static_cast<u8>(b), EncodeSet::Userinfo);
                }
                buffer.clear();
            } else if (c == kEnd || c == '/' || c == '?' || c == '#' || (url.special() && c == '\\')) {
                if (atSignSeen && buffer.isEmpty())
                    return false;
                pointer -= static_cast<isize>(buffer.size()) + 1;
                buffer.clear();
                state = State::Host;
            } else {
                buffer.push(static_cast<char>(c));
            }
            break;

        case State::Host:
            if (overriding && viewOf(url.scheme) == StringView("file")) {
                --pointer;
                state = State::FileHost;
            } else if (c == ':' && !insideBrackets) {
                if (buffer.isEmpty() || target == Override::Hostname)
                    return false;
                if (!parseHost(viewOf(buffer), !url.special(), url))
                    return false;
                buffer.clear();
                state = State::Port;
            } else if (c == kEnd || c == '/' || c == '?' || c == '#' || (url.special() && c == '\\')) {
                --pointer;
                if (url.special() && buffer.isEmpty())
                    return false;
                if (overriding && buffer.isEmpty() && (!url.username.isEmpty() || !url.password.isEmpty() || url.port >= 0))
                    return false;
                if (buffer.isEmpty()) {
                    url.hostKind = HostKind::Empty;
                    url.host.clear();
                } else if (!parseHost(viewOf(buffer), !url.special(), url)) {
                    return false;
                }
                if (overriding)
                    return true;
                buffer.clear();
                state = State::PathStart;
            } else {
                if (c == '[')
                    insideBrackets = true;
                if (c == ']')
                    insideBrackets = false;
                buffer.push(static_cast<char>(c));
            }
            break;

        case State::Port:
            if (c != kEnd && isAsciiDigit(static_cast<char>(c))) {
                buffer.push(static_cast<char>(c));
            } else if (overriding || c == kEnd || c == '/' || c == '?' || c == '#' || (url.special() && c == '\\')) {
                if (!buffer.isEmpty()) {
                    u32 port = 0;
                    for (char digit : buffer) {
                        port = port * 10 + static_cast<u32>(digit - '0');
                        if (port > 65535)
                            return overriding;
                    }
                    i32 defaultPort = defaultPortForScheme(viewOf(url.scheme));
                    url.port = static_cast<i32>(port) == defaultPort ? -1 : static_cast<i32>(port);
                    buffer.clear();
                }
                if (overriding)
                    return true;
                state = State::PathStart;
                --pointer;
            } else {
                return false;
            }
            break;

        case State::File:
            assign(url.scheme, "file");
            url.hostKind = HostKind::Empty;
            url.host.clear();
            if (c == '/' || c == '\\') {
                state = State::FileSlash;
            } else if (base && viewOf(base->scheme) == StringView("file")) {
                url.hostKind = base->hostKind;
                assign(url.host, viewOf(base->host));
                url.copyPathFrom(*base);
                url.hasQuery = base->hasQuery;
                assign(url.query, viewOf(base->query));
                if (c == '?') {
                    url.hasQuery = true;
                    url.query.clear();
                    state = State::Query;
                } else if (c == '#') {
                    url.hasFragment = true;
                    url.fragment.clear();
                    state = State::Fragment;
                } else if (c != kEnd) {
                    url.hasQuery = false;
                    url.query.clear();
                    if (!startsWithWindowsDriveLetter(input.substring(static_cast<usize>(pointer))))
                        url.shortenPath();
                    else
                        url.clearPath();
                    state = State::Path;
                    --pointer;
                }
            } else {
                state = State::Path;
                --pointer;
            }
            break;

        case State::FileSlash:
            if (c == '/' || c == '\\') {
                state = State::FileHost;
            } else {
                if (base && viewOf(base->scheme) == StringView("file")) {
                    url.hostKind = base->hostKind;
                    assign(url.host, viewOf(base->host));
                    if (!startsWithWindowsDriveLetter(input.substring(static_cast<usize>(pointer))) && base->segmentCount() && isNormalizedWindowsDriveLetter(base->segment(0)))
                        url.appendSegment(base->segment(0));
                }
                state = State::Path;
                --pointer;
            }
            break;

        case State::FileHost:
            if (c == kEnd || c == '/' || c == '\\' || c == '?' || c == '#') {
                --pointer;
                if (!overriding && isWindowsDriveLetter(viewOf(buffer))) {
                    state = State::Path;
                } else if (buffer.isEmpty()) {
                    url.hostKind = HostKind::Empty;
                    url.host.clear();
                    if (overriding)
                        return true;
                    state = State::PathStart;
                } else {
                    if (!parseHost(viewOf(buffer), !url.special(), url))
                        return false;
                    if (viewOf(url.host) == StringView("localhost")) {
                        url.host.clear();
                        url.hostKind = HostKind::Empty;
                    }
                    if (overriding)
                        return true;
                    buffer.clear();
                    state = State::PathStart;
                }
            } else {
                buffer.push(static_cast<char>(c));
            }
            break;

        case State::PathStart:
            if (url.special()) {
                state = State::Path;
                if (c != '/' && c != '\\')
                    --pointer;
            } else if (!overriding && c == '?') {
                url.hasQuery = true;
                url.query.clear();
                state = State::Query;
            } else if (!overriding && c == '#') {
                url.hasFragment = true;
                url.fragment.clear();
                state = State::Fragment;
            } else if (c != kEnd) {
                state = State::Path;
                if (c != '/')
                    --pointer;
            } else if (overriding && url.hostKind == HostKind::None) {
                url.appendSegment(StringView());
            }
            break;

        case State::Path:
            if (c == kEnd || c == '/' || (url.special() && c == '\\') || (!overriding && (c == '?' || c == '#'))) {
                bool slash = c == '/' || (url.special() && c == '\\');
                StringView segment = viewOf(buffer);
                if (isDoubleDotSegment(segment)) {
                    url.shortenPath();
                    if (!slash)
                        url.appendSegment(StringView());
                } else if (isSingleDotSegment(segment) && !slash) {
                    url.appendSegment(StringView());
                } else if (!isSingleDotSegment(segment)) {
                    if (viewOf(url.scheme) == StringView("file") && url.segments.isEmpty() && isWindowsDriveLetter(segment))
                        buffer[1] = ':';
                    url.appendSegment(viewOf(buffer));
                }
                buffer.clear();
                if (c == '?') {
                    url.hasQuery = true;
                    url.query.clear();
                    state = State::Query;
                } else if (c == '#') {
                    url.hasFragment = true;
                    url.fragment.clear();
                    state = State::Fragment;
                }
            } else {
                percentEncodeByte(buffer, static_cast<u8>(c), EncodeSet::Path);
            }
            break;

        case State::OpaquePath:
            if (c == '?') {
                url.hasQuery = true;
                url.query.clear();
                state = State::Query;
            } else if (c == '#') {
                url.hasFragment = true;
                url.fragment.clear();
                state = State::Fragment;
            } else if (c == ' ') {
                int next = at(pointer + 1);
                if (next == '?' || next == '#')
                    append(url.path, "%20");
                else
                    url.path.push(' ');
            } else if (c != kEnd) {
                percentEncodeByte(url.path, static_cast<u8>(c), EncodeSet::C0Control);
            }
            break;

        case State::Query:
            if ((c == '#' && !overriding) || c == kEnd) {
                Buffer encoded;
                const bool legacy = !queryEncoding.isEmpty() && url.special() && viewOf(url.scheme) != StringView("ws") && viewOf(url.scheme) != StringView("wss")
                    && encodeText(viewOf(buffer), queryEncoding, Unmappable::EscapedMarkup, encoded);
                percentEncode(url.query, viewOf(legacy ? encoded : buffer), url.special() ? EncodeSet::SpecialQuery : EncodeSet::Query);
                buffer.clear();
                if (c == '#') {
                    url.hasFragment = true;
                    url.fragment.clear();
                    state = State::Fragment;
                }
            } else {
                buffer.push(static_cast<char>(c));
            }
            break;

        case State::Fragment:
            if (c != kEnd)
                percentEncodeByte(url.fragment, static_cast<u8>(c), EncodeSet::Fragment);
            break;
        }

        if (pointer >= length)
            break;
        ++pointer;
    }
    return true;
}

}

class UrlSerializer {
public:
    static void serialize(const Record& record, Url& url)
    {
        Buffer& href = url.m_href;
        href.clear();
        append(href, viewOf(record.scheme));
        url.m_schemeEnd = static_cast<u32>(href.size());
        href.push(':');
        url.m_hostKind = record.hostKind;
        url.m_special = record.special();
        url.m_opaquePath = record.opaquePath;
        url.m_port = record.port;
        if (record.hostKind != HostKind::None) {
            append(href, "//");
            url.m_usernameStart = static_cast<u32>(href.size());
            append(href, viewOf(record.username));
            url.m_usernameEnd = static_cast<u32>(href.size());
            if (!record.password.isEmpty()) {
                href.push(':');
                append(href, viewOf(record.password));
            }
            url.m_passwordEnd = static_cast<u32>(href.size());
            if (!record.username.isEmpty() || !record.password.isEmpty())
                href.push('@');
            url.m_hostStart = static_cast<u32>(href.size());
            append(href, viewOf(record.host));
            url.m_hostEnd = static_cast<u32>(href.size());
            if (record.port >= 0) {
                char digits[6];
                usize count = 0;
                u32 port = static_cast<u32>(record.port);
                do {
                    digits[count++] = static_cast<char>('0' + port % 10);
                    port /= 10;
                } while (port);
                href.push(':');
                while (count)
                    href.push(digits[--count]);
            }
        } else {
            url.m_usernameStart = url.m_usernameEnd = url.m_passwordEnd = static_cast<u32>(href.size());
            url.m_hostStart = url.m_hostEnd = static_cast<u32>(href.size());
            if (!record.opaquePath && record.segmentCount() > 1 && record.segment(0).isEmpty())
                append(href, "/.");
        }
        url.m_pathStart = static_cast<u32>(href.size());
        if (record.opaquePath) {
            append(href, viewOf(record.path));
        } else {
            for (usize index = 0; index < record.segmentCount(); ++index) {
                href.push('/');
                append(href, record.segment(index));
            }
        }
        url.m_queryStart = static_cast<u32>(href.size());
        if (record.hasQuery) {
            href.push('?');
            append(href, viewOf(record.query));
        }
        url.m_fragmentStart = static_cast<u32>(href.size());
        if (record.hasFragment) {
            href.push('#');
            append(href, viewOf(record.fragment));
        }
        href.shrinkToFit();
    }
};

bool Url::parse(StringView input, const Url* base, Url& result, StringView queryEncoding)
{
    Record baseRecord;
    if (base && base->isValid())
        recordFromUrl(*base, baseRecord);
    Record record;
    if (!runParser(input, base && base->isValid() ? &baseRecord : nullptr, record, Override::None, queryEncoding))
        return false;
    UrlSerializer::serialize(record, result);
    return true;
}

bool Url::set(UrlPart part, StringView value)
{
    Record record;
    recordFromUrl(*this, record);
    const bool hasHost = record.hostKind != HostKind::None && record.hostKind != HostKind::Empty;
    const bool takesCredentials = hasHost && viewOf(record.scheme) != StringView("file");
    auto accepted = [&](Override target) { return runParser(value, nullptr, record, target); };
    switch (part) {
    case UrlPart::Protocol: {
        Buffer scheme;
        append(scheme, value);
        scheme.push(':');
        if (!runParser(viewOf(scheme), nullptr, record, Override::Scheme))
            return false;
        break;
    }
    case UrlPart::Username:
    case UrlPart::Password: {
        if (!takesCredentials)
            return false;
        Buffer& credential = part == UrlPart::Username ? record.username : record.password;
        credential.clear();
        percentEncode(credential, value, EncodeSet::Userinfo);
        break;
    }
    case UrlPart::Host:
    case UrlPart::Hostname:
        if (record.opaquePath || !accepted(part == UrlPart::Host ? Override::Host : Override::Hostname))
            return false;
        break;
    case UrlPart::Port:
        if (!takesCredentials)
            return false;
        if (value.isEmpty())
            record.port = -1;
        else if (!accepted(Override::Port))
            return false;
        break;
    case UrlPart::Pathname:
        if (record.opaquePath)
            return false;
        record.clearPath();
        if (!accepted(Override::Path))
            return false;
        break;
    case UrlPart::Search:
    case UrlPart::Hash: {
        const bool search = part == UrlPart::Search;
        (search ? record.hasQuery : record.hasFragment) = !value.isEmpty();
        (search ? record.query : record.fragment).clear();
        if (value.isEmpty())
            break;
        if (value[0] == (search ? '?' : '#'))
            value = value.substring(1);
        if (!accepted(search ? Override::Query : Override::Fragment))
            return false;
        break;
    }
    case UrlPart::Count:
        return false;
    }
    UrlSerializer::serialize(record, *this);
    return true;
}

Url Url::clone() const
{
    Url copy;
    copy.m_href.append(m_href.data(), m_href.size());
    copy.m_schemeEnd = m_schemeEnd;
    copy.m_usernameStart = m_usernameStart;
    copy.m_usernameEnd = m_usernameEnd;
    copy.m_passwordEnd = m_passwordEnd;
    copy.m_hostStart = m_hostStart;
    copy.m_hostEnd = m_hostEnd;
    copy.m_pathStart = m_pathStart;
    copy.m_queryStart = m_queryStart;
    copy.m_fragmentStart = m_fragmentStart;
    copy.m_port = m_port;
    copy.m_hostKind = m_hostKind;
    copy.m_special = m_special;
    copy.m_opaquePath = m_opaquePath;
    return copy;
}

StringView Url::username() const
{
    return view(m_usernameStart, m_usernameEnd);
}

StringView Url::password() const
{
    return m_passwordEnd > m_usernameEnd ? view(m_usernameEnd + 1, m_passwordEnd) : StringView();
}

StringView Url::host() const
{
    return m_hostKind == HostKind::None ? StringView() : view(m_hostStart, m_pathStart);
}

StringView Url::hostname() const
{
    return view(m_hostStart, m_hostEnd);
}

i32 Url::effectivePort() const
{
    return m_port >= 0 ? m_port : defaultPortForScheme(scheme());
}

void decodeFormComponent(StringView input, Vector<char>& output)
{
    percentDecode(output, input, true);
}

i32 defaultPortForScheme(StringView scheme)
{
    if (scheme == StringView("http") || scheme == StringView("ws"))
        return 80;
    if (scheme == StringView("https") || scheme == StringView("wss"))
        return 443;
    if (scheme == StringView("ftp"))
        return 21;
    return -1;
}

}
