#include "desktop_sites.h"

#include "host_blocker.h"

namespace mh::app {

bool DesktopSites::Choices::wantsDesktop(StringView host) const
{
    const StringView site = HostBlocker::siteOf(host);
    for (const Choice& choice : sites) {
        if (StringView(choice.site.data(), choice.site.size()) == site)
            return choice.desktop;
    }
    return byDefault;
}

void DesktopSites::set(Choices&& ordinary, Choices&& confidential)
{
    platform::MutexLocker locker(m_mutex);
    m_ordinary = move(ordinary);
    m_confidential = move(confidential);
}

bool DesktopSites::wantsDesktop(StringView host, bool confidential) const
{
    platform::MutexLocker locker(m_mutex);
    return (confidential ? m_confidential : m_ordinary).wantsDesktop(host);
}

}
