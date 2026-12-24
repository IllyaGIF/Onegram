#include "style/animation.h"
#include "style/transform_animation.h"

#include "css/value_parser.h"

#include <math.h>

namespace mh::style {

namespace {

double mix(double first, double last, double progress)
{
    return first + (last - first) * progress;
}

double curve(double a, double b, double t)
{
    const double remainder = 1 - t;
    return (3 * (a * remainder + b * t) * remainder + t * t) * t;
}

double bezier(double progress, double x1, double y1, double x2, double y2)
{
    if (progress <= 0 || progress >= 1)
        return progress;
    double a = 0, b = 1;
    for (unsigned i = 0; i < 24; ++i) {
        const auto middle = (a + b) / 2;
        if (curve(x1, x2, middle) < progress)
            a = middle;
        else
            b = middle;
    }
    return curve(y1, y2, (a + b) / 2);
}

double steps(double progress, double count, Keyword position, bool before)
{
    const bool start = position == Keyword::JumpStart || position == Keyword::JumpBoth;
    double step = floor(progress * count) + start;
    if (before && progress * count == floor(progress * count))
        --step;
    double jumps = count;
    if (position == Keyword::JumpBoth)
        ++jumps;
    else if (position == Keyword::JumpNone)
        --jumps;
    return fmax(0, fmin(jumps, step)) / jumps;
}

double linear(const Value& easing, double progress, bool before)
{
    double positions[256];
    const auto count = easing.count;
    if (count < 2 || count > 256)
        return progress;
    double previous = -INFINITY;
    u32 anchor = 0;
    for (u32 index = 0; index < count; ++index) {
        const auto& input = easing.items()[index].items()[1];
        const bool implicit = input.isEmpty();
        if (implicit && index && index + 1 < count)
            continue;
        const auto offset = implicit ? index ? 1.0 : 0.0 : input.number / 100.0;
        positions[index] = fmax(previous, offset);
        if (index && index > anchor + 1) {
            for (u32 between = anchor + 1; between < index; ++between)
                positions[between] = mix(previous, positions[index], double(between - anchor) / (index - anchor));
        }
        anchor = index;
        previous = positions[index];
    }
    u32 second = 1;
    while (second + 1 < count && (before ? progress > positions[second] : progress >= positions[second]))
        ++second;
    const auto first = second - 1;
    const auto left = easing.items()[first].items()[0].number;
    const auto right = easing.items()[second].items()[0].number;
    const auto interval = positions[second] - positions[first];
    if (!interval)
        return before ? left : right;
    return mix(left, right, (progress - positions[first]) / interval);
}

Length combineLength(const Length& a, const Length& b, const Length* base, double progress)
{
    if (a.isNumber() && b.isNumber() && (!base || base->isNumber()))
        return Length::number(mix(a.value(), b.value(), progress) + (base ? base->value() : 0));
    const auto linear = [](const Length& length) { return length.isFixed() || length.isPercent() || length.type() == LengthType::Calc; };
    if (!linear(a) || !linear(b) || (base && !linear(*base)))
        return progress < 0.5 ? a : b;
    const float pixels = mix(a.value(), b.value(), progress) + (base ? base->value() : 0);
    const float percent = mix(a.percentValue(), b.percentValue(), progress) + (base ? base->percentValue() : 0);
    if (a.isFixed() && b.isFixed() && (!base || base->isFixed()))
        return Length::fixed(pixels);
    if (a.isPercent() && b.isPercent() && (!base || base->isPercent()))
        return Length::percent(percent);
    return Length::calc(pixels, percent);
}

u32 mixedColor(u32 a, u32 b, double progress)
{
    const auto alphaA = (a & 255) / 255.0;
    const auto alphaB = (b & 255) / 255.0;
    const auto alpha = fmin(1, fmax(0, mix(alphaA, alphaB, progress)));
    u32 result = static_cast<u32>(round(alpha * 255));
    if (!alpha)
        return result;
    for (u32 shift = 8; shift <= 24; shift += 8) {
        const auto c = mix(((a >> shift) & 255) * alphaA, ((b >> shift) & 255) * alphaB, progress) / alpha;
        result |= static_cast<u32>(round(fmin(255, fmax(0, c)))) << shift;
    }
    return result;
}

bool interpolateTree(Arena& arena, const Value& a, const Value& b, double progress, Value& output)
{
    if (a.kind != b.kind || a.detail != b.detail || a.unit != b.unit)
        return false;
    output = a;
    switch (a.kind) {
    case css::ValueKind::Number:
    case css::ValueKind::Dimension:
        output.number = mix(a.number, b.number, progress);
        return true;
    case css::ValueKind::Integer: {
        const auto value = floor(mix(a.integer, b.integer, progress) + 0.5);
        output.integer = static_cast<i32>(fmax(-2147483648.0, fmin(2147483647.0, value)));
        return true;
    }
    case css::ValueKind::Color:
        if (a.colorForm() != css::ColorForm::Inline || b.colorForm() != css::ColorForm::Inline)
            return false;
        output = Value::colorValue(mixedColor(a.rgba(), b.rgba(), progress));
        return true;
    case css::ValueKind::List:
    case css::ValueKind::Function: {
        if (a.count != b.count)
            return false;
        auto* values = arena.makeArray<Value>(a.count);
        for (u32 index = 0; index < a.count; ++index) {
            if (!interpolateTree(arena, a.items()[index], b.items()[index], progress, values[index]))
                return false;
        }
        output.pointer = values;
        return true;
    }
    case css::ValueKind::Keyword:
        return true;
    default:
        return false;
    }
}

}

double AnimationTiming::activeDuration() const
{
    return duration > 0 && iterations > 0 ? duration * iterations : 0;
}

double AnimationTiming::endTime() const
{
    return fmax(0, delay + activeDuration() + endDelay);
}

AnimationSample sampleAnimation(const AnimationTiming& timing, double time, bool backwards)
{
    if (isnan(time))
        return { AnimationPhase::Idle, 0, 0, 0, false, false };
    const auto active = timing.activeDuration();
    const auto end = timing.endTime();
    const auto beforeBoundary = fmax(0, fmin(timing.delay, end));
    const auto afterBoundary = fmax(0, fmin(timing.delay + active, end));
    const auto phase = time < beforeBoundary || (backwards && time == beforeBoundary) ? AnimationPhase::Before
        : time > afterBoundary || (!backwards && time == afterBoundary) ? AnimationPhase::After : AnimationPhase::Active;
    double elapsed = fmax(0, fmin(active, time - timing.delay));
    if (phase == AnimationPhase::After)
        elapsed = fmax(0, fmin(active, afterBoundary - timing.delay));
    double overall = timing.duration > 0 ? elapsed / timing.duration : phase == AnimationPhase::Before ? 0 : timing.iterations;
    overall += timing.iterationStart;
    if (!isfinite(overall))
        overall = timing.iterationStart;
    double iteration = floor(overall);
    double progress = overall - iteration;
    if (phase != AnimationPhase::Before && !progress && iteration > 0 && elapsed == active && timing.iterations) {
        --iteration;
        progress = 1;
    }
    const bool odd = fmod(iteration, 2) != 0;
    const bool reverse = timing.direction == Keyword::Reverse
        || (timing.direction == Keyword::Alternate && odd) || (timing.direction == Keyword::AlternateReverse && !odd);
    const bool applies = phase == AnimationPhase::Active
        || (phase == AnimationPhase::Before && (timing.fill == Keyword::Backwards || timing.fill == Keyword::Both))
        || (phase == AnimationPhase::After && (timing.fill == Keyword::Forwards || timing.fill == Keyword::Both));
    const bool before = phase == AnimationPhase::Before ? !reverse : phase == AnimationPhase::After && reverse;
    return { phase, elapsed, iteration, reverse ? 1 - progress : progress, applies, before };
}

AnimationPlayback::AnimationPlayback(u32 identifier, dom::Element* element, double now, const AnimationTiming& timingValue)
    : timing(timingValue)
    , startTime(timing.paused ? NAN : now)
    , holdTime(timing.paused ? 0 : NAN)
    , id(identifier)
    , paused(timing.paused)
    , cssPaused(timing.paused)
    , owner(element)
    , target(element)
{
}

double AnimationPlayback::currentTime(double now) const
{
    if (!isnan(holdTime))
        return holdTime;
    if (!hasTimeline || isnan(startTime))
        return NAN;
    const auto value = (now - startTime) * rate;
    return value == 0 ? 0 : value;
}

void AnimationPlayback::updateFinished(double now, bool didSeek)
{
    const auto unconstrained = didSeek ? currentTime(now) : hasTimeline && !isnan(startTime) ? (now - startTime) * rate : NAN;
    if (!isnan(unconstrained) && !isnan(startTime) && !paused) {
        if (rate > 0 && unconstrained >= timing.endTime())
            holdTime = didSeek ? unconstrained : isnan(previousCurrentTime) ? timing.endTime() : fmax(previousCurrentTime, timing.endTime());
        else if (rate < 0 && unconstrained <= 0)
            holdTime = didSeek ? unconstrained : isnan(previousCurrentTime) ? 0 : fmin(previousCurrentTime, 0);
        else if (rate && hasTimeline) {
            if (didSeek && !isnan(holdTime))
                startTime = now - holdTime / rate;
            holdTime = NAN;
        }
    }
    previousCurrentTime = currentTime(now);
}

PlaybackState AnimationPlayback::playState(double now) const
{
    const auto time = currentTime(now);
    if (isnan(time) && isnan(startTime))
        return PlaybackState::Idle;
    if (isnan(startTime))
        return PlaybackState::Paused;
    if ((rate > 0 && time >= timing.endTime()) || (rate < 0 && time <= 0))
        return PlaybackState::Finished;
    return PlaybackState::Running;
}

void AnimationPlayback::seek(double now, double time)
{
    if (isnan(time)) {
        holdTime = NAN;
        startTime = NAN;
    } else if (!isnan(holdTime) || isnan(startTime) || !hasTimeline || !rate) {
        holdTime = time;
    } else {
        startTime = now - time / rate;
    }
    if (!hasTimeline)
        startTime = NAN;
    paused = isnan(startTime) && !isnan(holdTime);
    previousCurrentTime = NAN;
    updateFinished(now, true);
}

void AnimationPlayback::setStartTime(double now, double time)
{
    const auto current = currentTime(now);
    startTime = time;
    if (!isnan(startTime)) {
        paused = false;
        holdTime = rate ? NAN : current;
    } else {
        holdTime = current;
        paused = !isnan(current);
    }
    if (!hasTimeline && !isnan(time))
        holdTime = NAN;
    updateFinished(now, true);
}

void AnimationPlayback::setRate(double now, double value)
{
    const auto current = currentTime(now);
    rate = value;
    if (hasTimeline && !isnan(current))
        seek(now, current);
    else
        updateFinished(now, true);
}

bool AnimationPlayback::play(double now)
{
    auto time = currentTime(now);
    if (rate >= 0 && (isnan(time) || time < 0 || time >= timing.endTime()))
        time = 0;
    else if (rate < 0 && (isnan(time) || time <= 0 || time > timing.endTime())) {
        time = timing.endTime();
        if (!isfinite(time))
            return false;
    }
    paused = false;
    if (hasTimeline && rate) {
        startTime = now - time / rate;
        holdTime = NAN;
    } else {
        startTime = hasTimeline ? now : NAN;
        holdTime = time;
    }
    previousCurrentTime = NAN;
    updateFinished(now);
    return true;
}

void AnimationPlayback::pause(double now)
{
    auto time = currentTime(now);
    if (isnan(time))
        time = rate < 0 ? timing.endTime() : 0;
    startTime = NAN;
    holdTime = time;
    paused = true;
}

bool AnimationPlayback::finish(double now)
{
    if (!rate || (rate > 0 && !isfinite(timing.endTime())))
        return false;
    const auto time = rate < 0 ? 0 : timing.endTime();
    paused = false;
    if (!isnan(holdTime) || !hasTimeline || isnan(startTime))
        holdTime = time;
    else
        startTime = now - time / rate;
    if (hasTimeline && isnan(startTime))
        startTime = now - time / rate;
    updateFinished(now, true);
    return true;
}

void AnimationPlayback::cancel(double now)
{
    const auto current = currentTime(now);
    if (!isnan(current))
        cancellationTime = fmax(0, fmin(current - timing.delay, timing.activeDuration()));
    seek(now, NAN);
}

void AnimationPlayback::updateTimeline(double now, bool active, double offset)
{
    if (hasTimeline == active && timelineOffset == offset)
        return;
    const auto current = currentTime(now);
    if (!active && !isnan(current))
        cancellationTime = fmax(0, fmin(current - timing.delay, timing.activeDuration()));
    if (!isnan(startTime)) {
        holdTime = NAN;
        if (active)
            startTime += offset - timelineOffset;
    }
    hasTimeline = active;
    if (active)
        timelineOffset = offset;
    updateFinished(now);
}

void AnimationPlayback::updateCssTiming(double now, const AnimationTiming& value)
{
    timing = value;
    if (value.paused != cssPaused && !overridePause) {
        if (value.paused)
            pause(now);
        else
            play(now);
    }
    cssPaused = value.paused;
}

double animationEasing(const Value* value, double progress, bool before)
{
    if (!value || value->isKeyword(Keyword::Ease))
        return bezier(progress, .25, .1, .25, 1);
    if (value->isKeyword(Keyword::EaseIn))
        return bezier(progress, .42, 0, 1, 1);
    if (value->isKeyword(Keyword::EaseOut))
        return bezier(progress, 0, 0, .58, 1);
    if (value->isKeyword(Keyword::EaseInOut))
        return bezier(progress, .42, 0, .58, 1);
    if (value->isKeyword(Keyword::StepStart) || value->isKeyword(Keyword::StepEnd))
        return steps(progress, 1, value->isKeyword(Keyword::StepStart) ? Keyword::JumpStart : Keyword::JumpEnd, before);
    if (value->kind == css::ValueKind::Function) {
        const auto* args = value->items();
        if (value->functionName() == Keyword::CubicBezier)
            return bezier(progress, args[0].number, args[1].number, args[2].number, args[3].number);
        if (value->functionName() == Keyword::Steps)
            return steps(progress, args[0].integer, args[1].keywordValue(), before);
        if (value->functionName() == Keyword::Linear)
            return linear(*value, progress, before);
    }
    return progress;
}

const Value* animationListItem(const TreeRef& tree, u32 index)
{
    const auto* value = tree.get();
    if (value && value->kind == css::ValueKind::List && value->separator() == css::ListSeparator::Comma)
        return value->count ? &value->items()[index % value->count] : nullptr;
    return value;
}

bool namesAnimation(const TreeRef& names)
{
    const auto* value = names.get();
    if (!value)
        return false;
    const u32 count = value->kind == css::ValueKind::List ? value->count : 1;
    for (u32 index = 0; index < count; ++index) {
        if (!animationListItem(names, index)->isKeyword(Keyword::None))
            return true;
    }
    return false;
}

double animationTime(const Value* value)
{
    if (!value || value->kind != css::ValueKind::Dimension)
        return 0;
    return value->unit == css::Unit::S ? value->number * 1000.0 : value->number;
}

bool interpolateAnimationProperty(css::PropertyId property, StorageKind kind, void* result, const void* first,
    const void* last, const void* underlying, double progress, u32 currentColor, Keyword composition, Arena& scratch)
{
    const bool add = composition == Keyword::Add || composition == Keyword::Accumulate;
    switch (kind) {
    case StorageKind::Number:
    case StorageKind::Float: {
        const auto base = add ? *static_cast<const float*>(underlying) : 0;
        auto value = mix(*static_cast<const float*>(first), *static_cast<const float*>(last), progress) + base;
        if (property == css::PropertyId::Opacity)
            value = fmin(1, fmax(0, value));
        *static_cast<float*>(result) = value;
        return true;
    }
    case StorageKind::Integer: {
        const auto base = add ? *static_cast<const i32*>(underlying) : 0;
        const auto value = floor(mix(*static_cast<const i32*>(first), *static_cast<const i32*>(last), progress) + base + 0.5);
        *static_cast<i32*>(result) = static_cast<i32>(fmax(-2147483648.0, fmin(2147483647.0, value)));
        return true;
    }
    case StorageKind::Length:
        *static_cast<Length*>(result) = combineLength(*static_cast<const Length*>(first), *static_cast<const Length*>(last),
            add ? static_cast<const Length*>(underlying) : nullptr, progress);
        return true;
    case StorageKind::LengthPair: {
        const auto& a = *static_cast<const LengthPair*>(first);
        const auto& b = *static_cast<const LengthPair*>(last);
        const auto* base = add ? static_cast<const LengthPair*>(underlying) : nullptr;
        *static_cast<LengthPair*>(result) = {
            combineLength(a.first, b.first, base ? &base->first : nullptr, progress),
            combineLength(a.second, b.second, base ? &base->second : nullptr, progress) };
        return true;
    }
    case StorageKind::Color:
        *static_cast<StyleColor*>(result) = StyleColor::absolute(mixedColor(static_cast<const StyleColor*>(first)->resolve(currentColor),
            static_cast<const StyleColor*>(last)->resolve(currentColor), progress));
        return true;
    case StorageKind::Keyword:
        if (property == css::PropertyId::Visibility && progress > 0 && progress < 1
            && (*static_cast<const Keyword*>(first) == Keyword::Visible || *static_cast<const Keyword*>(last) == Keyword::Visible)) {
            *static_cast<Keyword*>(result) = Keyword::Visible;
            return true;
        }
        return false;
    case StorageKind::Tree: {
        const auto* a = static_cast<const TreeRef*>(first)->get();
        const auto* b = static_cast<const TreeRef*>(last)->get();
        Value interpolated;
        const auto* base = static_cast<const TreeRef*>(underlying)->get();
        const bool ok = property == css::PropertyId::Transform
            ? interpolateTransform(scratch, a, b, base, progress, composition, interpolated)
            : a && b && interpolateTree(scratch, *a, *b, progress, interpolated);
        if (!ok)
            return false;
        *static_cast<TreeRef*>(result) = makeTree(interpolated);
        return true;
    }
    }
    return false;
}

}
