#include "layout/algorithms.h"
#include "layout/box_model.h"
#include "layout/writing_axes.h"

namespace mh::layout {
namespace {
using css::Value;
using css::ValueKind;
using css::Unit;
constexpr int limit = 256;
constexpr int extent = limit * 2;
constexpr int automatic = -10000;
template<class T> using List = Vector<T, Pool::Layout>;

int bounded(int n) { return n < -limit ? -limit : n > limit ? limit : n; }
int lesser(int a, int b) { return a < b ? a : b; }
int greater(int a, int b) { return a > b ? a : b; }
LayoutUnit positive(LayoutUnit n) { return maxUnit({}, n); }
LayoutUnit boundedSize(double n) { return n > LayoutUnit::max().toFloat() ? LayoutUnit::max() : n > 0 ? LayoutUnit::fromFloat(static_cast<float>(n)) : LayoutUnit(); }
LayoutUnit gapFor(const Length& gap, LayoutUnit basis) { return basis.isIndefinite() && gap.hasPercent() ? LayoutUnit() : positive(resolveLength(gap, basis)); }

bool fixed(const Value& v, LayoutUnit basis, LayoutUnit& result)
{
    if (v.kind == ValueKind::Dimension && v.unit == Unit::Px) {
        result = boundedSize(v.number);
        return true;
    }
    if (v.kind == ValueKind::Dimension && v.unit == Unit::Percent && !basis.isIndefinite()) {
        result = boundedSize(static_cast<double>(basis.toFloat()) * v.number / 100);
        return true;
    }
    if (v.kind == ValueKind::Calc) {
        const auto* calc = static_cast<const css::CalcValue*>(v.pointer);
        if (!calc->hasPercent || !basis.isIndefinite()) {
            result = boundedSize(style::evaluateCalcNode(calc->root, basis.isIndefinite() ? 0 : basis.toFloat()));
            return true;
        }
    }
    return false;
}

struct Track {
    Value min { Value::keyword(Keyword::Auto) };
    Value max { Value::keyword(Keyword::Auto) };
    LayoutUnit base, preferred, cap, offset;
    float fraction { 0 };
    bool minFixed { false }, maxFixed { false }, fit { false }, autoFit { false }, collapsed { false };
};
struct Name { StringView text; int line; };
struct Area { StringView name; int x, y, right, bottom; };
struct Axis {
    List<Track> explicitTracks, tracks;
    List<Name> names;
    const Value* implicit { nullptr };
    LayoutUnit available, gap, used;
    int low { 0 }, high { 0 }, explicitCount { 0 };
};
struct Item {
    Box* box;
    int x { automatic }, y { automatic }, w { 1 }, h { 1 };
    LayoutUnit measuredHeight {}, measuredBaseline {}, baselineWidth {};
};

Track makeTrack(const Value& value, bool autoFit)
{
    Track t;
    t.autoFit = autoFit;
    if (value.kind == ValueKind::Function && value.functionName() == Keyword::Minmax && value.count == 2) {
        t.min = value.items()[0]; t.max = value.items()[1];
    } else if (value.kind == ValueKind::Function && value.functionName() == Keyword::FitContent && value.count == 1) {
        t.fit = true; t.max = value.items()[0];
    } else if (value.kind == ValueKind::Dimension && value.unit == Unit::Fr) {
        t.max = value;
    } else {
        t.min = t.max = value;
    }
    return t;
}

bool lineNames(const Value& v) { return v.kind == ValueKind::List && v.separator() == css::ListSeparator::Bracket; }
LayoutUnit repeatBreadth(const Value& v, LayoutUnit basis)
{
    Track t = makeTrack(v, false);
    LayoutUnit a, b;
    fixed(t.min, basis, a); fixed(t.max, basis, b);
    return maxUnit(LayoutUnit(1), maxUnit(a, b));
}

void expand(Axis& axis, const Value* values, u32 count, bool autoFit = false, bool allowRepeat = true)
{
    for (u32 i = 0; i < count && axis.explicitTracks.size() < limit; ++i) {
        const Value& v = values[i];
        if (lineNames(v)) {
            for (u32 j = 0; j < v.count; ++j)
                axis.names.push({ v.items()[j].text(), static_cast<int>(axis.explicitTracks.size()) });
        } else if (v.kind == ValueKind::Function && v.functionName() == Keyword::Repeat && v.count > 1 && allowRepeat) {
            const Value& n = v.items()[0];
            int repetitions = n.kind == ValueKind::Integer ? greater(1, bounded(n.integer)) : 1;
            if (n.isKeyword() && !axis.available.isIndefinite()) {
                LayoutUnit pattern, other;
                for (u32 j = 1; j < v.count; ++j)
                    if (!lineNames(v.items()[j])) pattern += repeatBreadth(v.items()[j], axis.available) + axis.gap;
                for (u32 j = 0; j < count; ++j) {
                    if (j == i || lineNames(values[j])) continue;
                    const Value& outside = values[j];
                    if (outside.kind == ValueKind::Function && outside.functionName() == Keyword::Repeat && outside.count > 1 && outside.items()[0].kind == ValueKind::Integer) {
                        LayoutUnit group;
                        for (u32 k = 1; k < outside.count; ++k)
                            if (!lineNames(outside.items()[k])) group += repeatBreadth(outside.items()[k], axis.available) + axis.gap;
                        other += group * greater(1, bounded(outside.items()[0].integer));
                    } else other += repeatBreadth(outside, axis.available) + axis.gap;
                }
                if (pattern > LayoutUnit()) repetitions = greater(1, lesser(limit, (axis.available + axis.gap - other).raw() / pattern.raw()));
            }
            for (int j = 0; j < repetitions && axis.explicitTracks.size() < limit; ++j)
                expand(axis, v.items() + 1, v.count - 1, n.isKeyword(Keyword::AutoFit), false);
        } else if (!v.isKeyword(Keyword::None)) {
            axis.explicitTracks.push(makeTrack(v, autoFit));
        }
    }
}

void initAxis(Axis& a, const style::TreeRef& templ, const style::TreeRef& implicit, LayoutUnit available, const Length& gap)
{
    a.available = available; a.gap = gapFor(gap, available); a.implicit = implicit.get();
    const Value* v = templ.get();
    if (v && v->kind == ValueKind::List) expand(a, v->items(), v->count);
    else if (v && !v->isKeyword(Keyword::None)) expand(a, v, 1);
    a.explicitCount = a.high = static_cast<int>(a.explicitTracks.size());
}

void readAreas(const Value* value, Axis& x, Axis& y, List<Area>& areas)
{
    if (!value || value->kind != ValueKind::List) return;
    for (u32 r = 0; r < value->count && r < limit; ++r) {
        StringView row = value->items()[r].text();
        int c = 0;
        for (usize pos = 0; pos < row.length() && c < limit;) {
            if (isAsciiWhitespace(row[pos])) { ++pos; continue; }
            usize start = pos++;
            bool dots = row[start] == '.';
            while (pos < row.length() && !isAsciiWhitespace(row[pos]) && (row[pos] == '.') == dots) ++pos;
            if (!dots) {
                StringView name(row.data() + start, pos - start);
                bool found = false;
                for (Area& a : areas) if (a.name == name) {
                    a.right = greater(a.right, c + 1); a.bottom = greater(a.bottom, static_cast<int>(r) + 1); found = true; break;
                }
                if (!found) areas.push({name, c, static_cast<int>(r), c + 1, static_cast<int>(r) + 1});
            }
            ++c;
        }
        x.explicitCount = greater(x.explicitCount, c);
        y.explicitCount = greater(y.explicitCount, static_cast<int>(r) + 1);
    }
    x.high = x.explicitCount; y.high = y.explicitCount;
}

struct Line { StringView name; int n { 1 }; bool hasNumber { false }, span { false }, isAuto { true }; };
Line readLine(const Value* v)
{
    Line line;
    if (!v || v->isKeyword(Keyword::Auto)) return line;
    line.isAuto = false;
    const Value* parts = v->kind == ValueKind::List ? v->items() : v;
    u32 count = v->kind == ValueKind::List ? v->count : 1;
    for (u32 i = 0; i < count; ++i) {
        const Value& p = parts[i];
        if (p.isKeyword(Keyword::Span)) line.span = true;
        else if (p.kind == ValueKind::Integer) { line.n = bounded(p.integer); line.hasNumber = true; }
        else if (p.kind == ValueKind::Number) { line.n = p.number > limit ? limit : p.number < -limit ? -limit : static_cast<int>(p.number); line.hasNumber = true; }
        else if (p.kind == ValueKind::CustomIdent) line.name = p.text();
    }
    if (!line.n) line.n = 1;
    return line;
}

bool suffixed(StringView name, StringView prefix, StringView suffix)
{
    return name.length() == prefix.length() + suffix.length() && StringView(name.data(), prefix.length()) == prefix && StringView(name.data() + prefix.length(), suffix.length()) == suffix;
}
bool namedAt(const Axis& axis, const List<Area>& areas, bool horizontal, int i, StringView name)
{
    for (const Name& n : axis.names) if (n.line == i && n.text == name) return true;
    for (const Area& a : areas) {
        if (i == (horizontal ? a.x : a.y) && suffixed(name, a.name, "-start")) return true;
        if (i == (horizontal ? a.right : a.bottom) && suffixed(name, a.name, "-end")) return true;
    }
    return false;
}
int findNamed(const Axis& axis, const List<Area>& areas, bool horizontal, StringView name, int from, int direction, int count)
{
    for (int i = from; i >= -limit && i <= limit; i += direction) {
        if (i < 0 || i > axis.explicitCount || namedAt(axis, areas, horizontal, i, name))
            if (--count == 0) return i;
    }
    return direction > 0 ? limit : -limit;
}
int resolveLine(const Axis& axis, const List<Area>& areas, bool horizontal, const Line& line, bool end)
{
    if (line.isAuto || line.span) return automatic;
    if (line.name.isEmpty()) return bounded(line.n > 0 ? line.n - 1 : axis.explicitCount + line.n + 1);
    if (!line.hasNumber) {
        for (const Area& a : areas) if (a.name == line.name) return horizontal ? (end ? a.right : a.x) : (end ? a.bottom : a.y);
        StringView suffix = end ? StringView("-end") : StringView("-start");
        for (const Name& n : axis.names) if (suffixed(n.text, line.name, suffix)) return n.line;
    }
    return findNamed(axis, areas, horizontal, line.name, line.n > 0 ? 0 : axis.explicitCount, line.n > 0 ? 1 : -1, line.n > 0 ? line.n : -line.n);
}
void placement(Axis& axis, const List<Area>& areas, bool horizontal, const Value* start, const Value* end, int& pos, int& span)
{
    Line a = readLine(start), b = readLine(end);
    int s = resolveLine(axis, areas, horizontal, a, false), e = resolveLine(axis, areas, horizontal, b, true);
    span = greater(1, a.span ? a.n : b.span ? b.n : 1);
    if (s != automatic && e == automatic) e = b.span && !b.name.isEmpty() ? findNamed(axis, areas, horizontal, b.name, s + 1, 1, span) : bounded(s + span);
    if (e != automatic && s == automatic) s = a.span && !a.name.isEmpty() ? findNamed(axis, areas, horizontal, a.name, e - 1, -1, span) : bounded(e - span);
    if (s == automatic) return;
    if (e < s) { int tmp = s; s = e; e = tmp; }
    pos = lesser(s, limit - 1); span = greater(1, e - pos);
    axis.low = lesser(axis.low, pos); axis.high = greater(axis.high, pos + span);
}

class PlacementGrid {
public:
    bool vacant(int x, int y, int w, int h) const
    {
        if (x < -limit || y < -limit || x + w > limit || y + h > limit)
            return false;
        int first = x + limit;
        int last = first + w - 1;
        for (int r = y + limit; r < y + limit + h; ++r) {
            if (!m_rowSlots[r])
                continue;
            const Row& row = m_rows[m_rowSlots[r] - 1];
            for (int word = first / wordBits; word <= last / wordBits; ++word) {
                if (row.words[word] & mask(word, first, last))
                    return false;
            }
        }
        return true;
    }

