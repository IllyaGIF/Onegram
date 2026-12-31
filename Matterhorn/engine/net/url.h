#pragma once

#include "base/string_view.h"
#include "base/vector.h"

namespace mh::net {

enum class HostKind : u8 {
    None,
    Empty,
    Domain,
    Ipv4,
    Ipv6,
    Opaque,
};

enum class UrlPart : u8 {
    Protocol,
    Username,
    Password,
    Host,
    Hostname,
    Port,
    Pathname,
    Search,
    Hash,
    Count,
};

class Url {
public:
    Url() = default;
    Url(Url&&) noexcept = default;
    Url& operator=(Url&&) noexcept = default;

    static bool parse(StringView input, const Url* base, Url& result, StringView queryEncoding = {});

    bool set(UrlPart part, StringView value);

    Url clone() const;

    bool isValid() const { return !m_href.isEmpty(); }
    StringView href() const { return view(0, m_href.size()); }
    StringView scheme() const { return view(0, m_schemeEnd); }
    StringView username() const;
    StringView password() const;
    StringView host() const;
    StringView hostname() const;
    StringView pathname() const { return view(m_pathStart, m_queryStart); }
    StringView search() const { return view(m_queryStart, m_fragmentStart); }
    StringView hash() const { return view(m_fragmentStart, m_href.size()); }
    StringView pathAndQuery() const { return view(m_pathStart, m_fragmentStart); }
    StringView withoutFragment() const { return view(0, m_fragmentStart); }

    HostKind hostKind() const { return m_hostKind; }
    bool hasPort() const { return m_port >= 0; }
    i32 port() const { return m_port; }
    i32 effectivePort() const;
    bool isSpecial() const { return m_special; }
    bool hasOpaquePath() const { return m_opaquePath; }

private:
    friend class UrlSerializer;

    StringView view(usize start, usize end) const
    {
        return StringView(m_href.data() + start, end - start);
    }

    Vector<char> m_href;
    u32 m_schemeEnd { 0 };
    u32 m_usernameStart { 0 };
    u32 m_usernameEnd { 0 };
    u32 m_passwordEnd { 0 };
    u32 m_hostStart { 0 };
    u32 m_hostEnd { 0 };
    u32 m_pathStart { 0 };
    u32 m_queryStart { 0 };
    u32 m_fragmentStart { 0 };
    i32 m_port { -1 };
    HostKind m_hostKind { HostKind::None };
    bool m_special { false };
    bool m_opaquePath { false };
};

i32 defaultPortForScheme(StringView scheme);
void decodeFormComponent(StringView input, Vector<char>& output);

}
