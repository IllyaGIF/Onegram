#include "layout/algorithms.h"
#include "layout/box_model.h"
#include "style/computed_value.h"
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
LayoutUnit specifiedSize(double n) { return n > 0 ? LayoutUnit::fromFloatTruncated(static_cast<float>(n)) : LayoutUnit(); }
LayoutUnit gapFor(const Length& gap, LayoutUnit basis) { return basis.isIndefinite() && gap.hasPercent() ? LayoutUnit() : positive(resolveLength(gap, basis)); }

bool fixed(const Value& v, LayoutUnit basis, LayoutUnit& result)
{
    if (v.kind == ValueKind::Dimension && v.unit == Unit::Px) {
        result = specifiedSize(v.number);
        return true;
    }
    if (v.kind == ValueKind::Dimension && v.unit == Unit::Percent && !basis.isIndefinite()) {
        result = specifiedSize(static_cast<double>(basis.toFloat()) * v.number / 100);
        return true;
    }
    if (v.kind == ValueKind::Calc) {
        const auto* calc = static_cast<const css::CalcValue*>(v.pointer);
        if (!calc->hasPercent || !basis.isIndefinite()) {
            result = specifiedSize(style::evaluateCalcNode(calc->root, basis.isIndefinite() ? 0 : basis.toFloat()));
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
struct Area { StringView name; int x, y, right, bottom; bool columns { true }, rows { true }; };
struct Axis {
    List<Track> explicitTracks, tracks;
    List<Name> names;
    const Value* implicit { nullptr };
    LayoutUnit available, gap, used;
    int low { 0 }, high { 0 }, explicitCount { 0 };
    bool inherited { false };
    int lineLimit() const { return inherited ? explicitCount : limit; }
};
struct Item {
    Box* box;
    int x { automatic }, y { automatic }, w { 1 }, h { 1 };
    LayoutUnit measuredHeight {}, measuredBaseline {}, baselineWidth {}, transferredWidth { LayoutUnit::indefinite() }, extra {};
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

const Value* subgridOf(const Value* v)
{
    const Value* first = v && v->kind == ValueKind::List && v->count ? v->items() : v;
    return first && first->isKeyword(Keyword::Subgrid) ? v : nullptr;
}

void initAxis(Axis& a, const style::TreeRef& templ, const style::TreeRef& implicit, LayoutUnit available, const Length& gap)
{
    a.available = available; a.gap = gapFor(gap, available); a.implicit = implicit.get();
    const Value* v = subgridOf(templ.get()) ? nullptr : templ.get();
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
        if (!(horizontal ? a.columns : a.rows)) continue;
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
        for (const Area& a : areas) if (a.name == line.name && (horizontal ? a.columns : a.rows)) return horizontal ? (end ? a.right : a.x) : (end ? a.bottom : a.y);
        StringView suffix = end ? StringView("-end") : StringView("-start");
        for (const Name& n : axis.names) if (suffixed(n.text, line.name, suffix)) return n.line;
    }
    return findNamed(axis, areas, horizontal, line.name, line.n > 0 ? 0 : axis.explicitCount, line.n > 0 ? 1 : -1, line.n > 0 ? line.n : -line.n);
}
void placement(Axis& axis, const List<Area>& areas, bool horizontal, const Value* start, const Value* end, int& pos, int& span, int naturalSpan = 1)
{
    Line a = readLine(start), b = readLine(end);
    int s = resolveLine(axis, areas, horizontal, a, false), e = resolveLine(axis, areas, horizontal, b, true);
    span = lesser(greater(1, a.span ? a.n : b.span ? b.n : naturalSpan), greater(1, axis.lineLimit()));
    if (s != automatic && e == automatic) e = b.span && !b.name.isEmpty() ? findNamed(axis, areas, horizontal, b.name, s + 1, 1, span) : bounded(s + span);
    if (e != automatic && s == automatic) s = a.span && !a.name.isEmpty() ? findNamed(axis, areas, horizontal, a.name, e - 1, -1, span) : bounded(e - span);
    if (s == automatic) return;
    if (e < s) { int tmp = s; s = e; e = tmp; }
    if (axis.inherited) {
        s = greater(0, lesser(s, axis.explicitCount));
        e = greater(0, lesser(e, axis.explicitCount));
        if (s == e) s = lesser(s, axis.explicitCount - 1);
    }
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

bool columnsRun(const Box& box, bool horizontally) { return horizontally != WritingAxes(box.computed()).vertical; }
bool reversed(const Box& box, bool horizontally)
{
    const WritingAxes axes(box.computed());
    return horizontally ? axes.xReverse() : axes.yReverse();
}
const Value* subgridOf(const Box& box, bool columns)
{
    if (box.kind != BoxKind::Grid)
        return nullptr;
    const auto& l = box.computed().layout();
    return subgridOf((columns ? l.gridTemplateColumns : l.gridTemplateRows).get());
}
bool inheritsTracks(const Box& box, bool columns)
{
    return subgridOf(box, columns) && box.parent && box.parent->kind == BoxKind::Grid && !box.isOutOfFlow()
        && !containsLayout(box.computed().box()) && box.computed().box().containerType != Keyword::Size && box.computed().box().containerType != Keyword::InlineSize;
}
bool inheritsAlong(const Box& box, bool horizontally) { return inheritsTracks(box, columnsRun(box, horizontally)); }
InheritedTracks& inheritedTracks(Box& box, bool horizontally)
{
    GridBox& grid = static_cast<GridBox&>(box);
    return horizontally ? grid.inheritedWidths : grid.inheritedHeights;
}
const Length& gapAlong(const Box& box, bool columns)
{
    const auto& l = box.computed().layout();
    return columns ? l.columnGap : l.rowGap;
}
LayoutUnit gapAlong(const Box& box, bool horizontally, LayoutUnit basis)
{
    const Box* source = &box;
    while (inheritsAlong(*source, horizontally) && gapAlong(*source, columnsRun(*source, horizontally)).isKeyword())
        source = source->parent;
    return gapFor(gapAlong(*source, columnsRun(*source, horizontally)), source == &box ? basis : LayoutUnit::indefinite());
}
int naturalSpan(const Box& box, bool columns)
{
    const Value* v = inheritsTracks(box, columns) ? subgridOf(box, columns) : nullptr;
    if (!v || v->kind != ValueKind::List)
        return 1;
    int lines = 0;
    for (u32 i = 1; i < v->count; ++i) {
        const Value& entry = v->items()[i];
        if (lineNames(entry)) ++lines;
        else if (entry.kind == ValueKind::Function && entry.count > 1 && entry.items()[0].kind == ValueKind::Integer)
            lines += greater(1, bounded(entry.items()[0].integer)) * static_cast<int>(entry.count - 1);
    }
    return greater(1, bounded(lines) - 1);
}
void nameLines(Axis& axis, const Value* v)
{
    if (!v || v->kind != ValueKind::List)
        return;
    const int lines = axis.explicitCount + 1;
    int named = 0, line = 0;
    for (u32 i = 1; i < v->count; ++i) {
        const Value& entry = v->items()[i];
        if (lineNames(entry)) ++named;
        else if (entry.items()[0].kind == ValueKind::Integer) named += greater(1, bounded(entry.items()[0].integer)) * static_cast<int>(entry.count - 1);
    }
    const auto name = [&](const Value& names) {
        for (u32 i = 0; i < names.count && line < lines; ++i) axis.names.push({ names.items()[i].text(), line });
        ++line;
    };
    for (u32 i = 1; i < v->count && line < lines; ++i) {
        const Value& entry = v->items()[i];
        if (lineNames(entry)) { name(entry); continue; }
        const int pattern = static_cast<int>(entry.count) - 1;
        const int repetitions = entry.items()[0].kind == ValueKind::Integer ? greater(1, bounded(entry.items()[0].integer)) : greater(0, lines - named) / pattern;
        for (int repetition = 0; repetition < repetitions && line < lines; ++repetition)
            for (int j = 1; j <= pattern; ++j) name(entry.items()[j]);
    }
}
void prepareAxis(Axis& axis, Box& box, bool columns, LayoutUnit available)
{
    const auto& l = box.computed().layout();
    initAxis(axis, columns ? l.gridTemplateColumns : l.gridTemplateRows, columns ? l.gridAutoColumns : l.gridAutoRows, available, columns ? l.columnGap : l.rowGap);
    if (!inheritsTracks(box, columns))
        return;
    const bool horizontally = columnsRun(box, true) == columns;
    axis.inherited = true;
    axis.explicitCount = axis.high = greater(1, inheritedTracks(box, horizontally).span);
    axis.gap = gapAlong(box, horizontally, available);
    nameLines(axis, subgridOf(box, columns));
}
void addInheritedNames(Axis& axis, List<Area>& areas, Box& box, bool columns)
{
    if (!axis.inherited)
        return;
    Box& parent = *box.parent;
    const bool horizontally = columnsRun(box, true) == columns, parentColumns = columnsRun(parent, horizontally);
    const int line = inheritedTracks(box, horizontally).line, span = axis.explicitCount;
    const bool mirrored = reversed(box, horizontally) != reversed(parent, horizontally);
    Axis outer, other;
    List<Area> outerAreas;
    prepareAxis(outer, parent, parentColumns, positive(horizontally ? parent.contentWidth() : parent.contentHeight()));
    readAreas(parent.computed().layout().gridTemplateAreas.get(), parentColumns ? outer : other, parentColumns ? other : outer, outerAreas);
    addInheritedNames(outer, outerAreas, parent, parentColumns);
    for (const Name& name : outer.names) {
        const int own = name.line - line;
        if (own >= 0 && own <= span) axis.names.push({ name.text, mirrored ? span - own : own });
    }
    for (const Area& area : outerAreas) {
        if (!(parentColumns ? area.columns : area.rows)) continue;
        int first = greater(0, (parentColumns ? area.x : area.y) - line), last = lesser(span, (parentColumns ? area.right : area.bottom) - line);
        if (first >= last) continue;
        if (mirrored) { const int start = span - last; last = span - first; first = start; }
        areas.push({ area.name, first, first, last, last, columns, !columns });
    }
}

void placeItems(Box& box, Axis& x, Axis& y, List<Item>& items)
{
    const auto& style = box.computed().layout();
    List<Area> areas;
    const int inheritedColumns = x.explicitCount, inheritedRows = y.explicitCount;
    readAreas(style.gridTemplateAreas.get(), x, y, areas);
    if (x.inherited) x.explicitCount = x.high = inheritedColumns;
    if (y.inherited) y.explicitCount = y.high = inheritedRows;
    addInheritedNames(x, areas, box, true);
    addInheritedNames(y, areas, box, false);
    for (Box* child = box.firstChild; child; child = child->next) {
        if (child->isOutOfFlow() || child->has(kBoxOutsideMarker)) continue;
        Item item { child };
        const auto& l = child->computed().layout();
        placement(x, areas, true, l.gridColumnStart.get(), l.gridColumnEnd.get(), item.x, item.w, naturalSpan(*child, columnsRun(*child, columnsRun(box, true))));
        placement(y, areas, false, l.gridRowStart.get(), l.gridRowEnd.get(), item.y, item.h, naturalSpan(*child, columnsRun(*child, !columnsRun(box, true))));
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
    const int majorLimit = major.lineLimit(), minorLimit = minor.lineLimit();
    List<int> lockedCursors;
    lockedCursors.resize(extent);
    for (int& cursor : lockedCursors) cursor = minor.low;
    for (Item& item : items) {
        int& a = column ? item.x : item.y; int& b = column ? item.y : item.x;
        int as = column ? item.w : item.h, bs = column ? item.h : item.w;
        if (a == automatic || b != automatic) continue;
        b = dense ? minor.low : lockedCursors[a + limit];
        while (b + bs <= minorLimit && !occupied.vacant(column ? a : b, column ? b : a, item.w, item.h)) ++b;
        b = lesser(b, minorLimit - bs); lockedCursors[a + limit] = b + bs; minor.high = greater(minor.high, b + bs); major.high = greater(major.high, a + as);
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
            while (cursorA + as <= majorLimit && !occupied.vacant(column ? cursorA : b, column ? b : cursorA, item.w, item.h)) ++cursorA;
            a = lesser(cursorA, majorLimit - as);
        } else {
            while (cursorA + as <= majorLimit) {
                if (cursorB + bs > minor.high) { cursorB = minor.low; ++cursorA; continue; }
                if (occupied.vacant(column ? cursorA : cursorB, column ? cursorB : cursorA, item.w, item.h)) break;
                ++cursorB;
            }
            a = lesser(cursorA, majorLimit - as); b = lesser(cursorB, minorLimit - bs);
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
bool growsIntrinsically(const Track& t, bool preferred, bool flexibleOnly)
{
    return !(preferred ? t.maxFixed : t.minFixed) && (!flexibleOnly || t.fraction > 0);
}
void growSpan(Axis& axis, int start, int count, LayoutUnit target, bool preferred, bool flexibleOnly)
{
    LayoutUnit remaining = target - sum(axis, start, count, preferred);
    while (remaining > LayoutUnit()) {
        int eligible = 0;
        for (int i = start; i < start + count; ++i) {
            Track& t = axis.tracks[i];
            if (growsIntrinsically(t, preferred, flexibleOnly) && (preferred ? t.preferred : t.base) < t.cap) ++eligible;
        }
        if (!eligible) break;
        LayoutUnit share = maxUnit(LayoutUnit::fromRaw(1), remaining / eligible);
        for (int i = start; i < start + count && remaining > LayoutUnit(); ++i) {
            Track& t = axis.tracks[i];
            LayoutUnit& size = preferred ? t.preferred : t.base;
            if (!growsIntrinsically(t, preferred, flexibleOnly)) continue;
            LayoutUnit delta = minUnit(remaining, minUnit(share, positive(t.cap - size)));
            size += delta; remaining -= delta;
            t.preferred = maxUnit(t.preferred, t.base);
        }
    }
}
bool shrinksWithContainingHeight(const Box& box)
{
    const auto& sizes = box.computed().box();
    return box.kind == BoxKind::Replaced && (sizes.height.hasPercent() || sizes.maxHeight.hasPercent());
}
bool hasZeroAutomaticMinimum(const Axis& axis, int start, int count)
{
    if (count == 1 || axis.available.isIndefinite())
        return false;
    bool flexible = false;
    for (int i = start; i < start + count; ++i) {
        const Track& track = axis.tracks[i];
        if (!track.minFixed && !track.min.isKeyword(Keyword::Auto))
            return false;
        flexible |= track.fraction > 0;
    }
    return flexible;
}
bool spansFlexible(const Axis& axis, int start, int count)
{
    for (int i = start; i < start + count; ++i) if (axis.tracks[i].fraction > 0) return true;
    return false;
}
void contributions(Axis& axis, List<Item>& items, LayoutContext& context, bool columns, bool horizontal)
{
    int largestSpan = 0;
    for (const Item& item : items) largestSpan = greater(largestSpan, columns ? item.w : item.h);
    for (int pass = 0; pass < 2; ++pass) for (int span = pass + 1; span <= largestSpan; ++span) for (Item& item : items) {
        int count = columns ? item.w : item.h;
        if (count != span) continue;
        int start = (columns ? item.x : item.y) - axis.low;
        const bool flexibleOnly = count > 1 && spansFlexible(axis, start, count);
        if (flexibleOnly != (pass > 0)) continue;
        const bool zeroMinimum = hasZeroAutomaticMinimum(axis, start, count);
        LayoutUnit minimum, maximum;
        if (!item.box) {
            minimum = maximum = item.measuredHeight;
        } else if (horizontal) {
            IntrinsicSizes sizes = intrinsicSizes(*item.box, context);
            BoxStrut saved = item.box->margin;
            resolveMargins(*item.box, LayoutUnit());
            minimum = sizes.minimum + item.box->margin.horizontal(); maximum = sizes.maximum + item.box->margin.horizontal();
            const auto& minWidth = item.box->computed().box().minWidth;
            const auto& ownWidth = item.box->computed().box().width;
            const bool sizedByContainer = fillsAvailableSpace(ownWidth) || ownWidth.hasPercent();
            bool autoMinimum = sizedByContainer && (zeroMinimum || (count == 1 && axis.tracks[start].min.isKeyword(Keyword::Auto)));
            if (autoMinimum && (zeroMinimum || isScrollContainer(*item.box) || !minWidth.isAuto())) {
                BoxStrut savedBorder = item.box->border, savedPadding = item.box->padding;
                resolveBorderAndPadding(*item.box, LayoutUnit());
                LayoutUnit minBox = borderPaddingWidth(*item.box);
                if (LayoutUnit limit; resolveWidthLimit(*item.box, context, minWidth, LayoutUnit::indefinite(), limit)) minBox = maxUnit(minBox, limit);
                minimum = minUnit(minimum, minBox + item.box->margin.horizontal());
                item.box->border = savedBorder; item.box->padding = savedPadding;
            }
            item.box->margin = saved;
            if (!item.transferredWidth.isIndefinite()) {
                maximum = item.transferredWidth;
                if (!zeroMinimum)
                    minimum = maximum;
            }
            minimum = maxUnit(minimum, item.baselineWidth);
            maximum = maxUnit(maximum, item.baselineWidth);
        } else {
            maximum = item.measuredHeight;
            minimum = shrinksWithContainingHeight(*item.box) ? minUnit(maximum, borderPaddingHeight(*item.box) + item.box->margin.vertical()) : maximum;
            if (zeroMinimum)
                minimum = minUnit(minimum, clampBorderBoxHeight(*item.box, borderPaddingHeight(*item.box), LayoutUnit::indefinite()) + item.box->margin.vertical());
        }
        minimum += item.extra;
        maximum += item.extra;
        if (count == 1) {
            Track& t = axis.tracks[start];
            if (t.fit) t.cap = maxUnit(t.cap, minimum);
            if (t.min.isKeyword(Keyword::MaxContent)) minimum = maximum;
            if (t.max.isKeyword(Keyword::MinContent)) maximum = minimum;
        }
        growSpan(axis, start, count, minimum, false, flexibleOnly);
        growSpan(axis, start, count, maximum, true, flexibleOnly);
    }
}
void noteInheritedLines(Box& box, const List<Item>& items)
{
    for (const Item& item : items) {
        for (int dimension = 0; dimension < 2; ++dimension) {
            const bool horizontally = dimension == 0;
            if (!inheritsAlong(*item.box, horizontally)) continue;
            const bool columns = columnsRun(box, horizontally);
            InheritedTracks& tracks = inheritedTracks(*item.box, horizontally);
            const int line = columns ? item.x : item.y, span = columns ? item.w : item.h;
            if (tracks.line == line && tracks.span == span) continue;
            tracks.line = line;
            tracks.span = span;
            tracks.edges.clear();
            item.box->flags |= kBoxNeedsLayout;
            item.box->forgetIntrinsicSizes();
        }
    }
}
bool hasSubgrids(const List<Item>& items, bool horizontally)
{
    for (const Item& item : items) if (inheritsAlong(*item.box, horizontally)) return true;
    return false;
}
void gatherItems(Box& box, const List<Item>& items, bool horizontally, List<Item>& gathered)
{
    const bool columns = columnsRun(box, horizontally);
    for (const Item& item : items) {
        Box& child = *item.box;
        if (!inheritsAlong(child, horizontally)) { gathered.push(item); continue; }
        const int span = columns ? item.w : item.h;
        const bool childColumns = columnsRun(child, horizontally), mirrored = reversed(child, horizontally) != reversed(box, horizontally);
        List<Item> nested;
        if (horizontally) {
            Axis x, y;
            List<Item> own;
            prepareAxis(x, child, true, LayoutUnit::indefinite());
            prepareAxis(y, child, false, LayoutUnit::indefinite());
            placeItems(child, x, y, own);
            noteInheritedLines(child, own);
            gatherItems(child, own, true, nested);
        } else {
            for (const GridRowItem& row : static_cast<const GridBox&>(child).rowItems) {
                Item entry { row.box };
                (childColumns ? entry.x : entry.y) = row.start;
                (childColumns ? entry.w : entry.h) = row.span;
                entry.measuredHeight = row.height;
                nested.push(entry);
            }
        }
        if (nested.isEmpty() && horizontally) { gathered.push(item); continue; }
        const BoxStrut margin = child.margin, border = child.border, padding = child.padding;
        resolveBorderAndPadding(child, LayoutUnit());
        resolveMargins(child, LayoutUnit());
        LayoutUnit before = horizontally ? child.margin.left + child.border.left + child.padding.left : child.margin.top + child.border.top + child.padding.top;
        LayoutUnit after = horizontally ? child.margin.right + child.border.right + child.padding.right : child.margin.bottom + child.border.bottom + child.padding.bottom;
        child.margin = margin; child.border = border; child.padding = padding;
        if (reversed(box, horizontally)) { const LayoutUnit swap = before; before = after; after = swap; }
        const LayoutUnit wider = (gapAlong(child, horizontally, LayoutUnit::indefinite()) - gapAlong(box, horizontally, LayoutUnit::indefinite())) / 2;
        const auto pushEdge = [&](int start, LayoutUnit size) {
            Item entry { nullptr };
            (columns ? entry.x : entry.y) = (columns ? item.x : item.y) + start;
            entry.measuredHeight = size;
            gathered.push(entry);
        };
        if (before > LayoutUnit())
            pushEdge(0, span == 1 ? before + after : before);
        if (after > LayoutUnit() && (span > 1 || before <= LayoutUnit()))
            pushEdge(span - 1, after);
        for (Item entry : nested) {
            int start = childColumns ? entry.x : entry.y;
            const int size = childColumns ? entry.w : entry.h;
            if (mirrored) start = span - start - size;
            entry.extra += start == 0 ? before : wider;
            entry.extra += start + size == span ? after : wider;
            entry.x = item.x; entry.y = item.y; entry.w = item.w; entry.h = item.h;
            (columns ? entry.x : entry.y) += start;
            (columns ? entry.w : entry.h) = size;
            gathered.push(entry);
        }
    }
}
bool loadInheritedTracks(Axis& axis, Box& box, bool horizontally)
{
    const auto& edges = inheritedTracks(box, horizontally).edges;
    if (!axis.inherited || edges.size() != static_cast<usize>(axis.explicitCount) * 2)
        return false;
    axis.tracks.clear();
    for (usize i = 0; i < edges.size(); i += 2) {
        Track t;
        t.offset = edges[i];
        t.base = t.preferred = t.cap = edges[i + 1] - edges[i];
        t.minFixed = t.maxFixed = true;
        axis.tracks.push(t);
    }
    axis.used = edges.last();
    return true;
}
LayoutUnit areaSize(const Axis& a, int start, int span);
void passTracks(Box& box, const Axis& axis, const Item& item, bool horizontally)
{
    Box& child = *item.box;
    if (!inheritsAlong(child, horizontally))
        return;
    const bool columns = columnsRun(box, horizontally);
    const int start = columns ? item.x : item.y, span = columns ? item.w : item.h, first = start - axis.low;
    const bool mirrored = reversed(child, horizontally) != reversed(box, horizontally);
    const LayoutUnit origin = axis.tracks[first].offset, total = areaSize(axis, start, span);
    LayoutUnit before = horizontally ? child.margin.left + child.border.left + child.padding.left : child.margin.top + child.border.top + child.padding.top;
    LayoutUnit after = horizontally ? child.margin.right + child.border.right + child.padding.right : child.margin.bottom + child.border.bottom + child.padding.bottom;
    if (reversed(child, horizontally)) { const LayoutUnit swap = before; before = after; after = swap; }
    const LayoutUnit content = positive(total - before - after);
    List<LayoutUnit> edges;
    for (int k = 0; k < span; ++k) {
        const Track& track = axis.tracks[first + (mirrored ? span - 1 - k : k)];
        const LayoutUnit from = track.offset - origin, to = from + track.base;
        edges.push((mirrored ? total - to : from) - before);
        edges.push((mirrored ? total - from : to) - before);
    }
    if (!gapAlong(child, columnsRun(child, horizontally)).isKeyword()) {
        const LayoutUnit gap = gapAlong(child, horizontally, content);
        for (int k = 1; k < span; ++k) {
            const LayoutUnit middle = (edges[k * 2 - 1] + edges[k * 2]) / 2;
            edges[k * 2 - 1] = middle - gap / 2;
            edges[k * 2] = edges[k * 2 - 1] + gap;
        }
    }
    edges[0] = LayoutUnit();
    edges.last() = content;
    for (usize i = 0; i < edges.size(); i += 2) {
        if (edges[i] <= edges[i + 1]) continue;
        const LayoutUnit collapsed = i == 0 ? LayoutUnit() : i + 2 == edges.size() ? content : (edges[i] + edges[i + 1]) / 2;
        edges[i] = edges[i + 1] = collapsed;
    }
    auto& stored = inheritedTracks(child, horizontally).edges;
    bool same = stored.size() == edges.size();
    for (usize i = 0; same && i < edges.size(); ++i) same = stored[i] == edges[i];
    if (same)
        return;
    stored.clear();
    for (const LayoutUnit edge : edges) stored.push(edge);
    child.flags |= kBoxNeedsLayout;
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
Keyword specifiedSelfAlignment(const style::TreeRef& own, const style::TreeRef& parent)
{
    Keyword align = alignment(own, Keyword::Auto);
    if (align == Keyword::Auto) align = alignment(parent);
    return align == Keyword::Legacy || align == Keyword::Auto ? Keyword::Normal : align;
}
Keyword selfAlignment(const style::TreeRef& own, const style::TreeRef& parent, bool replaced)
{
    const Keyword align = specifiedSelfAlignment(own, parent);
    return align == Keyword::Normal ? replaced ? Keyword::Start : Keyword::Stretch : align;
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
bool widthFromArea(const Box& child, const Box& container, LayoutUnit height, bool contribution, LayoutUnit& width)
{
    const auto& sizes = child.computed().box();
    const auto& surround = child.computed().surround();
    if (child.kind == BoxKind::Replaced || height.isIndefinite() || !sizes.width.isAuto() || !sizes.height.isAuto()
        || surround.marginTop.isAuto() || surround.marginBottom.isAuto())
        return false;
    const auto& own = child.computed().layout();
    const auto& parent = container.computed().layout();
    const bool vertical = WritingAxes(container.computed()).vertical;
    const Keyword block = specifiedSelfAlignment(vertical ? own.justifySelf : own.alignSelf, vertical ? parent.justifyItems : parent.alignItems);
    const Keyword line = specifiedSelfAlignment(vertical ? own.alignSelf : own.justifySelf, vertical ? parent.alignItems : parent.justifyItems);
    const bool lineStretches = (line == Keyword::Stretch || (line == Keyword::Normal && block == Keyword::Normal))
        && !surround.marginLeft.isAuto() && !surround.marginRight.isAuto();
    return (block == Keyword::Stretch || block == Keyword::Normal) && (contribution || !lineStretches)
        && ratioWidth(child, clampBorderBoxHeight(child, height - child.margin.vertical(), height), width);
}
void measureItem(Item& item, LayoutContext& context, const Box& container, LayoutUnit width, LayoutUnit height)
{
    Box& child = *item.box;
    const auto& l = child.computed().layout(); const auto& s = child.computed().surround();
    Keyword justify = selfAlignment(l.justifySelf, container.computed().layout().justifyItems, child.kind == BoxKind::Replaced);
    Keyword align = selfAlignment(l.alignSelf, container.computed().layout().alignItems, child.kind == BoxKind::Replaced || aspectRatioOf(child) > 0);
    if (inheritsAlong(child, columnsRun(container, true))) justify = Keyword::Stretch;
    if (inheritsAlong(child, !columnsRun(container, true))) align = Keyword::Stretch;
    const WritingAxes axes(container.computed());
    if (axes.vertical) {
        const Keyword swap = align;
        align = justify;
        justify = swap;
    }
    const bool widthStretches = justify == Keyword::Stretch && !s.marginLeft.isAuto() && !s.marginRight.isAuto();
    LayoutUnit transferred;
    const bool ratioFollowsHeight = widthFromArea(child, container, height, false, transferred);
    const LayoutUnit basis = axes.inlineSize(width, height);
    if (child.kind == BoxKind::Replaced) { layoutFormattingRoot(child, context, width, height, true); return; }
    resolveBorderAndPadding(child, basis); resolveMargins(child, basis);
    LayoutUnit usedWidth, usedHeight = LayoutUnit::indefinite();
    if (inheritsAlong(child, true)) usedWidth = maxUnit(borderPaddingWidth(child), width - child.margin.horizontal());
    else if (!resolveUsedWidth(child, context, width, usedWidth)) {
        if (ratioUsedWidth(child, context, height, usedWidth)) usedWidth = clampBorderBoxWidth(child, context, usedWidth, width);
        else if (ratioFollowsHeight) usedWidth = clampBorderBoxWidth(child, context, transferred, width);
        else if (widthStretches) usedWidth = clampBorderBoxWidth(child, context, width - child.margin.horizontal(), width);
        else usedWidth = shrinkToFit(child, context, width);
    }
    if (inheritsAlong(child, false)) {
        if (!height.isIndefinite()) usedHeight = maxUnit(borderPaddingHeight(child), height - child.margin.vertical());
    } else if (!height.isIndefinite() && !resolveBorderBoxHeight(child, height, usedHeight) && (align == Keyword::Stretch || ratioFollowsHeight) && fillsAvailableSpace(child.computed().box().height) && !s.marginTop.isAuto() && !s.marginBottom.isAuto())
        usedHeight = clampBorderBoxHeight(child, height - child.margin.vertical(), height);
    layoutWithSize(child, context, usedWidth, usedHeight, height);
}
bool ignoresKnownHeight(const Value* tracks)
{
    if (!tracks || lineNames(*tracks))
        return true;
    if (tracks->isKeyword())
        return true;
    if (tracks->kind == ValueKind::Dimension)
        return tracks->unit == Unit::Px || (tracks->unit == Unit::Fr && tracks->number >= 1);
    if (tracks->kind != ValueKind::List)
        return false;
    for (u32 index = 0; index < tracks->count; ++index) {
        if (!ignoresKnownHeight(&tracks->items()[index]))
            return false;
    }
    return true;
}
}

bool gridKeepsNaturalRows(const style::StyleLayoutData& layout)
{
    return ignoresKnownHeight(layout.gridTemplateRows.get()) && ignoresKnownHeight(layout.gridAutoRows.get());
}

IntrinsicSizes emptyGridSizes(const Box& box, bool horizontal)
{
    const auto& l = box.computed().layout();
    const WritingAxes axes(box.computed());
    const bool columns = horizontal != axes.vertical;
    Axis axis, other;
    List<Item> items;
    List<Area> areas;
    initAxis(axis, columns ? l.gridTemplateColumns : l.gridTemplateRows, columns ? l.gridAutoColumns : l.gridAutoRows,
        LayoutUnit::indefinite(), columns ? l.columnGap : l.rowGap);
    readAreas(l.gridTemplateAreas.get(), columns ? axis : other, columns ? other : axis, areas);
    materialize(axis, items, columns);
    const LayoutUnit minimum = sum(axis, 0, static_cast<int>(axis.tracks.size()));
    finishAxis(axis, Keyword::Start, false);
    return { minimum, maxUnit(minimum, axis.used) };
}

IntrinsicSizes gridIntrinsicSizes(Box& box, LayoutContext& context)
{
    if (sizesFromTracks(box, true))
        return emptyGridSizes(box, true);
    Axis x, y; List<Item> items;
    prepareAxis(x, box, true, LayoutUnit::indefinite());
    prepareAxis(y, box, false, LayoutUnit::indefinite());
    const WritingAxes axes(box.computed());
    placeItems(box, x, y, items);
    Axis& physicalWidth = axes.vertical ? y : x;
    materialize(physicalWidth, items, !axes.vertical);
    noteInheritedLines(box, items);
    if (hasSubgrids(items, true)) {
        List<Item> gathered;
        gatherItems(box, items, true, gathered);
        contributions(physicalWidth, gathered, context, !axes.vertical, true);
    } else {
        contributions(physicalWidth, items, context, !axes.vertical, true);
    }
    LayoutUnit minimum = sum(physicalWidth, 0, static_cast<int>(physicalWidth.tracks.size()));
    finishAxis(physicalWidth, Keyword::Start, axes.xReverse());
    return { minimum, maxUnit(minimum, physicalWidth.used) };

}

StaticAlignment gridStaticAlignment(const Box& container, const Box& child)
{
    const auto& parent = container.computed().layout();
    const auto& own = child.computed().layout();
    const WritingAxes axes(container.computed());
    const WritingAxes childAxes(child.computed());
    const auto resolve = [&](const style::TreeRef& self, const style::TreeRef& items, bool horizontal, bool& safe) {
        Alignment align = alignmentOf(self, Keyword::Auto);
        if (align.position == Keyword::Auto)
            align = alignmentOf(items, Keyword::Normal);
        safe = align.safe;
        const bool reverse = horizontal ? axes.xReverse() : axes.yReverse();
        const bool childReverse = horizontal ? childAxes.xReverse() : childAxes.yReverse();
        switch (align.position) {
        case Keyword::Center:
            return StaticEdge::Center;
        case Keyword::Left:
            return StaticEdge::Start;
        case Keyword::Right:
            return horizontal ? StaticEdge::End : StaticEdge::Start;
        case Keyword::SelfStart:
            return childReverse ? StaticEdge::End : StaticEdge::Start;
        case Keyword::SelfEnd:
            return childReverse ? StaticEdge::Start : StaticEdge::End;
        case Keyword::End:
        case Keyword::FlexEnd:
            return reverse ? StaticEdge::Start : StaticEdge::End;
        case Keyword::Baseline:
            return align.last != reverse ? StaticEdge::End : StaticEdge::Start;
        default:
            return reverse ? StaticEdge::End : StaticEdge::Start;
        }
    };
    StaticAlignment result {};
    result.x = axes.vertical ? resolve(own.alignSelf, parent.alignItems, true, result.safeX) : resolve(own.justifySelf, parent.justifyItems, true, result.safeX);
    result.y = axes.vertical ? resolve(own.justifySelf, parent.justifyItems, false, result.safeY) : resolve(own.alignSelf, parent.alignItems, false, result.safeY);
    return result;
}

static void storeTracks(const Axis& axis, Vector<LayoutUnit, Pool::Layout>& sizes, u32& implicit)
{
    sizes.clear();
    sizes.reserve(axis.tracks.size());
    for (const Track& track : axis.tracks)
        sizes.push(track.base);
    implicit = static_cast<u32>(-axis.low);
}

bool serializeGridTracks(const Box& box, bool columns, Vector<char>& output)
{
    if (box.kind != BoxKind::Grid)
        return false;
    if (subgridOf(box, columns)) {
        if (!inheritsTracks(box, columns)) {
            output.append("none", 4);
            return true;
        }
        Axis axis;
        axis.explicitCount = greater(1, inheritedTracks(const_cast<Box&>(box), columnsRun(box, true) == columns).span);
        nameLines(axis, subgridOf(box, columns));
        output.append("subgrid", 7);
        for (int line = 0; line <= axis.explicitCount; ++line) {
            output.append(" [", 2);
            bool open = false;
            for (const Name& name : axis.names) {
                if (name.line != line) continue;
                if (open) output.push(' ');
                open = true;
                output.append(name.text.data(), name.text.length());
            }
            output.push(']');
        }
        return true;
    }
    const GridBox& grid = static_cast<const GridBox&>(box);
    const auto& sizes = columns ? grid.columnSizes : grid.rowSizes;
    const u32 implicit = columns ? grid.implicitColumns : grid.implicitRows;
    if (sizes.isEmpty())
        return false;
    const auto& l = box.computed().layout();
    const WritingAxes axes(box.computed());
    const LayoutUnit width = positive(box.contentWidth()), height = positive(box.contentHeight());
    Axis axis;
    initAxis(axis, columns ? l.gridTemplateColumns : l.gridTemplateRows, columns ? l.gridAutoColumns : l.gridAutoRows,
        columns ? axes.inlineSize(width, height) : axes.blockSize(width, height), columns ? l.columnGap : l.rowGap);
    const auto appendNames = [&](u32 line) {
        bool open = false;
        for (const Name& name : axis.names) {
            if (static_cast<u32>(name.line) + implicit != line)
                continue;
            output.push(open ? ' ' : '[');
            open = true;
            output.append(name.text.data(), name.text.length());
        }
        if (open) {
            output.push(']');
            if (line < sizes.size())
                output.push(' ');
        }
        return open;
    };
    for (u32 index = 0; index < sizes.size(); ++index) {
        if (index)
            output.push(' ');
        appendNames(index);
        style::appendCssNumber(output, sizes[index].toFloat());
        output.append("px", 2);
    }
    const usize length = output.size();
    output.push(' ');
    if (!appendNames(static_cast<u32>(sizes.size())))
        output.resize(length);
    return true;
}

void layoutGrid(Box& box, LayoutContext& context, LayoutUnit containingHeight, LayoutUnit fixedHeight)
{
    const auto& l = box.computed().layout();
    LayoutUnit width = positive(box.contentWidth()), height = fixedHeight;
    const bool inheritsHeight = inheritsAlong(box, false);
    const bool ownHeight = !inheritsHeight && height.isIndefinite() && resolveOwnHeight(box, context, containingHeight, height);
    if (height.isIndefinite() && sizesFromTracks(box, false))
        height = clampBorderBoxHeight(box, emptyGridSizes(box, false).maximum + borderPaddingHeight(box), containingHeight);
    if (!height.isIndefinite()) height = positive(height - borderPaddingHeight(box));
    const WritingAxes axes(box.computed());
    Axis x, y;
    List<Item> items;
    prepareAxis(x, box, true, axes.inlineSize(width, height));
    prepareAxis(y, box, false, axes.blockSize(width, height));
    placeItems(box, x, y, items);
    noteInheritedLines(box, items);
    Axis& physicalWidth = axes.vertical ? y : x;
    Axis& physicalHeight = axes.vertical ? x : y;
    const bool nestsWidths = hasSubgrids(items, true), nestsHeights = hasSubgrids(items, false);
    const auto contribute = [&](Axis& axis, bool columns, bool horizontally) {
        if (!(horizontally ? nestsWidths : nestsHeights)) {
            contributions(axis, items, context, columns, horizontally);
            return;
        }
        List<Item> gathered;
        gatherItems(box, items, horizontally, gathered);
        contributions(axis, gathered, context, columns, horizontally);
    };
    const auto sizeWidthTracks = [&] {
        if (!loadInheritedTracks(physicalWidth, box, true)) {
            physicalWidth.tracks.clear();
            materialize(physicalWidth, items, !axes.vertical);
            contribute(physicalWidth, !axes.vertical, true);
            finishAxis(physicalWidth, alignment(axes.vertical ? l.alignContent : l.justifyContent), axes.xReverse());
        }
        if (nestsWidths) {
            for (const Item& item : items) {
                resolveBorderAndPadding(*item.box, axes.vertical ? positive(height) : areaSize(x, item.x, item.w));
                resolveMargins(*item.box, axes.vertical ? positive(height) : areaSize(x, item.x, item.w));
                passTracks(box, physicalWidth, item, true);
            }
        }
    };
    sizeWidthTracks();
    usize pending = context.outOfFlow.size();
    for (Item& item : items) {
        const auto areaWidth = axes.vertical ? areaSize(y, item.y, item.h) : areaSize(x, item.x, item.w);
        measureItem(item, context, box, areaWidth, LayoutUnit::indefinite());
        item.measuredHeight = item.box->marginBoxHeight();
        LayoutUnit baseline = firstLineBaseline(*item.box);
        item.measuredBaseline = item.box->margin.top + (baseline.isIndefinite() ? item.box->height : baseline);
    }
    context.outOfFlow.resize(pending);
    const auto inheritsHeights = [](const Item& item) { return inheritsAlong(*item.box, false); };
    List<LayoutUnit> baselineAbove, baselineBelow;
    if (!axes.vertical) {
        baselineAbove.resize(y.high - y.low);
        baselineBelow.resize(y.high - y.low);
        for (const Item& item : items) {
            const auto& cl = item.box->computed().layout();
            if (item.h != 1 || inheritsHeights(item) || selfAlignment(cl.alignSelf, l.alignItems, false) != Keyword::Baseline) continue;
            int r = item.y - y.low;
            baselineAbove[r] = maxUnit(baselineAbove[r], item.measuredBaseline);
            baselineBelow[r] = maxUnit(baselineBelow[r], item.measuredHeight - item.measuredBaseline);
        }
        for (Item& item : items) {
            if (item.h == 1 && !inheritsHeights(item) && selfAlignment(item.box->computed().layout().alignSelf, l.alignItems, false) == Keyword::Baseline)
                item.measuredHeight = maxUnit(item.measuredHeight, baselineAbove[item.y - y.low] + baselineBelow[item.y - y.low]);
        }
    }
    if (inheritsHeight) {
        List<Item> gathered;
        gatherItems(box, items, false, gathered);
        auto& rows = static_cast<GridBox&>(box).rowItems;
        rows.clear();
        for (const Item& item : gathered)
            rows.push({ item.box, axes.vertical ? item.x : item.y, axes.vertical ? item.w : item.h, item.measuredHeight + item.extra });
    }
    auto sizeHeightTracks = [&] {
        if (!height.isIndefinite() && loadInheritedTracks(physicalHeight, box, false))
            return;
        materialize(physicalHeight, items, axes.vertical);
        contribute(physicalHeight, axes.vertical, false);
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
    if (inheritsHeight && !fixedHeight.isIndefinite()) box.height = fixedHeight;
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
        sizeWidthTracks();
        measureVerticalBaselines();
    }
    bool transfersHeights = false;
    for (Item& item : items) {
        LayoutUnit transferred;
        if (widthFromArea(*item.box, box, axes.vertical ? areaSize(x, item.x, item.w) : areaSize(y, item.y, item.h), true, transferred)
            && transferred != item.box->width) {
            item.transferredWidth = transferred + item.box->margin.horizontal();
            transfersHeights = true;
        }
    }
    if (transfersHeights)
        sizeWidthTracks();
    GridBox& grid = static_cast<GridBox&>(box);
    storeTracks(x, grid.columnSizes, grid.implicitColumns);
    storeTracks(y, grid.rowSizes, grid.implicitRows);
    LayoutUnit left = box.border.left + box.padding.left, top = box.border.top + box.padding.top;
    for (Item& item : items) {
        Box& child = *item.box;
        const LayoutUnit inlineSize = areaSize(x, item.x, item.w), blockSize = areaSize(y, item.y, item.h);
        const LayoutUnit w = axes.vertical ? blockSize : inlineSize;
        const LayoutUnit h = axes.vertical ? inlineSize : blockSize;
        if (nestsHeights) passTracks(box, physicalHeight, item, false);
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
        if (inheritsAlong(child, true)) dx = child.margin.left;
        if (inheritsAlong(child, false)) dy = child.margin.top;
        if (!axes.vertical && item.h == 1 && !mt && !mb && !inheritsHeights(item) && align == Keyword::Baseline) {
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
        }
        queueOutOfFlow(*child, context);
    }
    if (box.has(kBoxPositionedContainer)) layoutOutOfFlowDescendants(box, context);
}
}
