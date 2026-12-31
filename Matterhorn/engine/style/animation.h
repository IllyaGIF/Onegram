#pragma once

#include "css/selector.h"
#include "css/stylesheet.h"
#include "base/ref.h"
#include "dom/element.h"
#include "style/style_data.h"

namespace mh::style {

enum class AnimationPhase : u8 { Idle, Before, Active, After };
enum class AnimationEventType : u8 { Start, Iteration, End, Cancel, Run, PlaybackCancel, PlaybackFinish, PlaybackRemove };

struct AnimationEvent {
    dom::Element* element;
    Atom name;
    double seconds;
    double scheduledTime;
    double timelineTime;
    u32 animation;
    u32 position;
    u32 sequence;
    css::PseudoElement pseudo;
    AnimationEventType type;
    bool transition;
};

struct AnimationTiming {
    double duration;
    double delay;
    double iterations;
    Keyword direction;
    Keyword fill;
    bool paused;
    double endDelay { 0 };
    double iterationStart { 0 };

    double activeDuration() const;
    double endTime() const;
};

struct AnimationSample {
    AnimationPhase phase;
    double elapsed;
    double iteration;
    double progress;
    bool applies;
    bool before;
};

struct VisualTimeline {
    double start;
    double duration;
    double iterations;
    double end;
    Keyword direction;
    bool uniform;
};

struct VisualMotion {
    VisualTimeline shape;
    VisualTimeline shift;
    bool split { false };
};

enum class VisualPart : u8 { Base = 0, Shift = 1, Shape = 2, All = 3 };

enum class PlaybackState : u8 { Idle, Running, Paused, Finished };
enum class AnimationAction : u8 { Read, Seek, StartTime, Rate, Play, Pause, Finish, Cancel, Timeline, Target, Retain, Release, ReadyPlay, Persist };

struct AnimationFrameInput {
    double offset;
    StringView declarations;
    Keyword composition { Keyword::Auto };
};

struct AnimationStyleValue {
    StringView name;
    StringView value;
};

struct ScriptKeyframes {
    u32 refCount { 1 };
    css::KeyframesRule rule {};
    Arena arena { Pool::Style, 512 };
    static void destroy(ScriptKeyframes* effect)
    {
        destroyAt(effect);
        memory::deallocate(Pool::Style, effect, sizeof(ScriptKeyframes));
    }
};

struct AnimationPlayback {
    AnimationTiming timing {};
    AnimationSample previous {};
    double rate { 1 };
    double startTime;
    double holdTime;
    double previousCurrentTime { __builtin_nan("") };
    double timelineOffset { 0 };
    double cancellationTime { 0 };
    double finishNotificationTime { __builtin_nan("") };
    u32 id;
    u32 pendingEvents { 0 };
    u32 position { 0 };
    Atom name;
    bool paused;
    bool hasTimeline { true };
    bool cssPaused;
    bool overridePause { false };
    bool reportedFinished { false };
    u8 replaceState { 0 };
    bool detached { false };
    bool retained { false };
    bool hasEffect { true };
    bool fromScript { false };
    css::PropertyId transition { css::PropertyId::Invalid };
    bool overrideTiming { false };
    Ref<ScriptKeyframes> keyframes;
    TreeRef easing;
    Keyword composition { Keyword::Replace };
    Keyword iterationComposition { Keyword::Replace };
    dom::Element* owner;
    dom::Element* target;
    css::PseudoElement pseudo { css::PseudoElement::None };
    bool affectsStyle() const { return hasEffect && target && replaceState != 1; }

    AnimationPlayback(u32 id, dom::Element* target, double now, const AnimationTiming&);
    double currentTime(double now) const;
    PlaybackState playState(double now) const;
    void updateFinished(double now, bool didSeek = false);
    void seek(double now, double time);
    void setStartTime(double now, double time);
    void setRate(double now, double value);
    bool play(double now);
    void pause(double now);
    bool finish(double now);
    void cancel(double now);
    void updateTimeline(double now, bool active, double offset);
    void updateCssTiming(double now, const AnimationTiming&);
};

struct AnimationInfo {
    StringView name;
    dom::Element* target;
    AnimationTiming timing;
    double time;
    double start;
    double rate;
    PlaybackState state;
    css::PseudoElement pseudo;
    bool hasTimeline;
    bool hasEffect;
    bool transition;
    double progress;
    double iteration;
    u8 replaceState;
    u32 pendingEvents;
    bool reportedFinished;
    bool retained;
};

AnimationSample sampleAnimation(const AnimationTiming& timing, double time, bool backwards = false);
double animationEasing(const Value* easing, double progress, bool before);
const Value* animationListItem(const TreeRef& value, u32 index);
bool namesAnimation(const TreeRef& names);
double animationTime(const Value* value);
bool interpolateAnimationProperty(css::PropertyId property, StorageKind kind, void* result, const void* first,
    const void* last, const void* underlying, double progress, u32 currentColor, Keyword composition, Arena& scratch);

}
