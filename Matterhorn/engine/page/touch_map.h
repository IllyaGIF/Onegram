#pragma once

#include "base/ref.h"
#include "base/vector.h"
#include "paint/display_list.h"

namespace mh::page {

inline constexpr u8 kTouchLeft = 1;
inline constexpr u8 kTouchRight = 2;
inline constexpr u8 kTouchUp = 4;
inline constexpr u8 kTouchDown = 8;
inline constexpr u8 kTouchPinch = 16;
inline constexpr u8 kTouchHorizontal = kTouchLeft | kTouchRight;
inline constexpr u8 kTouchVertical = kTouchUp | kTouchDown;
inline constexpr u8 kTouchPan = kTouchHorizontal | kTouchVertical;
inline constexpr u8 kTouchAll = kTouchPan | kTouchPinch;
inline constexpr float kTouchSlop = 8;
inline constexpr float kHorizontalPanSlope = 1.5f;

inline bool pansHorizontally(float deltaX, float deltaY)
{
    return fabsf(deltaX) > fabsf(deltaY) * kHorizontalPanSlope;
}

inline constexpr i32 kViewportFrame = -1;
inline constexpr i32 kFixedFrame = -2;

struct TouchFrame {
    i32 parent { kViewportFrame };
    i32 port { kViewportFrame };
    bool sticky { false };
    u64 scroller { 0 };
    float scrollX { 0 };
    float scrollY { 0 };
    float scaleX { 1 };
    float scaleY { 1 };
    paint::Rect bounds {};
    paint::StickyRange horizontal;
    paint::StickyRange vertical;
};

struct TouchRegion {
    i32 parent { -1 };
    i32 frame { kViewportFrame };
    i32 port { kViewportFrame };
    paint::Rect bounds {};
    u8 directions { kTouchPan };
    bool blocked { false };
    bool contested { false };
    bool scrollsX { false };
    bool scrollsY { false };
    bool stopsX { false };
    bool stopsY { false };
    float maximumX { 0 };
    float maximumY { 0 };
    float minimumX { 0 };
    float minimumY { 0 };
    char label[32] {};

    bool scrolls() const { return port >= 0; }
    bool isPlain() const { return !blocked && !contested && !scrolls() && directions == kTouchPan; }
};

struct TouchQuery {
    float x;
    float y;
    float deltaX;
    float deltaY;
    float viewportX;
    float viewportY;
    float viewportMinimumX;
    float viewportMinimumY;
    float viewportMaximumX;
    float viewportMaximumY;
};

struct TouchDecision {
    const char* refusal { nullptr };
    const char* label { "" };
    bool contested { false };
    u64 scroller { 0 };
    bool horizontal { false };
    float scrollX { 0 };
    float scrollY { 0 };
    float minimumX { 0 };
    float minimumY { 0 };
    float maximumX { 0 };
    float maximumY { 0 };
    float unitsX { 1 };
    float unitsY { 1 };
};

class TouchScrollSource {
public:
    virtual bool scrollPosition(u64 scroller, float& x, float& y) const = 0;

protected:
    ~TouchScrollSource() = default;
};

class TouchMap {
public:
    static Ref<TouchMap> create();
    static void destroy(TouchMap* map);

    i32 effective(i32 region) const;
    bool isAncestor(i32 ancestor, i32 region) const;
    void prune();
    TouchDecision decide(const TouchQuery& query, const TouchScrollSource& source) const;

    AtomicRefCount refCount { 1 };
    float scrollX { 0 };
    float scrollY { 0 };
    bool holdsX { false };
    bool holdsY { false };
    bool blocked { false };
    bool contested { false };
    char label[32] {};
    Vector<TouchFrame> frames;
    Vector<TouchRegion> regions;

private:
    PlanePoint shift(i32 frame, const TouchQuery& query, const TouchScrollSource& source) const;
    bool contains(i32 frame, const paint::Rect& bounds, const TouchQuery& query, const TouchScrollSource& source) const;
};

}
