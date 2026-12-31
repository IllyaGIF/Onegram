#include "paint/svg_text.h"

#include "base/utf8.h"
#include "layout/inline_items.h"
#include "style/style_resolver.h"
#include "text/bidi.h"
#include "text/glyph_cache.h"
#include "text/segmentation.h"

#include <ft2build.h>
#include FT_FREETYPE_H
#include FT_OUTLINE_H

#include <lexbor/dom/interfaces/character_data.h>

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

namespace mh::paint {

namespace {

using css::Keyword;

constexpr u32 kMaximumTextDepth = 24;
constexpr usize kMaximumTextLength = 64u << 10;
constexpr float kMaximumTextCoordinate = 32768;
constexpr float kPi = 3.14159265358979f;

struct TextPosition {
    float x { NAN };
    float y { NAN };
    float dx { 0 };
    float dy { 0 };
    float rotate { NAN };

    bool startsChunk() const { return !isnan(x) || !isnan(y); }
    bool isSet() const { return startsChunk() || dx != 0 || dy != 0 || !isnan(rotate); }
};

struct TextSegment {
    dom::Element* element;
    style::StyleRef style;
    u32 start;
    u32 end;
    float baseline;
    u8 decorations;
};

struct TextOwner {
    dom::Element* element;
    float fontSize;
    float xHeight;
    u32 start;
    u32 end;
};

struct TextPiece {
    u32 segment;
    u32 start;
    u32 end;
    u8 level;
    TextPosition position;
    usize run { 0 };
    PlanePoint origin {};
};

bool isListSeparator(char c)
{
    return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f' || c == ',';
}

bool lengthUnit(StringView unit, const TextOwner& owner, float basis, float& scale)
{
    const struct { StringView name; float scale; } units[] = {
        { "", 1 }, { "px", 1 }, { "em", owner.fontSize }, { "ex", owner.xHeight }, { "%", basis / 100 },
        { "pt", 4.0f / 3 }, { "pc", 16 }, { "in", 96 }, { "cm", 96 / 2.54f }, { "mm", 96 / 25.4f },
    };
    for (const auto& entry : units) {
        if (unit.equalsIgnoringAsciiCase(entry.name)) {
            scale = entry.scale;
            return true;
        }
    }
    return false;
}

template <class Visit> void visitLengths(const TextOwner& owner, StringView name, float basis, Visit visit)
{
    const auto list = dom::attribute(owner.element, name);
    usize cursor = 0;
    for (u32 index = owner.start; index < owner.end; ++index) {
        while (cursor < list.length() && isListSeparator(list[cursor]))
            ++cursor;
        const usize start = cursor;
        while (cursor < list.length() && !isListSeparator(list[cursor]))
            ++cursor;
        char token[48];
        const usize length = cursor - start;
        if (!length || length >= sizeof(token))
            return;
        memcpy(token, list.data() + start, length);
        token[length] = 0;
        char* end = nullptr;
        const double number = strtod(token, &end);
        float scale;
        if (end == token || !lengthUnit(StringView::fromCString(end), owner, basis, scale))
            return;
        const double value = number * scale;
        if (!isfinite(value) || fabs(value) > kMaximumTextCoordinate)
            return;
        visit(index, static_cast<float>(value));
    }
}

float baselineOffset(Keyword baseline, const text::FontMetrics& metrics)
{
    switch (baseline) {
    case Keyword::Middle:
        return metrics.xHeight / 2;
    case Keyword::Central:
        return (metrics.ascent - metrics.descent) / 2;
    case Keyword::Mathematical:
        return metrics.ascent / 2;
    case Keyword::Hanging:
        return metrics.ascent * 0.8f;
    case Keyword::TextBeforeEdge:
    case Keyword::BeforeEdge:
    case Keyword::TextTop:
        return metrics.ascent;
    case Keyword::Ideographic:
    case Keyword::TextAfterEdge:
    case Keyword::AfterEdge:
    case Keyword::TextBottom:
        return -metrics.descent;
    default:
        return 0;
    }
}

float baselineShift(const style::ComputedStyle& style, const text::FontMetrics& metrics)
{
    const auto& shift = style.svg().baselineShift;
    const float height = metrics.ascent + metrics.descent;
    if (shift.isKeyword(Keyword::Sub))
        return height / 2;
    if (shift.isKeyword(Keyword::Super))
        return -height / 2;
    return shift.isKeyword() ? 0 : -shift.resolve(style.fontSize());
}

u8 decorationsOf(const style::ComputedStyle& style)
{
    const auto* value = style.box().textDecorationLine.get();
    if (!value)
        return 0;
    const bool list = value->kind == css::ValueKind::List;
    const auto* values = list ? value->items() : value;
    const u32 count = list ? value->count : 1;
    u8 decorations = 0;
    for (u32 index = 0; index < count; ++index) {
        if (values[index].isKeyword(Keyword::Underline))
            decorations |= kSvgUnderline;
        else if (values[index].isKeyword(Keyword::Overline))
            decorations |= kSvgOverline;
        else if (values[index].isKeyword(Keyword::LineThrough))
            decorations |= kSvgLineThrough;
    }
    return decorations;
}

class TextBuilder {
public:
    TextBuilder(const SvgTextEnvironment& environment, SvgTextLayout& output)
        : m_environment(environment)
        , m_output(output)
    {
    }

