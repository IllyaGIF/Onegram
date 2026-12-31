#pragma once

#include "base/string_view.h"
#include "base/vector.h"

namespace mh::net {

class LoadGroup {
public:
    class Member {
    public:
        Member(const Member&) = delete;
        Member& operator=(const Member&) = delete;

        void joinGroup(LoadGroup* group)
        {
            if (group == m_group)
                return;
            leaveGroup();
            if (!group)
                return;
            m_group = group;
            m_next = group->m_first;
            if (m_next)
                m_next->m_previous = this;
            group->m_first = this;
        }

        void leaveGroup()
        {
            if (!m_group)
                return;
            if (m_previous)
                m_previous->m_next = m_next;
            else
                m_group->m_first = m_next;
            if (m_next)
                m_next->m_previous = m_previous;
            m_group = nullptr;
            m_previous = nullptr;
            m_next = nullptr;
        }

        bool isHeld() const { return m_group && m_group->m_held; }
        StringView groupUserAgent() const { return m_group ? m_group->userAgent() : StringView(); }

    protected:
        Member() = default;
        ~Member() { leaveGroup(); }

    private:
        friend class LoadGroup;

        virtual void groupHeld() = 0;
        virtual void groupReleased() = 0;
        virtual void dropConnection() = 0;

        LoadGroup* m_group { nullptr };
        Member* m_previous { nullptr };
        Member* m_next { nullptr };
    };

    LoadGroup() = default;
    ~LoadGroup()
    {
        while (m_first)
            m_first->leaveGroup();
    }

    LoadGroup(const LoadGroup&) = delete;
    LoadGroup& operator=(const LoadGroup&) = delete;

    StringView userAgent() const { return StringView(m_userAgent.data(), m_userAgent.size()); }
    void setUserAgent(StringView value)
    {
        m_userAgent.clear();
        m_userAgent.append(value.data(), value.length());
    }

    void hold()
    {
        m_held = true;
        for (Member* member = m_first; member; member = member->m_next)
            member->groupHeld();
    }

    void release()
    {
        m_held = false;
        for (Member* member = m_first; member; member = member->m_next)
            member->groupReleased();
    }

    void dropConnections()
    {
        for (Member* member = m_first; member; member = member->m_next)
            member->dropConnection();
    }

private:
    Member* m_first { nullptr };
    Vector<char, Pool::Network> m_userAgent;
    bool m_held { false };
};

}
