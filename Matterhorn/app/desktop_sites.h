#pragma once

#include "base/string_view.h"
#include "base/vector.h"
#include "platform/thread.h"

namespace mh::app {

class DesktopSites {
public:
    struct Choice {
        Vector<char> site;
        bool desktop { false };
    };

    struct Choices {
        bool byDefault { false };
        Vector<Choice> sites;

        bool wantsDesktop(StringView host) const;
    };

    void set(Choices&& ordinary, Choices&& confidential);
    bool wantsDesktop(StringView host, bool confidential) const;

private:
    mutable platform::Mutex m_mutex;
    Choices m_ordinary;
    Choices m_confidential;
};

}