    void build(dom::Element* element, const style::ComputedStyle& style)
    {
        bool preserve = false;
        for (auto* ancestor = element; ancestor; ancestor = dom::parentElement(ancestor)) {
            const auto space = dom::attribute(ancestor, "xml:space");
            if (!space.isEmpty()) {
                preserve = space == "preserve";
                break;
            }
        }
        m_root = element;
        collect(element, style, 0, 0, preserve, 0);
        trimTrailingSpace();
        if (m_text.isEmpty())
            return;
        resolvePositions();
        const bool rtl = style.rightToLeft();
        resolveLevels(rtl);
        splitPieces();
        PlanePoint pen {};
        for (usize first = 0; first < m_pieces.size();) {
            usize end = first + 1;
            while (end < m_pieces.size() && !m_pieces[end].position.startsChunk())
                ++end;
            placeChunk(first, end, rtl, pen);
            first = end;
        }
    }

private:
    struct CharacterSink {
        TextBuilder& builder;
        const style::ComputedStyle& style;
        bool preserve;

        void appendAscii(const char* data, usize length)
        {
            for (usize index = 0; index < length; ++index)
                appendCodePoint(static_cast<u8>(data[index]));
        }

        void appendCodePoint(u32 code) { builder.appendCharacter(code, style, preserve); }
    };

    void appendCharacter(u32 code, const style::ComputedStyle& style, bool preserve)
    {
        if (m_text.size() >= kMaximumTextLength)
            return;
        const bool space = code == ' ' || code == '\t' || code == '\n' || code == '\r' || code == '\f';
        if (space) {
            if (preserve || !m_collapsibleSpace)
                m_text.push(' ');
            m_collapsibleSpace = !preserve;
            m_previousLetter = false;
            return;
        }
        m_collapsibleSpace = false;
        layout::appendTransformedText(m_text, code, style, m_previousLetter);
    }

    void trimTrailingSpace()
    {
        if (m_text.isEmpty() || !m_collapsibleSpace)
            return;
        m_text.pop();
        const u32 length = static_cast<u32>(m_text.size());
        for (auto& segment : m_segments)
            segment.end = min(segment.end, length);
        for (auto& owner : m_owners)
            owner.end = min(owner.end, length);
    }

    text::Font* primaryFont(const style::ComputedStyle& style)
    {
        return style.fontSize() > 0 ? m_environment.context.primaryFont(style) : nullptr;
    }