    void mark(const Item& item)
    {
        int first = item.x + limit;
        int last = first + item.w - 1;
        for (int r = item.y + limit; r < item.y + limit + item.h; ++r) {
            if (!m_rowSlots[r]) {
                m_rows.emplace();
                m_rowSlots[r] = static_cast<u16>(m_rows.size());
            }
            Row& row = m_rows[m_rowSlots[r] - 1];
            for (int word = first / wordBits; word <= last / wordBits; ++word)
                row.words[word] |= mask(word, first, last);
        }
    }

private:
    static constexpr int wordBits = 32;
    struct Row { u32 words[extent / wordBits] {}; };

    static u32 mask(int word, int first, int last)
    {
        int offset = word * wordBits;
        int low = greater(0, first - offset);
        int high = lesser(wordBits - 1, last - offset);
        return (~u32(0) << low) & (~u32(0) >> (wordBits - 1 - high));
    }

    u16 m_rowSlots[extent] {};
    List<Row> m_rows;
};
bool hasKeyword(const Value* v, Keyword keyword)
{
    if (!v) return false;
    if (v->isKeyword(keyword)) return true;
    if (v->kind == ValueKind::List) for (u32 i = 0; i < v->count; ++i) if (v->items()[i].isKeyword(keyword)) return true;
    return false;
}

void placeItems(Box& box, Axis& x, Axis& y, List<Item>& items)
{
    const auto& style = box.computed().layout();
    List<Area> areas;
    readAreas(style.gridTemplateAreas.get(), x, y, areas);
    for (Box* child = box.firstChild; child; child = child->next) {
        if (child->isOutOfFlow() || child->has(kBoxOutsideMarker)) continue;
        Item item { child };
        const auto& l = child->computed().layout();
        placement(x, areas, true, l.gridColumnStart.get(), l.gridColumnEnd.get(), item.x, item.w);
        placement(y, areas, false, l.gridRowStart.get(), l.gridRowEnd.get(), item.y, item.h);
        items.push(item);
        usize index = items.size() - 1;
        while (index && items[index - 1].box->computed().layout().order > l.order) { items[index] = items[index - 1]; --index; }
        items[index] = item;
    }
    if (items.isEmpty())
        return;

    bool column = hasKeyword(style.gridAutoFlow.get(), Keyword::Column);
    bool dense = hasKeyword(style.gridAutoFlow.get(), Keyword::Dense);
    Axis& major = column ? x : y;
    Axis& minor = column ? y : x;
    PlacementGrid occupied;
    for (const Item& item : items) if (item.x != automatic && item.y != automatic) occupied.mark(item);
    List<int> lockedCursors;
    lockedCursors.resize(extent);
    for (int& cursor : lockedCursors) cursor = minor.low;
    for (Item& item : items) {
        int& a = column ? item.x : item.y; int& b = column ? item.y : item.x;
        int as = column ? item.w : item.h, bs = column ? item.h : item.w;
        if (a == automatic || b != automatic) continue;
        b = dense ? minor.low : lockedCursors[a + limit];
        while (b + bs <= limit && !occupied.vacant(column ? a : b, column ? b : a, item.w, item.h)) ++b;
        b = lesser(b, limit - bs); lockedCursors[a + limit] = b + bs; minor.high = greater(minor.high, b + bs); major.high = greater(major.high, a + as);
        occupied.mark(item);
    }
    for (const Item& item : items) minor.high = greater(minor.high, minor.low + (column ? item.h : item.w));
    int cursorA = major.low, cursorB = minor.low;
    for (Item& item : items) {
        int& a = column ? item.x : item.y; int& b = column ? item.y : item.x;
        int as = column ? item.w : item.h, bs = column ? item.h : item.w;
        if (a != automatic) continue;
        if (dense) { cursorA = major.low; cursorB = minor.low; }
        if (b != automatic) {
            if (b < cursorB) ++cursorA;
            cursorB = b;
            while (cursorA + as <= limit && !occupied.vacant(column ? cursorA : b, column ? b : cursorA, item.w, item.h)) ++cursorA;
            a = lesser(cursorA, limit - as);
        } else {
            while (cursorA + as <= limit) {
                if (cursorB + bs > minor.high) { cursorB = minor.low; ++cursorA; continue; }
                if (occupied.vacant(column ? cursorA : cursorB, column ? cursorB : cursorA, item.w, item.h)) break;
                ++cursorB;
            }
            a = lesser(cursorA, limit - as); b = lesser(cursorB, limit - bs);
        }
        major.high = greater(major.high, a + as); minor.high = greater(minor.high, b + bs);
        occupied.mark(item);
    }
}

void materialize(Axis& axis, const List<Item>& items, bool horizontal)
{
    for (int i = axis.low; i < axis.high; ++i) {
        Track t;
        if (i >= 0 && i < static_cast<int>(axis.explicitTracks.size())) t = axis.explicitTracks[i];
        else if (i < 0 || i >= axis.explicitCount) {
            const Value* v = axis.implicit;
            if (v && v->kind == ValueKind::List && v->count) {
                int count = static_cast<int>(v->count), index = i < 0 ? i : i - axis.explicitCount;
                v = v->items() + (index % count + count) % count;
            }
            if (v) t = makeTrack(*v, false);
        }
        t.collapsed = t.autoFit;
        if (t.collapsed) for (const Item& item : items) {
            int start = horizontal ? item.x : item.y, size = horizontal ? item.w : item.h;
            if (start <= i && i < start + size) { t.collapsed = false; break; }
        }
        if (t.collapsed) { t.minFixed = t.maxFixed = true; axis.tracks.push(t); continue; }
        t.minFixed = fixed(t.min, axis.available, t.base);
        t.maxFixed = !t.fit && fixed(t.max, axis.available, t.cap);
        if (t.fit && !fixed(t.max, axis.available, t.cap)) t.cap = LayoutUnit::max();
        if (!t.fit && !t.maxFixed) t.cap = LayoutUnit::max();
        t.cap = maxUnit(t.cap, t.base);
        if (t.max.kind == ValueKind::Dimension && t.max.unit == Unit::Fr) t.fraction = t.max.number;
        t.preferred = t.base;
        if (t.maxFixed) t.preferred = t.cap;
        axis.tracks.push(t);
    }
}
LayoutUnit between(const Axis& axis, int i)
{
    return i > 0 && !axis.tracks[i].collapsed && !axis.tracks[i - 1].collapsed ? axis.gap : LayoutUnit();
}
LayoutUnit sum(const Axis& axis, int start, int count, bool preferred = false)
{
    LayoutUnit size;
    for (int i = start; i < start + count; ++i) {
        size += preferred ? axis.tracks[i].preferred : axis.tracks[i].base;
        if (i > start) size += between(axis, i);
    }
    return size;
}
void growSpan(Axis& axis, int start, int count, LayoutUnit target, bool preferred)
{
    LayoutUnit remaining = target - sum(axis, start, count, preferred);
    while (remaining > LayoutUnit()) {
        int eligible = 0;
        for (int i = start; i < start + count; ++i) {
            Track& t = axis.tracks[i];
            if (preferred ? !t.maxFixed && t.preferred < t.cap : !t.minFixed && t.base < t.cap) ++eligible;
        }
        if (!eligible) break;
        LayoutUnit share = maxUnit(LayoutUnit::fromRaw(1), remaining / eligible);
        for (int i = start; i < start + count && remaining > LayoutUnit(); ++i) {
            Track& t = axis.tracks[i];
            LayoutUnit& size = preferred ? t.preferred : t.base;
            if (preferred ? t.maxFixed : t.minFixed) continue;
            LayoutUnit delta = minUnit(remaining, minUnit(share, positive(t.cap - size)));
            size += delta; remaining -= delta;
            t.preferred = maxUnit(t.preferred, t.base);
        }
    }
}
void contributions(Axis& axis, List<Item>& items, LayoutContext& context, bool columns, bool horizontal)
{
    int largestSpan = 0;
    for (const Item& item : items) largestSpan = greater(largestSpan, columns ? item.w : item.h);
    for (int span = 1; span <= largestSpan; ++span) for (Item& item : items) {
        int count = columns ? item.w : item.h;
        if (count != span) continue;
        int start = (columns ? item.x : item.y) - axis.low;
        LayoutUnit minimum, maximum;
        if (horizontal) {
            IntrinsicSizes sizes = intrinsicSizes(*item.box, context);
            BoxStrut saved = item.box->margin;
            resolveMargins(*item.box, LayoutUnit());
            minimum = sizes.minimum + item.box->margin.horizontal(); maximum = sizes.maximum + item.box->margin.horizontal();
            const auto& minWidth = item.box->computed().box().minWidth;
            bool autoMinimum = count == 1 && axis.tracks[start].min.isKeyword(Keyword::Auto);
            if (autoMinimum && (item.box->has(kBoxClipsOverflow) || !minWidth.isAuto())) {
                BoxStrut savedBorder = item.box->border, savedPadding = item.box->padding;
                resolveBorderAndPadding(*item.box, LayoutUnit());
                LayoutUnit minBox = borderPaddingWidth(*item.box);
                if (!minWidth.isKeyword() && !minWidth.hasPercent()) minBox = specifiedToBorderBox(*item.box, resolveLength(minWidth, LayoutUnit()), true);
                minimum = minUnit(minimum, minBox + item.box->margin.horizontal());
                item.box->border = savedBorder; item.box->padding = savedPadding;
            }
            item.box->margin = saved;
            minimum = maxUnit(minimum, item.baselineWidth);
            maximum = maxUnit(maximum, item.baselineWidth);
        } else minimum = maximum = item.measuredHeight;
        if (count == 1) {
            Track& t = axis.tracks[start];
            if (t.fit) t.cap = maxUnit(t.cap, minimum);
            if (t.min.isKeyword(Keyword::MaxContent)) minimum = maximum;
            if (t.max.isKeyword(Keyword::MinContent)) maximum = minimum;
        }
        growSpan(axis, start, count, minimum, false);
        growSpan(axis, start, count, maximum, true);
    }
}
Keyword alignment(const style::TreeRef& tree, Keyword fallback = Keyword::Normal)
{
    const Value* v = tree.get();
    if (!v) return fallback;
    if (v->isKeyword()) return v->keywordValue();
    if (v->kind == ValueKind::List) for (u32 i = v->count; i; --i) if (v->items()[i - 1].isKeyword()) return v->items()[i - 1].keywordValue();
    return fallback;
}
void finishAxis(Axis& axis, Keyword align, bool rtl, bool minimumOnly = false)
{
    int count = static_cast<int>(axis.tracks.size());
    LayoutUnit free = axis.available.isIndefinite() ? LayoutUnit() : positive(axis.available - sum(axis, 0, count));
    if (!minimumOnly) {
        if (axis.available.isIndefinite()) {
            double flex = 0;
            for (Track& t : axis.tracks) if (t.fraction > 0) {
                double candidate = static_cast<double>(t.preferred.toFloat()) / t.fraction;
                if (candidate > flex) flex = candidate;
            }
            for (Track& t : axis.tracks) t.base = t.fraction > 0 ? maxUnit(t.base, boundedSize(flex * t.fraction)) : t.preferred;
        } else {
            while (free > LayoutUnit()) {
                int eligible = 0;
                for (const Track& t : axis.tracks) if (!t.fraction && t.base < t.preferred) ++eligible;
                if (!eligible) break;
                LayoutUnit share = maxUnit(LayoutUnit::fromRaw(1), free / eligible);
                for (Track& t : axis.tracks) if (!t.fraction && t.base < t.preferred) {
                    LayoutUnit delta = minUnit(free, minUnit(share, t.preferred - t.base)); t.base += delta; free -= delta;
                }
            }
            for (int pass = 0; pass < count; ++pass) {
                double fractions = 0; LayoutUnit room = axis.available - sum(axis, 0, count);
                for (Track& t : axis.tracks) if (t.fraction > 0) { fractions += t.fraction; room += t.base; }
                if (!fractions || room <= LayoutUnit()) break;
                double unit = room.toFloat() / (fractions < 1 ? 1 : fractions);
                bool froze = false;
                for (Track& t : axis.tracks) if (t.fraction > 0 && t.base.toFloat() > unit * t.fraction) { t.fraction = 0; froze = true; }
                if (froze) continue;
                double cumulative = 0;
                LayoutUnit rounded;
                for (Track& t : axis.tracks) if (t.fraction > 0) {
                    cumulative += unit * t.fraction;
                    LayoutUnit next = boundedSize(cumulative);
                    t.base = maxUnit(t.base, next - rounded);
                    rounded = next;
                }
                break;
            }
            free = positive(axis.available - sum(axis, 0, count));
            if (align == Keyword::Normal || align == Keyword::Stretch) {
                int eligible = 0;
                for (const Track& t : axis.tracks) if (!t.collapsed && t.max.isKeyword(Keyword::Auto)) ++eligible;
                for (Track& t : axis.tracks) if (eligible && !t.collapsed && t.max.isKeyword(Keyword::Auto)) { LayoutUnit part = free / eligible--; t.base += part; free -= part; }
            }
        }
    }
    axis.used = sum(axis, 0, count);
    free = axis.available.isIndefinite() ? LayoutUnit() : axis.available - axis.used;
    int active = 0; for (const Track& t : axis.tracks) if (!t.collapsed) ++active;
    LayoutUnit cursor, extra;
    if (align == Keyword::Center) cursor = free / 2;
    else if (align == Keyword::End || align == Keyword::FlexEnd || (align == Keyword::Right && !rtl) || (align == Keyword::Left && rtl)) cursor = free;
    else if (free > LayoutUnit() && active) {
        if (align == Keyword::SpaceBetween && active > 1) extra = free / (active - 1);
        else if (align == Keyword::SpaceAround) { extra = free / active; cursor = extra / 2; }
        else if (align == Keyword::SpaceEvenly) { extra = free / (active + 1); cursor = extra; }
    }
    bool seen = false;
    for (int i = 0; i < count; ++i) {
        Track& t = axis.tracks[i]; cursor += between(axis, i);
        if (!t.collapsed && seen) cursor += extra;
        t.offset = cursor; cursor += t.base; if (!t.collapsed) seen = true;
    }
}
LayoutUnit areaSize(const Axis& a, int start, int span)
{
    int first = start - a.low, last = first + span - 1;
    return a.tracks[last].offset + a.tracks[last].base - a.tracks[first].offset;
}
Keyword selfAlignment(const style::TreeRef& own, const style::TreeRef& parent, bool replaced)
{
    Keyword align = alignment(own, Keyword::Auto);
    if (align == Keyword::Auto) align = alignment(parent);
    if (align == Keyword::Normal || align == Keyword::Legacy || align == Keyword::Auto) align = replaced ? Keyword::Start : Keyword::Stretch;
    return align;
}
LayoutUnit itemOffset(LayoutUnit free, bool autoStart, bool autoEnd, LayoutUnit& start, LayoutUnit& end, Keyword align, bool rtl)
{
    if (autoStart || autoEnd) {
        if (free > LayoutUnit()) {
            if (autoStart) start += autoEnd ? free / 2 : free;
            if (autoEnd) end += autoStart ? free - free / 2 : free;
        }
        return start;
    }
    if (align == Keyword::Center) return start + free / 2;
    if (align == Keyword::Right || (rtl && align == Keyword::Stretch) || (!rtl && (align == Keyword::End || align == Keyword::SelfEnd || align == Keyword::FlexEnd)) || (rtl && (align == Keyword::Start || align == Keyword::SelfStart || align == Keyword::FlexStart))) return start + free;
    return start;
}
void measureItem(Item& item, LayoutContext& context, const Box& container, LayoutUnit width, LayoutUnit height)
{
    Box& child = *item.box;
    const auto& l = child.computed().layout(); const auto& s = child.computed().surround();
    Keyword justify = selfAlignment(l.justifySelf, container.computed().layout().justifyItems, child.kind == BoxKind::Replaced);
    Keyword align = selfAlignment(l.alignSelf, container.computed().layout().alignItems, child.kind == BoxKind::Replaced || aspectRatioOf(child) > 0);
    const WritingAxes axes(container.computed());
    if (axes.vertical) {
        const Keyword swap = align;
        align = justify;
        justify = swap;
    }
    const LayoutUnit basis = axes.inlineSize(width, height);
    if (child.kind == BoxKind::Replaced) { layoutFormattingRoot(child, context, width, height, true); return; }
    resolveBorderAndPadding(child, basis); resolveMargins(child, basis);
    LayoutUnit usedWidth, usedHeight = LayoutUnit::indefinite();
    if (!resolveUsedWidth(child, context, width, usedWidth)) {
        if (ratioUsedWidth(child, context, height, usedWidth)) usedWidth = clampBorderBoxWidth(child, usedWidth, width);
        else if (justify == Keyword::Stretch && !s.marginLeft.isAuto() && !s.marginRight.isAuto()) usedWidth = clampBorderBoxWidth(child, width - child.margin.horizontal(), width);
        else usedWidth = shrinkToFit(child, context, width);
    }
    if (!height.isIndefinite() && !resolveBorderBoxHeight(child, height, usedHeight) && align == Keyword::Stretch && !s.marginTop.isAuto() && !s.marginBottom.isAuto())
        usedHeight = clampBorderBoxHeight(child, height - child.margin.vertical(), height);
    layoutWithSize(child, context, usedWidth, usedHeight, height);
}
}

IntrinsicSizes gridIntrinsicSizes(Box& box, LayoutContext& context)
{
    Axis x, y; List<Item> items; const auto& l = box.computed().layout();
    initAxis(x, l.gridTemplateColumns, l.gridAutoColumns, LayoutUnit::indefinite(), l.columnGap);
    initAxis(y, l.gridTemplateRows, l.gridAutoRows, LayoutUnit::indefinite(), l.rowGap);
    const WritingAxes axes(box.computed());
    placeItems(box, x, y, items);
    Axis& physicalWidth = axes.vertical ? y : x;
    materialize(physicalWidth, items, !axes.vertical);
    contributions(physicalWidth, items, context, !axes.vertical, true);
    LayoutUnit minimum = sum(physicalWidth, 0, static_cast<int>(physicalWidth.tracks.size()));
    finishAxis(physicalWidth, Keyword::Start, axes.xReverse());
    return { minimum, maxUnit(minimum, physicalWidth.used) };

}

void layoutGrid(Box& box, LayoutContext& context, LayoutUnit containingHeight, LayoutUnit fixedHeight)
{
    const auto& l = box.computed().layout();
    LayoutUnit width = positive(box.contentWidth()), height = fixedHeight;
    const bool ownHeight = height.isIndefinite() && resolveOwnHeight(box, context, containingHeight, height);
    if (!height.isIndefinite()) height = positive(height - borderPaddingHeight(box));
    const WritingAxes axes(box.computed());
    Axis x, y;
    List<Item> items;
    initAxis(x, l.gridTemplateColumns, l.gridAutoColumns, axes.inlineSize(width, height), l.columnGap);
    initAxis(y, l.gridTemplateRows, l.gridAutoRows, axes.blockSize(width, height), l.rowGap);
    placeItems(box, x, y, items);
    Axis& physicalWidth = axes.vertical ? y : x;
    Axis& physicalHeight = axes.vertical ? x : y;
    materialize(physicalWidth, items, !axes.vertical);
    contributions(physicalWidth, items, context, !axes.vertical, true);
    finishAxis(physicalWidth, alignment(axes.vertical ? l.alignContent : l.justifyContent), axes.xReverse());
    usize pending = context.outOfFlow.size();
    for (Item& item : items) {
        const auto areaWidth = axes.vertical ? areaSize(y, item.y, item.h) : areaSize(x, item.x, item.w);
        measureItem(item, context, box, areaWidth, LayoutUnit::indefinite());
        item.measuredHeight = item.box->marginBoxHeight();
        LayoutUnit baseline = firstLineBaseline(*item.box);
        item.measuredBaseline = item.box->margin.top + (baseline.isIndefinite() ? item.box->height : baseline);
    }
    context.outOfFlow.resize(pending);
    List<LayoutUnit> baselineAbove, baselineBelow;
    if (!axes.vertical) {
        baselineAbove.resize(y.high - y.low);
        baselineBelow.resize(y.high - y.low);
        for (const Item& item : items) {
            const auto& cl = item.box->computed().layout();
            if (item.h != 1 || selfAlignment(cl.alignSelf, l.alignItems, false) != Keyword::Baseline) continue;
            int r = item.y - y.low;
            baselineAbove[r] = maxUnit(baselineAbove[r], item.measuredBaseline);
            baselineBelow[r] = maxUnit(baselineBelow[r], item.measuredHeight - item.measuredBaseline);
        }
        for (Item& item : items) {
            if (item.h == 1 && selfAlignment(item.box->computed().layout().alignSelf, l.alignItems, false) == Keyword::Baseline)
                item.measuredHeight = maxUnit(item.measuredHeight, baselineAbove[item.y - y.low] + baselineBelow[item.y - y.low]);
        }
    }
    auto sizeHeightTracks = [&] {
        materialize(physicalHeight, items, axes.vertical);
        contributions(physicalHeight, items, context, axes.vertical, false);
        finishAxis(physicalHeight, alignment(axes.vertical ? l.justifyContent : l.alignContent), axes.yReverse());
    };
    sizeHeightTracks();
    box.height = clampBorderBoxHeight(box, (height.isIndefinite() || (ownHeight && physicalHeight.used > height && ratioHeightGrows(box, containingHeight)) ? physicalHeight.used : height) + borderPaddingHeight(box), containingHeight);
    if (height.isIndefinite()) {
        const auto& gap = axes.vertical ? l.columnGap : l.rowGap;
        LayoutUnit finalHeight = positive(box.contentHeight());
        bool cyclic = gap.hasPercent();
        for (const Track& t : physicalHeight.tracks) {
            LayoutUnit ignored;
            if ((!t.minFixed && fixed(t.min, finalHeight, ignored)) || (!t.maxFixed && !t.fit && fixed(t.max, finalHeight, ignored))) cyclic = true;
        }
        if (cyclic || finalHeight != physicalHeight.used) {
            physicalHeight.available = finalHeight;
            physicalHeight.gap = gapFor(gap, finalHeight);
            physicalHeight.tracks.clear();
            sizeHeightTracks();
        }
    }
    height = positive(box.contentHeight());
    List<LayoutUnit> verticalStart[2], verticalEnd[2];
    const auto verticalBaselineGroup = [&](const Item& item) -> int {
        const auto& style = item.box->computed();
        if (item.h != 1 || style.surround().marginLeft.isAuto() || style.surround().marginRight.isAuto())
            return -1;
        const auto& own = style.layout().alignSelf;
        if (selfAlignment(own, l.alignItems, false) != Keyword::Baseline)
            return -1;
        const auto* value = alignment(own, Keyword::Auto) == Keyword::Auto ? l.alignItems.get() : own.get();
        return value && value->kind == ValueKind::List && value->count > 1
            && value->items()[0].isKeyword(Keyword::Last);
    };
    const auto baselineFromEdge = [&](const Box& child, bool last) {
        auto baseline = verticalLineBaseline(child, last);
        if (baseline.isIndefinite())
            baseline = child.width / 2;
        const bool reverse = axes.xReverse() != last;
        return reverse ? child.margin.right + child.width - baseline : child.margin.left + baseline;
    };
    const auto measureVerticalBaselines = [&] {
        bool grow = false;
        for (unsigned i = 0; i < 2; ++i) {
            verticalStart[i].clear();
            verticalStart[i].resize(y.high - y.low);
            verticalEnd[i].clear();
            verticalEnd[i].resize(y.high - y.low);
        }
        const usize queued = context.outOfFlow.size();
        for (Item& item : items) {
            const int group = verticalBaselineGroup(item);
            if (group < 0)
                continue;
            measureItem(item, context, box, areaSize(y, item.y, item.h), areaSize(x, item.x, item.w));
            const int track = item.y - y.low;
            const auto baseline = baselineFromEdge(*item.box, group);
            verticalStart[group][track] = maxUnit(verticalStart[group][track], baseline);
            verticalEnd[group][track] = maxUnit(verticalEnd[group][track], item.box->marginBoxWidth() - baseline);
        }
        context.outOfFlow.resize(queued);
        for (Item& item : items) {
            const int group = verticalBaselineGroup(item);
            if (group < 0)
                continue;
            const int track = item.y - y.low;
            item.baselineWidth = verticalStart[group][track] + verticalEnd[group][track];
            grow |= !y.tracks[track].minFixed && item.baselineWidth > y.tracks[track].base;
        }
        return grow;
    };
    if (axes.vertical && measureVerticalBaselines()) {
        physicalWidth.tracks.clear();
        materialize(physicalWidth, items, false);
        contributions(physicalWidth, items, context, false, true);
        finishAxis(physicalWidth, alignment(l.alignContent), axes.xReverse());
        measureVerticalBaselines();
    }
    LayoutUnit left = box.border.left + box.padding.left, top = box.border.top + box.padding.top;
    for (Item& item : items) {
        Box& child = *item.box;
        const LayoutUnit inlineSize = areaSize(x, item.x, item.w), blockSize = areaSize(y, item.y, item.h);
        const LayoutUnit w = axes.vertical ? blockSize : inlineSize;
        const LayoutUnit h = axes.vertical ? inlineSize : blockSize;
        measureItem(item, context, box, w, h);
        const auto& cl = child.computed().layout(); const auto& s = child.computed().surround();
        bool ml = s.marginLeft.isAuto(), mr = s.marginRight.isAuto(), mt = s.marginTop.isAuto(), mb = s.marginBottom.isAuto();
        Keyword justify = selfAlignment(cl.justifySelf, l.justifyItems, child.kind == BoxKind::Replaced);
        Keyword align = selfAlignment(cl.alignSelf, l.alignItems, child.kind == BoxKind::Replaced);
        auto withSelfDirection = [](Keyword value, bool containerReverse, bool childReverse) {
            if (value != Keyword::SelfStart && value != Keyword::SelfEnd)
                return value;
            return ((containerReverse != childReverse) != (value == Keyword::SelfEnd)) ? Keyword::End : Keyword::Start;
        };
        const WritingAxes childAxes(child.computed());
        const auto alignX = withSelfDirection(axes.vertical ? align : justify, axes.xReverse(), childAxes.xReverse());
        const auto alignY = withSelfDirection(axes.vertical ? justify : align, axes.yReverse(), childAxes.yReverse());
        LayoutUnit dx = itemOffset(w - child.marginBoxWidth(), ml, mr, child.margin.left, child.margin.right, alignX, axes.xReverse());
        LayoutUnit dy = itemOffset(h - child.marginBoxHeight(), mt, mb, child.margin.top, child.margin.bottom, alignY, axes.yReverse());
        if (axes.vertical) {
            const int group = verticalBaselineGroup(item);
            if (group >= 0) {
                const auto shift = verticalStart[group][item.y - y.low] - baselineFromEdge(child, group);
                const bool reverse = axes.xReverse() != (group != 0);
                dx = reverse ? w - child.width - child.margin.right - shift : child.margin.left + shift;
            }
        }
        if (!axes.vertical && item.h == 1 && !mt && !mb && align == Keyword::Baseline) {
            LayoutUnit baseline = firstLineBaseline(child);
            dy = baselineAbove[item.y - y.low] - (baseline.isIndefinite() ? child.height : baseline);
        }
        const LayoutUnit column = x.tracks[item.x - x.low].offset, row = y.tracks[item.y - y.low].offset;
        const LayoutUnit offsetX = axes.vertical ? row : column, offsetY = axes.vertical ? column : row;
        child.x = left + (axes.xReverse() ? width - offsetX - w : offsetX) + dx;
        child.y = top + (axes.yReverse() ? height - offsetY - h : offsetY) + dy;
        applyRelativeOffset(child, w, h);
    }
    List<Area> areas;
    Axis areaColumns, areaRows;
    readAreas(l.gridTemplateAreas.get(), areaColumns, areaRows, areas);
    for (Box* child = box.firstChild; child; child = child->next) if (child->isOutOfFlow()) {
        child->staticX = axes.xReverse() ? left + width : left;
        child->staticY = axes.yReverse() ? top + height : top;
        if (box.has(kBoxPositionedContainer) && !child->has(kBoxFixed)) {
            const auto& cl = child->computed().layout();
            LayoutUnit starts[2], ends[2];
            for (int dimension = 0; dimension < 2; ++dimension) {
                bool horizontal = dimension == 0;
                const Axis& axis = horizontal ? x : y;
                Line start = readLine(horizontal ? cl.gridColumnStart.get() : cl.gridRowStart.get());
                Line end = readLine(horizontal ? cl.gridColumnEnd.get() : cl.gridRowEnd.get());
                int a = resolveLine(axis, areas, horizontal, start, false);
                int b = resolveLine(axis, areas, horizontal, end, true);
                if (a != automatic && end.span) b = end.name.isEmpty() ? bounded(a + end.n) : findNamed(axis, areas, horizontal, end.name, a + 1, 1, end.n);
                if (b != automatic && start.span) a = start.name.isEmpty() ? bounded(b - start.n) : findNamed(axis, areas, horizontal, start.name, b - 1, -1, start.n);
                if (a != automatic && b != automatic && a > b) { int tmp = a; a = b; b = tmp; }
                const bool physicalX = horizontal != axes.vertical;
                const bool reverse = physicalX ? axes.xReverse() : axes.yReverse();
                const LayoutUnit content = physicalX ? width : height;
                const LayoutUnit paddingStart = physicalX ? (reverse ? box.padding.right : box.padding.left) :
                    (reverse ? box.padding.bottom : box.padding.top);
                const LayoutUnit paddingEnd = physicalX ? (reverse ? box.padding.left : box.padding.right) :
                    (reverse ? box.padding.top : box.padding.bottom);
                LayoutUnit from = -paddingStart, to = content + paddingEnd;
                if (!axis.tracks.isEmpty() && a >= axis.low && a <= axis.high)
                    from = a == axis.high ? axis.tracks.last().offset + axis.tracks.last().base : axis.tracks[a - axis.low].offset;
                if (!axis.tracks.isEmpty() && b >= axis.low && b <= axis.high)
                    to = b == axis.low ? axis.tracks[0].offset : axis.tracks[b - axis.low - 1].offset + axis.tracks[b - axis.low - 1].base;
                const int physicalIndex = physicalX ? 0 : 1;
                starts[physicalIndex] = reverse ? content - to : from;
                ends[physicalIndex] = reverse ? content - from : to;
            }
            LayoutRect rect { left + starts[0], top + starts[1], positive(ends[0] - starts[0]), positive(ends[1] - starts[1]) };
            context.gridContainingBlocks.set(child, rect);
            child->staticX = axes.xReverse() ? rect.right() : rect.x;
            child->staticY = axes.yReverse() ? rect.bottom() : rect.y;
        }
        queueOutOfFlow(*child, context);
    }
    if (box.has(kBoxPositionedContainer)) layoutOutOfFlowDescendants(box, context);
}
}
