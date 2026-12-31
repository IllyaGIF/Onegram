#include "media/hls_variants.h"
#include "media/hls_playlist.h"

namespace mh::media {
namespace {

constexpr usize kMaximumVariants = 64;
constexpr u32 kMaximumSide = 16384;
constexpr StringView kVariantTag { "#EXT-X-STREAM-INF:" };

bool readSide(StringView text, usize& position, u32& side)
{
    const usize start = position;
    side = 0;
    while (position < text.length() && text.data()[position] >= '0' && text.data()[position] <= '9' && side <= kMaximumSide)
        side = side * 10 + static_cast<u32>(text.data()[position++] - '0');
    return position > start && side && side <= kMaximumSide;
}

bool readResolution(StringView text, ScreenSize& size)
{
    usize position = 0;
    return readSide(text, position, size.width) && position < text.length() && text.data()[position++] == 'x'
        && readSide(text, position, size.height) && position == text.length();
}

bool coversScreen(ScreenSize video, ScreenSize screen)
{
    const u64 longSide = max(video.width, video.height), shortSide = min(video.width, video.height);
    const u64 screenLong = max(screen.width, screen.height), screenShort = min(screen.width, screen.height);
    return longSide >= screenLong || shortSide >= screenShort;
}

u32 area(ScreenSize size)
{
    return size.width * size.height;
}

}

StringView playlistAttribute(StringView list, StringView name)
{
    usize position = 0;
    while (position < list.length()) {
        const usize equals = list.find('=', position);
        if (equals == StringView::kNotFound)
            return {};
        const StringView key = list.substring(position, equals - position).trimmedAsciiWhitespace();
        const usize start = equals + 1;
        const bool quoted = start < list.length() && list.data()[start] == '"';
        usize end = quoted ? list.find('"', start + 1) : list.find(',', start);
        if (end == StringView::kNotFound) {
            if (quoted)
                return {};
            end = list.length();
        }
        const usize first = start + quoted;
        if (key == name)
            return list.substring(first, end - first);
        const usize comma = list.find(',', end);
        if (comma == StringView::kNotFound)
            return {};
        position = comma + 1;
    }
    return {};
}

bool fitHlsVariants(StringView playlist, const net::Url& base, ScreenSize screen, Vector<u8, Pool::Image>& output)
{
    output.resize(0);
    if (!screen.width || !screen.height || !playlist.startsWith("#EXTM3U"))
        return false;
    ScreenSize sizes[kMaximumVariants];
    usize count = 0;
    u32 enough = 0;
    StringView line;
    for (PlaylistLines lines(playlist); lines.next(line);) {
        if (line.startsWith("#EXT-X-DEFINE:") || line.startsWith("#EXTINF:"))
            return false;
        if (!line.startsWith(kVariantTag))
            continue;
        if (count == kMaximumVariants)
            return false;
        ScreenSize& size = sizes[count++];
        if (!readResolution(playlistAttribute(line.substring(kVariantTag.length()), "RESOLUTION"), size))
            size = {};
        else if (coversScreen(size, screen) && (!enough || area(size) < enough))
            enough = area(size);
    }
    const auto excessive = [&](usize index) { return enough && area(sizes[index]) > enough; };
    bool drops = false;
    for (usize index = 0; index < count; ++index)
        drops = drops || excessive(index);
    if (!drops)
        return false;
    const auto appendAddress = [&](StringView address) {
        net::Url url;
        if (!net::Url::parse(address, &base, url))
            return false;
        appendPlaylistText(output, url.href());
        return true;
    };
    usize variant = 0;
    bool skipping = false;
    for (PlaylistLines lines(playlist); lines.next(line);) {
        if (line.isEmpty())
            continue;
        const bool isTag = line.data()[0] == '#';
        if (line.startsWith(kVariantTag))
            skipping = excessive(variant++);
        const bool skipped = skipping;
        skipping = skipping && isTag;
        if (skipped)
            continue;
        if (!appendPlaylistLine(output, line, appendAddress))
            return false;
        appendPlaylistText(output, "\n");
    }
    return true;
}

}