    void collect(dom::Element* element, const style::ComputedStyle& style, float shift, u8 decorations, bool preserve, u32 depth)
    {
        auto* font = primaryFont(style);
        float baseline = shift;
        if (font) {
            const auto& metrics = font->metrics();
            shift += baselineShift(style, metrics);
            const auto alignment = style.svg().alignmentBaseline;
            const bool aligned = element != m_root && alignment != Keyword::Invalid && alignment != Keyword::Baseline;
            baseline = shift + baselineOffset(aligned ? alignment : style.svgInherited().dominantBaseline, metrics);
        }
        decorations |= decorationsOf(style);
        const usize owner = m_owners.size();
        const u32 ownerStart = static_cast<u32>(m_text.size());
        m_owners.push({ element, style.fontSize(), font ? font->metrics().xHeight : 0, ownerStart, ownerStart });
        const auto collapse = style.text().whiteSpaceCollapse;
        const bool keepSpaces = preserve || collapse == Keyword::Preserve || collapse == Keyword::BreakSpaces || collapse == Keyword::PreserveSpaces;
        for (auto* child = element->node.first_child; child; child = child->next) {
            if (child->type == LXB_DOM_NODE_TYPE_TEXT || child->type == LXB_DOM_NODE_TYPE_CDATA_SECTION) {
                const auto* data = reinterpret_cast<const lxb_dom_character_data_t*>(child);
                const u32 start = static_cast<u32>(m_text.size());
                CharacterSink sink { *this, style, keepSpaces };
                Utf8Decoder decoder;
                decoder.decode(data->data.data, data->data.length, sink);
                decoder.finish(sink);
                const u32 end = static_cast<u32>(m_text.size());
                if (font && end > start)
                    m_segments.push({ element, style::StyleRef::retain(const_cast<style::ComputedStyle*>(&style)), start, end, baseline, decorations });
                continue;
            }
            if (!dom::isElement(child) || child->ns != LXB_NS_SVG || depth + 1 >= kMaximumTextDepth)
                continue;
            auto* nested = dom::asElement(child);
            const auto tag = dom::localName(nested);
            if (tag != "tspan" && tag != "a")
                continue;
            const auto* data = dom::data(nested);
            if (m_environment.dependencies && data)
                m_environment.dependencies->push(data);
            const auto nestedStyle = m_environment.instance || !data || !data->style
                ? m_environment.resolver.resolveElement(nested, &style, false)
                : style::StyleRef::retain(const_cast<style::ComputedStyle*>(static_cast<const style::ComputedStyle*>(data->style)));
            if (!nestedStyle || nestedStyle->display() == Keyword::None)
                continue;
            const auto space = dom::attribute(nested, "xml:space");
            collect(nested, *nestedStyle, shift, decorations, space.isEmpty() ? preserve : space == "preserve", depth + 1);
        }
        m_owners[owner].end = static_cast<u32>(m_text.size());
    }

    void resolvePositions()
    {
        const StringView names[] { "x", "y", "dx", "dy", "rotate" };
        bool positioned = false;
        for (const auto& owner : m_owners) {
            for (StringView name : names)
                positioned |= !dom::attribute(owner.element, name).isEmpty();
        }
        if (!positioned)
            return;
        m_positions.resize(m_text.size());
        for (const auto& owner : m_owners) {
            visitLengths(owner, "x", m_environment.width, [&](u32 index, float value) { m_positions[index].x = value; });
            visitLengths(owner, "y", m_environment.height, [&](u32 index, float value) { m_positions[index].y = value; });
            visitLengths(owner, "dx", m_environment.width, [&](u32 index, float value) { m_positions[index].dx = value; });
            visitLengths(owner, "dy", m_environment.height, [&](u32 index, float value) { m_positions[index].dy = value; });
            u32 next = owner.start;
            float angle = NAN;
            visitLengths(owner, "rotate", 0, [&](u32 index, float value) {
                m_positions[index].rotate = angle = value;
                next = index + 1;
            });
            for (; !isnan(angle) && next < owner.end; ++next)
                m_positions[next].rotate = angle;
        }
    }

    void resolveLevels(bool rtl)
    {
        const usize length = m_text.size();
        memset(m_levels.appendUninitialized(length), 0, length);
        if (!rtl && !text::hasRightToLeft(m_text.data(), length))
            return;
        Arena& scratch = m_environment.context.scratch();
        const auto marker = scratch.mark();
        text::resolveBidiLevels(m_text.data(), length, rtl ? text::BidiDirection::Rtl : text::BidiDirection::Ltr, scratch, m_levels.data());
        scratch.rewind(marker);
    }

    void splitPieces()
    {
        for (usize segment = 0; segment < m_segments.size(); ++segment) {
            const u32 end = m_segments[segment].end;
            for (u32 start = m_segments[segment].start; start < end;) {
                u32 next = nextCluster(start, end);
                while (next < end && m_levels[next] == m_levels[start] && (m_positions.isEmpty() || !m_positions[next].isSet()))
                    next = nextCluster(next, end);
                TextPiece piece { static_cast<u32>(segment), start, next, m_levels[start], {} };
                if (!m_positions.isEmpty())
                    piece.position = m_positions[start];
                m_pieces.push(piece);
                start = next;
            }
        }
    }

    u32 nextCluster(u32 offset, u32 end) const
    {
        const usize next = text::nextGraphemeBoundary(m_text.data(), m_text.size(), offset);
        return next > offset && next < end ? static_cast<u32>(next) : end;
    }

