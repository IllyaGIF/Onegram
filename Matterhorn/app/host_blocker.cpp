#include "host_blocker.h"

#include "net/public_suffix.h"
#include "net/url.h"

#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

namespace mh::app {

namespace {

constexpr u64 kHashStart = 0xCBF29CE484222325ull;
constexpr u64 kHashPrime = 0x100000001B3ull;

u64 hashOf(StringView text, u64 hash = kHashStart)
{
    for (usize index = 0; index < text.length(); ++index)
        hash = (hash ^ static_cast<u8>(text[index])) * kHashPrime;
    return hash;
}

StringView withoutTrailingDot(StringView host)
{
    return host.endsWith(".") ? host.substring(0, host.length() - 1) : host;
}

}

HostBlocker::~HostBlocker()
{
    if (m_hashes)
        munmap(const_cast<u64*>(m_hashes), m_count * sizeof(u64));
}

bool HostBlocker::open(const char* path)
{
    if (m_hashes)
        return false;
    const int file = ::open(path, O_RDONLY);
    if (file < 0)
        return false;
    struct stat status {};
    void* data = MAP_FAILED;
    if (!fstat(file, &status) && status.st_size > 0 && !(status.st_size % static_cast<off_t>(sizeof(u64))))
        data = mmap(nullptr, static_cast<usize>(status.st_size), PROT_READ, MAP_PRIVATE, file, 0);
    close(file);
    if (data == MAP_FAILED)
        return false;
    m_hashes = static_cast<const u64*>(data);
    m_count = static_cast<usize>(status.st_size) / sizeof(u64);
    return true;
}

void HostBlocker::setEnabled(bool enabled)
{
    platform::MutexLocker locker(m_mutex);
    m_enabled = enabled;
}

void HostBlocker::setAllowedSites(const Vector<Vector<char>>& hosts)
{
    Vector<u64> sites;
    for (const Vector<char>& host : hosts)
        sites.push(hashOf(siteOf(StringView(host.data(), host.size()))));
    platform::MutexLocker locker(m_mutex);
    m_allowedSites = move(sites);
}

StringView HostBlocker::siteOf(StringView host)
{
    host = withoutTrailingDot(host);
    const StringView site = net::registrableDomain(host);
    return site.isEmpty() ? host : site;
}

bool HostBlocker::contains(u64 hash) const
{
    usize first = 0;
    usize last = m_count;
    while (first < last) {
        const usize middle = first + (last - first) / 2;
        if (m_hashes[middle] < hash)
            first = middle + 1;
        else
            last = middle;
    }
    return first < m_count && m_hashes[first] == hash;
}

bool HostBlocker::blocksHost(StringView host) const
{
    if (contains(hashOf(host)) || contains(hashOf(host, hashOf("."))))
        return true;
    for (usize index = 0; index < host.length(); ++index) {
        if (host[index] == '.' && contains(hashOf(host.substring(index))))
            return true;
    }
    return false;
}

bool HostBlocker::allowsRequest(const net::Url& url, const net::Url& site, net::RequestDestination destination)
{
    if (destination == net::RequestDestination::Document || !m_hashes || url.hostKind() != net::HostKind::Domain)
        return true;
    const StringView host = withoutTrailingDot(url.hostname());
    const StringView pageSite = siteOf(site.hostname());
    if (siteOf(host) == pageSite)
        return true;
    {
        platform::MutexLocker locker(m_mutex);
        if (!m_enabled)
            return true;
        const u64 pageHash = hashOf(pageSite);
        for (u64 allowed : m_allowedSites) {
            if (allowed == pageHash)
                return true;
        }
    }
    return !blocksHost(host);
}

}
