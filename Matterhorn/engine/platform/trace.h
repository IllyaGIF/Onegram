#pragma once

#include "base/string_view.h"

namespace mh::platform::trace {

void setEnabled(bool enabled);
bool enabled();
u32 navigation();
u32 beginNavigation(StringView host, StringView path);
void event(const char* name, u32 nav);
void event(const char* name, u32 nav, const char* format, ...) __attribute__((format(printf, 3, 4)));
u32 beginRequest(u32 nav, StringView host, StringView path, const char* destination);
void requestStage(u32 id, const char* stage);
u32 requestNavigation(u32 id);
void requestTarget(u32 id, StringView host, StringView path);
void requestProgress(u32 id, usize bytes = 0);
void endRequest(u32 id, const char* result);
bool startMonitor();
void stopMonitor();
void measure(u32 nav, StringView name, double start, double duration);
void error(u32 nav, StringView message);
void notice(const char* format, ...) __attribute__((format(printf, 1, 2)));

class Scope {
public:
    Scope(const char* stage, u32 nav = 0, StringView label = {}, bool announce = false);
    ~Scope();
    Scope(const Scope&) = delete;
    Scope& operator=(const Scope&) = delete;

private:
    const char* m_stage;
    u64 m_start;
    u32 m_nav;
    u32 m_id;
    bool m_announce;
};

}