    float shapePiece(TextPiece& piece)
    {
        const auto& segment = m_segments[piece.segment];
        const auto& style = *segment.style;
        auto& fonts = m_environment.context.fontsFor(style);
        auto* primary = fonts.primaryFont();
        const auto& textStyle = style.text();
        const float letterSpacing = textStyle.letterSpacing.isKeyword() ? 0 : textStyle.letterSpacing.resolve(style.fontSize());
        const float wordSpacing = textStyle.wordSpacing.isKeyword() ? 0
            : textStyle.wordSpacing.resolve(primary ? primary->metrics().spaceAdvance : 0);
        text::ShapeResult shaped;
        m_environment.context.shaper().shape(m_text.data(), m_text.size(), piece.start, piece.end, fonts, piece.level & 1, shaped);
        const u32 firstSpan = static_cast<u32>(m_output.spans.size());
        float pen = 0;
        for (const auto& run : shaped.runs) {
            if (!run.glyphCount)
                continue;
            m_output.spans.push({ run.font, static_cast<u32>(m_output.glyphs.size()), run.glyphCount });
            for (u32 index = 0; index < run.glyphCount; ++index) {
                const auto& glyph = shaped.glyphs[run.glyphStart + index];
                m_output.glyphs.push({ glyph.glyph, pen + glyph.offsetX / 64.0f, -glyph.offsetY / 64.0f });
                pen += glyph.advance / 64.0f;
                if (index + 1 < run.glyphCount && shaped.glyphs[run.glyphStart + index + 1].cluster == glyph.cluster)
                    continue;
                pen += letterSpacing;
                if (m_text[glyph.cluster] == ' ' || m_text[glyph.cluster] == 0xa0)
                    pen += wordSpacing;
            }
        }
        piece.run = m_output.runs.size();
        m_output.runs.push({ segment.element, segment.style, Ref<text::Font>::retain(primary), {}, pen, firstSpan,
            static_cast<u32>(m_output.spans.size()) - firstSpan, segment.decorations });
        return pen;
    }

    void placeChunk(usize first, usize end, bool rtl, PlanePoint& pen)
    {
        const usize count = end - first;
        Vector<u8, Pool::Layout> levels;
        for (usize index = first; index < end; ++index)
            levels.push(m_pieces[index].level);
        Vector<u32, Pool::Layout> order;
        order.appendUninitialized(count);
        text::reorderBidiLine(levels.data(), count, order.data());

        const auto& start = m_pieces[first].position;
        if (!isnan(start.x))
            pen.x = start.x;
        if (!isnan(start.y))
            pen.y = start.y;
        float left = INFINITY, right = -INFINITY;
        for (u32 index : order) {
            auto& piece = m_pieces[first + index];
            pen.x += piece.position.dx;
            pen.y += piece.position.dy;
            piece.origin = pen;
            left = fminf(left, pen.x);
            pen.x += shapePiece(piece);
            right = fmaxf(right, pen.x);
        }
        const auto anchor = m_segments[m_pieces[first].segment].style->svgInherited().textAnchor;
        const bool endAligned = rtl ? anchor != Keyword::End : anchor == Keyword::End;
        const float shift = anchor == Keyword::Middle ? (left - right) / 2 : endAligned ? left - right : 0;
        pen.x += shift;
        for (usize index = first; index < end; ++index) {
            const auto& piece = m_pieces[index];
            const float angle = isnan(piece.position.rotate) ? 0 : piece.position.rotate * kPi / 180;
            const float cosine = cosf(angle), sine = sinf(angle);
            m_output.runs[piece.run].transform = PlaneTransform { cosine, sine, -sine, cosine, piece.origin.x + shift, piece.origin.y }
                * PlaneTransform::translation(0, m_segments[piece.segment].baseline);
        }
    }

    const SvgTextEnvironment& m_environment;
    SvgTextLayout& m_output;
    dom::Element* m_root { nullptr };
    Vector<u16, Pool::Layout> m_text;
    Vector<u8, Pool::Layout> m_levels;
    Vector<TextSegment> m_segments;
    Vector<TextOwner> m_owners;
    Vector<TextPosition> m_positions;
    Vector<TextPiece> m_pieces;
    bool m_collapsibleSpace { true };
    bool m_previousLetter { false };
};

template <class Visit> void visitDecorations(const SvgTextRun& run, Visit visit)
{
    if (!run.decorations || !run.font)
        return;
    const auto& metrics = run.font->metrics();
    const float thickness = metrics.underlineThickness;
    if (run.decorations & kSvgUnderline)
        visit(Rect { 0, metrics.underlinePosition, run.width, thickness });
    if (run.decorations & kSvgOverline)
        visit(Rect { 0, -metrics.ascent, run.width, thickness });
    if (run.decorations & kSvgLineThrough)
        visit(Rect { 0, -metrics.strikeoutPosition, run.width, thickness });
}

class OutlineWriter {
public:
    OutlineWriter(Vector<char>& output, float x, float y)
        : m_output(output)
        , m_x(x)
        , m_y(y)
    {
    }

