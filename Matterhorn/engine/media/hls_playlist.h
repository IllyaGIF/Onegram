#pragma once

#include "base/string_view.h"
#include "base/vector.h"

namespace mh::media {

class PlaylistLines {
public:
    explicit PlaylistLines(StringView text)
        : m_text(text)
    {
    }

    bool next(StringView& line)
    {
        if (m_position >= m_text.length())
            return false;
        const usize end = min(m_text.find('\n', m_position), m_text.length());
        line = m_text.substring(m_position, end - m_position).trimmedAsciiWhitespace();
        m_position = end + 1;
        return true;
    }

private:
    StringView m_text;
    usize m_position { 0 };
};

StringView playlistAttribute(StringView list, StringView name);

inline void appendPlaylistText(Vector<u8, Pool::Image>& output, StringView text)
{
    output.append(reinterpret_cast<const u8*>(text.data()), text.length());
}

template <class AppendAddress>
bool appendPlaylistLine(Vector<u8, Pool::Image>& output, StringView line, AppendAddress&& appendAddress)
{
    if (line.isEmpty() || line.data()[0] != '#')
        return line.isEmpty() || appendAddress(line);
    const usize colon = line.find(':');
    const StringView address = colon == StringView::kNotFound ? StringView() : playlistAttribute(line.substring(colon + 1), "URI");
    if (address.isEmpty()) {
        appendPlaylistText(output, line);
        return true;
    }
    const usize start = static_cast<usize>(address.data() - line.data());
    appendPlaylistText(output, line.substring(0, start));
    if (!appendAddress(address))
        return false;
    appendPlaylistText(output, line.substring(start + address.length()));
    return true;
}

}
