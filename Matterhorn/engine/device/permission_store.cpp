#include "device/permission_store.h"

#include "platform/file.h"

namespace mh::device {

namespace {

constexpr char kStateSymbols[] = { '?', '+', '-' };

}

PermissionStore::Entry* PermissionStore::find(StringView origin)
{
    for (Entry& entry : m_entries) {
        if (StringView(entry.origin.data(), entry.origin.size()) == origin)
            return &entry;
    }
    return nullptr;
}

PermissionState PermissionStore::state(StringView origin, Feature feature) const
{
    const Entry* entry = const_cast<PermissionStore*>(this)->find(origin);
    return entry ? entry->states[static_cast<u32>(feature)] : PermissionState::Prompt;
}

void PermissionStore::set(StringView origin, FeatureMask features, PermissionState state)
{
    if (origin.isEmpty())
        return;
    Entry* entry = find(origin);
    if (!entry) {
        if (state == PermissionState::Prompt)
            return;
        if (m_entries.size() >= kMaximumEntries)
            m_entries.remove(0);
        Entry added;
        added.origin.append(origin.data(), origin.length());
        m_entries.push(move(added));
        entry = &m_entries.last();
    }
    for (u32 index = 0; index < kFeatureCount; ++index) {
        if (features & maskOf(static_cast<Feature>(index)))
            entry->states[index] = state;
    }
    save();
}

void PermissionStore::clear()
{
    m_entries.clear();
    if (!m_path.isEmpty())
        platform::removeFile(m_path.data());
}

void PermissionStore::open(const char* path)
{
    const StringView name = StringView::fromCString(path);
    m_path.clear();
    m_path.append(name.data(), name.length() + 1);
    m_entries.clear();
    Vector<u8> contents;
    if (platform::readFile(path, contents, kMaximumFileSize) != platform::FileResult::Ok)
        return;
    const StringView text(reinterpret_cast<const char*>(contents.data()), contents.size());
    for (usize start = 0; start < text.length() && m_entries.size() < kMaximumEntries;) {
        usize end = start;
        while (end < text.length() && text[end] != '\n')
            ++end;
        const StringView line = text.substring(start, end - start);
        start = end + 1;
        if (line.length() <= kFeatureCount + 1 || line[kFeatureCount] != ' ')
            continue;
        Entry entry;
        for (u32 index = 0; index < kFeatureCount; ++index)
            entry.states[index] = line[index] == '+' ? PermissionState::Granted : line[index] == '-' ? PermissionState::Denied : PermissionState::Prompt;
        entry.origin.append(line.data() + kFeatureCount + 1, line.length() - kFeatureCount - 1);
        m_entries.push(move(entry));
    }
}

void PermissionStore::save() const
{
    if (m_path.isEmpty())
        return;
    Vector<char> text;
    for (const Entry& entry : m_entries) {
        for (const PermissionState state : entry.states)
            text.push(kStateSymbols[static_cast<u32>(state)]);
        text.push(' ');
        text.append(entry.origin.data(), entry.origin.size());
        text.push('\n');
    }
    platform::writeFileAtomically(m_path.data(), text.data(), text.size());
}

}