    void write(const FT_Outline& outline)
    {
        FT_Outline_Funcs functions { &move, &line, &quadratic, &cubic, 0, 0 };
        FT_Outline source = outline;
        FT_Outline_Decompose(&source, &functions, this);
        close();
    }

private:
    void point(const FT_Vector* point)
    {
        char buffer[48];
        const int length = snprintf(buffer, sizeof(buffer), "%.6g %.6g ", static_cast<double>(m_x + point->x / 64.0f),
            static_cast<double>(m_y - point->y / 64.0f));
        if (length > 0 && static_cast<usize>(length) < sizeof(buffer))
            m_output.append(buffer, static_cast<usize>(length));
    }

    void close()
    {
        if (m_open)
            m_output.push('Z');
        m_open = false;
    }

    static int move(const FT_Vector* to, void* self)
    {
        auto& writer = *static_cast<OutlineWriter*>(self);
        writer.close();
        writer.m_open = true;
        writer.m_output.push('M');
        writer.point(to);
        return 0;
    }

    static int line(const FT_Vector* to, void* self)
    {
        auto& writer = *static_cast<OutlineWriter*>(self);
        writer.m_output.push('L');
        writer.point(to);
        return 0;
    }

    static int quadratic(const FT_Vector* control, const FT_Vector* to, void* self)
    {
        auto& writer = *static_cast<OutlineWriter*>(self);
        writer.m_output.push('Q');
        writer.point(control);
        writer.point(to);
        return 0;
    }

    static int cubic(const FT_Vector* first, const FT_Vector* second, const FT_Vector* to, void* self)
    {
        auto& writer = *static_cast<OutlineWriter*>(self);
        writer.m_output.push('C');
        writer.point(first);
        writer.point(second);
        writer.point(to);
        return 0;
    }

    Vector<char>& m_output;
    float m_x;
    float m_y;
    bool m_open { false };
};

}

void layoutSvgText(dom::Element* element, const style::ComputedStyle& style, const SvgTextEnvironment& environment, SvgTextLayout& output)
{
    TextBuilder(environment, output).build(element, style);
}

void appendSvgTextOutline(Vector<char>& output, text::GlyphCache& glyphs, const SvgTextLayout& layout, const SvgTextRun& run)
{
    for (u32 index = run.firstSpan; index < run.firstSpan + run.spanCount; ++index) {
        const auto& span = layout.spans[index];
        for (u32 glyph = span.first; glyph < span.first + span.count; ++glyph) {
            const auto& position = layout.glyphs[glyph];
            if (const auto* outline = glyphs.outline(span.font->rasterFont(), position.glyph))
                OutlineWriter(output, position.x, position.y).write(*outline);
        }
    }
    visitDecorations(run, [&](const Rect& rect) {
        char buffer[128];
        const int length = snprintf(buffer, sizeof(buffer), "M%.6g %.6gH%.6gV%.6gH%.6gZ", static_cast<double>(rect.x), static_cast<double>(rect.y),
            static_cast<double>(rect.right()), static_cast<double>(rect.bottom()), static_cast<double>(rect.x));
        if (length > 0 && static_cast<usize>(length) < sizeof(buffer))
            output.append(buffer, static_cast<usize>(length));
    });
}

void drawSvgText(DisplayList& list, const SvgTextLayout& layout, const SvgTextRun& run, u32 color)
{
    for (u32 index = run.firstSpan; index < run.firstSpan + run.spanCount; ++index) {
        const auto& span = layout.spans[index];
        const float size = span.font->size();
        auto* positions = list.glyphs(span.font->rasterFont(), color, span.count,
            { -size, -size * 2, run.width + size * 2, size * 3 });
        for (u32 glyph = 0; glyph < span.count; ++glyph)
            positions[glyph] = layout.glyphs[span.first + glyph];
    }
    visitDecorations(run, [&](const Rect& rect) { list.fillRect(rect, color); });
}

}
