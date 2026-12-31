#include "css/shorthand_serializer.h"

namespace mh::css {

namespace {

u32 topLevelEnd(StringView text, u32 start, char separator)
{
    u32 depth = 0;
    char quote = 0;
    for (u32 index = start; index < text.length(); ++index) {
        const char c = text.data()[index];
        if (quote) {
            if (c == '\\')
                ++index;
            else if (c == quote)
                quote = 0;
        } else if (c == '"' || c == '\'') {
            quote = c;
        } else if (c == '(' || c == '[') {
            ++depth;
        } else if (c == ')' || c == ']') {
            --depth;
        } else if (c == separator && !depth) {
            return index;
        }
    }
    return static_cast<u32>(text.length());
}

u32 partCount(StringView text, char separator)
{
    u32 count = 1;
    for (u32 end = topLevelEnd(text, 0, separator); end < text.length(); end = topLevelEnd(text, end + 1, separator))
        ++count;
    return count;
}

StringView part(StringView text, u32 index, char separator)
{
    u32 start = 0;
    u32 end = topLevelEnd(text, 0, separator);
    while (index && end < text.length()) {
        start = end + 1;
        end = topLevelEnd(text, start, separator);
        --index;
    }
    return text.substring(start, end - start).trimmedAsciiWhitespace();
}

StringView layerOf(StringView text, u32 layer)
{
    const u32 count = partCount(text, ',');
    return part(text, count == 1 ? 0 : layer % count, ',');
}

template <typename... Names> bool isOneOf(StringView text, const Names&... names)
{
    return ((text == names) || ...);
}

class Writer {
public:
    explicit Writer(Vector<char>& output)
        : m_output(output)
        , m_start(output.size())
    {
    }

    void word(StringView text)
    {
        if (m_output.size() > m_start)
            m_output.push(' ');
        m_output.append(text.data(), text.length());
    }
    void wordUnless(StringView text, StringView initial)
    {
        if (text != initial)
            word(text);
    }
    void slash(StringView text)
    {
        word("/");
        word(text);
    }
    void comma()
    {
        m_output.push(',');
        m_output.push(' ');
        m_start = m_output.size();
    }
    bool isEmpty() const { return m_output.size() == m_start; }

private:
    Vector<char>& m_output;
    usize m_start;
};

void writeQuad(Writer& writer, const StringView* values)
{
    const u32 count = values[1] != values[3] ? 4 : values[0] != values[2] ? 3 : values[0] != values[1] ? 2 : 1;
    for (u32 index = 0; index < count; ++index)
        writer.word(values[index]);
}

void writePair(Writer& writer, StringView first, StringView second)
{
    writer.word(first);
    if (second != first)
        writer.word(second);
}

void writeRadius(Writer& writer, const StringView* values)
{
    StringView horizontal[4], vertical[4];
    bool round = true;
    for (u32 index = 0; index < 4; ++index) {
        horizontal[index] = part(values[index], 0, ' ');
        vertical[index] = partCount(values[index], ' ') > 1 ? part(values[index], 1, ' ') : horizontal[index];
        round = round && horizontal[index] == vertical[index];
    }
    writeQuad(writer, horizontal);
    if (!round) {
        writer.word("/");
        writeQuad(writer, vertical);
    }
}

void writeBackground(Writer& writer, const StringView* values)
{
    enum { Image, X, Y, Size, Repeat, Attachment, Origin, Clip, Color };
    static constexpr u32 kOrder[] = { Image, Repeat, Attachment, X, Y };
    const u32 layers = partCount(values[Image], ',');
    for (u32 layer = 0; layer < layers; ++layer) {
        if (layer)
            writer.comma();
        if (layer + 1 == layers)
            writer.word(values[Color]);
        for (u32 index : kOrder)
            writer.word(layerOf(values[index], layer));
        writer.slash(layerOf(values[Size], layer));
        writer.word(layerOf(values[Origin], layer));
        writer.word(layerOf(values[Clip], layer));
    }
}

void writeMask(Writer& writer, const StringView* values)
{
    enum { Image, X, Y, Size, Repeat, Origin, Clip, Composite, Mode };
    const u32 layers = partCount(values[Image], ',');
    for (u32 layer = 0; layer < layers; ++layer) {
        if (layer)
            writer.comma();
        const StringView x = layerOf(values[X], layer), y = layerOf(values[Y], layer), size = layerOf(values[Size], layer);
        const StringView origin = layerOf(values[Origin], layer), clip = layerOf(values[Clip], layer);
        writer.wordUnless(layerOf(values[Image], layer), "none");
        if (x != "0%" || y != "0%" || size != "auto") {
            writer.word(x);
            writer.word(y);
            if (size != "auto")
                writer.slash(size);
        }
        writer.wordUnless(layerOf(values[Repeat], layer), "repeat");
        if (origin != "border-box" || clip != "border-box")
            writePair(writer, origin, clip);
        writer.wordUnless(layerOf(values[Composite], layer), "add");
        writer.wordUnless(layerOf(values[Mode], layer), "match-source");
        if (writer.isEmpty())
            writer.word("none");
    }
}

void writePositions(Writer& writer, StringView x, StringView y)
{
    const u32 horizontal = partCount(x, ','), vertical = partCount(y, ',');
    const u32 layers = horizontal > vertical ? horizontal : vertical;
    for (u32 layer = 0; layer < layers; ++layer) {
        if (layer)
            writer.comma();
        writer.word(layerOf(x, layer));
        writer.word(layerOf(y, layer));
    }
}

bool fontStretchKeyword(StringView value, StringView& keyword)
{
    static const StringView kNames[][2] = {
        { "100%", "normal" }, { "50%", "ultra-condensed" }, { "62.5%", "extra-condensed" }, { "75%", "condensed" },
        { "87.5%", "semi-condensed" }, { "112.5%", "semi-expanded" }, { "125%", "expanded" }, { "150%", "extra-expanded" }, { "200%", "ultra-expanded" },
    };
    for (const auto& name : kNames) {
        if (value == name[0] || value == name[1]) {
            keyword = name[1];
            return true;
        }
    }
    return false;
}

bool writeFont(Writer& writer, const StringView* values)
{
    enum { Style, Caps, Weight, Stretch, Size, LineHeight, Family, FirstReset, Kerning = 15, OpticalSizing, SizeAdjust, LastReset };
    for (u32 index = FirstReset; index <= LastReset; ++index) {
        const StringView initial = index == Kerning || index == OpticalSizing ? StringView("auto") : index == SizeAdjust ? StringView("none") : StringView("normal");
        if (values[index] != initial)
            return false;
    }
    StringView stretch;
    if (!isOneOf(values[Caps], "normal", "small-caps") || !fontStretchKeyword(values[Stretch], stretch))
        return false;
    writer.wordUnless(values[Style], "normal");
    writer.wordUnless(values[Caps], "normal");
    if (!isOneOf(values[Weight], "normal", "400"))
        writer.word(values[Weight]);
    writer.wordUnless(stretch, "normal");
    writer.word(values[Size]);
    if (values[LineHeight] != "normal")
        writer.slash(values[LineHeight]);
    writer.word(values[Family]);
    return true;
}

bool writeFontVariant(Writer& writer, const StringView* values)
{
    enum { Caps, Numeric, Ligatures, Count = 7 };
    writer.wordUnless(values[Ligatures], "normal");
    writer.wordUnless(values[Caps], "normal");
    writer.wordUnless(values[Numeric], "normal");
    for (u32 index = Ligatures + 1; index < Count; ++index)
        writer.wordUnless(values[index], "normal");
    if (writer.isEmpty())
        writer.word("normal");
    if (values[Ligatures] != "none")
        return true;
    for (u32 index = 0; index < Count; ++index) {
        if (index != Ligatures && values[index] != "normal")
            return false;
    }
    return true;
}

bool writeWhiteSpace(Writer& writer, StringView collapse, StringView mode)
{
    const bool wraps = mode == "wrap";
    if (collapse == "collapse")
        writer.word(wraps ? StringView("normal") : StringView("nowrap"));
    else if (collapse == "preserve")
        writer.word(wraps ? StringView("pre-wrap") : StringView("pre"));
    else if (collapse == "preserve-breaks" && wraps)
        writer.word("pre-line");
    else if (collapse == "break-spaces" && wraps)
        writer.word("break-spaces");
    else
        writePair(writer, collapse, mode);
    return true;
}

StringView impliedLine(StringView start)
{
    const char first = start.data()[0];
    const bool number = (first >= '0' && first <= '9') || first == '-' || first == '+';
    return number || topLevelEnd(start, 0, ' ') < start.length() ? StringView("auto") : start;
}

void writeLines(Writer& writer, const StringView* values, u32 count)
{
    if (count == 4 && values[3] == impliedLine(values[1]))
        count = 3;
    if (count == 3 && values[2] == impliedLine(values[0]))
        count = 2;
    if (count == 2 && values[1] == impliedLine(values[0]))
        count = 1;
    writer.word(values[0]);
    for (u32 index = 1; index < count; ++index)
        writer.slash(values[index]);
}

bool writeGridTemplate(Writer& writer, StringView rows, StringView columns, StringView areas)
{
    if (areas == "none") {
        writer.word(rows);
        if (rows != "none" || columns != "none")
            writer.slash(columns);
        return true;
    }
    const u32 count = partCount(areas, ' ');
    if (partCount(rows, ' ') != count)
        return false;
    for (u32 index = 0; index < count; ++index) {
        const StringView size = part(rows, index, ' ');
        if (size.startsWith("[") || size.startsWith("repeat("))
            return false;
        writer.word(part(areas, index, ' '));
        writer.wordUnless(size, "auto");
    }
    if (columns != "none")
        writer.slash(columns);
    return true;
}

bool writeGrid(Writer& writer, const StringView* values)
{
    enum { Rows, Columns, Areas, AutoRows, AutoColumns, Flow };
    const StringView flow = values[Flow];
    if (flow == "row" && values[AutoRows] == "auto" && values[AutoColumns] == "auto")
        return writeGridTemplate(writer, values[Rows], values[Columns], values[Areas]);
    if (values[Areas] != "none")
        return false;
    const bool dense = flow.find("dense") != StringView::kNotFound;
    const auto writeFlow = [&](StringView size) {
        writer.word("auto-flow");
        if (dense)
            writer.word("dense");
        writer.wordUnless(size, "auto");
    };
    if (!flow.startsWith("column")) {
        if (values[Rows] != "none" || values[AutoColumns] != "auto")
            return false;
        writeFlow(values[AutoRows]);
        writer.slash(values[Columns]);
        return true;
    }
    if (values[Columns] != "none" || values[AutoRows] != "auto")
        return false;
    writer.word(values[Rows]);
    writer.word("/");
    writeFlow(values[AutoColumns]);
    return true;
}

void writeTransition(Writer& writer, const StringView* values)
{
    enum { Property, Duration, Timing, Delay, Behavior };
    const u32 layers = partCount(values[Property], ',');
    for (u32 layer = 0; layer < layers; ++layer) {
        if (layer)
            writer.comma();
        const StringView duration = layerOf(values[Duration], layer), delay = layerOf(values[Delay], layer);
        writer.wordUnless(layerOf(values[Property], layer), "all");
        if (duration != "0s" || delay != "0s")
            writer.word(duration);
        writer.wordUnless(layerOf(values[Timing], layer), "ease");
        writer.wordUnless(delay, "0s");
        writer.wordUnless(layerOf(values[Behavior], layer), "normal");
        if (writer.isEmpty())
            writer.word("all");
    }
}

bool writeAnimation(Writer& writer, const StringView* values)
{
    enum { Duration, Timing, Delay, Iterations, Direction, Fill, State, Name, Timeline, RangeStart, RangeEnd, Composition };
    if (values[Timeline] != "auto" || values[RangeStart] != "normal" || values[RangeEnd] != "normal" || values[Composition] != "replace")
        return false;
    const u32 layers = partCount(values[Name], ',');
    for (u32 layer = 0; layer < layers; ++layer) {
        if (layer)
            writer.comma();
        const StringView duration = layerOf(values[Duration], layer), delay = layerOf(values[Delay], layer);
        if (!isOneOf(duration, "0s", "auto") || delay != "0s")
            writer.word(duration == "auto" ? StringView("0s") : duration);
        writer.wordUnless(layerOf(values[Timing], layer), "ease");
        writer.wordUnless(delay, "0s");
        writer.wordUnless(layerOf(values[Iterations], layer), "1");
        writer.wordUnless(layerOf(values[Direction], layer), "normal");
        writer.wordUnless(layerOf(values[Fill], layer), "none");
        writer.wordUnless(layerOf(values[State], layer), "running");
        const StringView name = layerOf(values[Name], layer);
        if (name != "none" || writer.isEmpty())
            writer.word(name);
    }
    return true;
}

void writeRange(Writer& writer, const StringView* values)
{
    const u32 layers = partCount(values[0], ',');
    for (u32 layer = 0; layer < layers; ++layer) {
        if (layer)
            writer.comma();
        const StringView start = layerOf(values[0], layer), end = layerOf(values[1], layer);
        const StringView name = part(start, 0, ' ');
        const bool named = name != "normal" && name.data()[0] >= 'a' && name.data()[0] <= 'z' && name.find('(') == StringView::kNotFound;
        writer.word(start);
        writer.wordUnless(end, named ? name : StringView("normal"));
    }
}

bool allEqual(const StringView* values, u32 count)
{
    for (u32 index = 1; index < count; ++index) {
        if (values[index] != values[0])
            return false;
    }
    return true;
}

bool write(PropertyId shorthand, const StringView* values, u32 count, StringView currentColor, Writer& writer)
{
    switch (shorthand) {
    case PropertyId::Margin:
    case PropertyId::Padding:
    case PropertyId::Inset:
    case PropertyId::BorderWidth:
    case PropertyId::BorderStyle:
    case PropertyId::BorderColor:
    case PropertyId::ScrollMargin:
    case PropertyId::ScrollPadding:
        writeQuad(writer, values);
        return true;
    case PropertyId::BorderBlock:
    case PropertyId::BorderInline:
        for (u32 index = 0; index < count; index += 2) {
            if (values[index] != values[index + 1])
                return false;
            writer.word(values[index]);
        }
        return true;
    case PropertyId::Border:
        for (u32 index = 0; index < 12; index += 4) {
            if (!allEqual(values + index, 4))
                return false;
            writer.word(values[index]);
        }
        return values[12] == "none";
    case PropertyId::BorderTop:
    case PropertyId::BorderRight:
    case PropertyId::BorderBottom:
    case PropertyId::BorderLeft:
    case PropertyId::BorderBlockStart:
    case PropertyId::BorderBlockEnd:
    case PropertyId::BorderInlineStart:
    case PropertyId::BorderInlineEnd:
    case PropertyId::Outline:
    case PropertyId::TextEmphasis:
    case PropertyId::WebkitTextStroke:
    case PropertyId::ListStyle:
    case PropertyId::Flex:
    case PropertyId::FlexFlow:
        for (u32 index = 0; index < count; ++index)
            writer.word(values[index]);
        return true;
    case PropertyId::ColumnRule:
        writer.word(values[0]);
        writer.wordUnless(values[1], "none");
        writer.word(values[2]);
        return true;
    case PropertyId::BorderRadius:
        writeRadius(writer, values);
        return true;
    case PropertyId::BorderImage:
        writer.word(values[0]);
        if (values[0] == "none" && isOneOf(values[1], "100%") && values[2] == "1" && isOneOf(values[3], "0", "0px") && values[4] == "stretch")
            return true;
        writer.word(values[1]);
        writer.slash(values[2]);
        writer.slash(values[3]);
        writer.word(values[4]);
        return true;
    case PropertyId::Background:
        writeBackground(writer, values);
        return true;
    case PropertyId::Mask:
        writeMask(writer, values);
        return true;
    case PropertyId::BackgroundPosition:
    case PropertyId::MaskPosition:
        writePositions(writer, values[0], values[1]);
        return true;
    case PropertyId::Font:
        return writeFont(writer, values);
    case PropertyId::FontVariant:
        return writeFontVariant(writer, values);
    case PropertyId::FontSynthesis: {
        static const StringView kNames[] = { "weight", "style", "small-caps", "position" };
        for (u32 index = 0; index < count; ++index) {
            if (values[index] != "none")
                writer.word(kNames[index]);
        }
        if (writer.isEmpty())
            writer.word("none");
        return true;
    }
    case PropertyId::WhiteSpace:
        return writeWhiteSpace(writer, values[0], values[1]);
    case PropertyId::TextWrap:
        if (values[0] != "wrap" || values[1] == "auto")
            writer.word(values[0]);
        writer.wordUnless(values[1], "auto");
        return true;
    case PropertyId::TextDecoration:
        writer.word(values[0]);
        writer.wordUnless(values[3], "auto");
        writer.wordUnless(values[1], "solid");
        if (values[2] != currentColor)
            writer.word(values[2]);
        return true;
    case PropertyId::TextBox:
        if (values[0] == "none" && values[1] == "auto")
            writer.word("normal");
        else if (values[1] == "auto")
            writer.word(values[0]);
        else {
            writer.wordUnless(values[0], "trim-both");
            writer.word(values[1]);
        }
        return true;
    case PropertyId::GridRow:
    case PropertyId::GridColumn:
    case PropertyId::GridArea:
        writeLines(writer, values, count);
        return true;
    case PropertyId::GridTemplate:
        return writeGridTemplate(writer, values[0], values[1], values[2]);
    case PropertyId::Grid:
        return writeGrid(writer, values);
    case PropertyId::Transition:
        writeTransition(writer, values);
        return true;
    case PropertyId::Animation:
        return writeAnimation(writer, values);
    case PropertyId::AnimationRange:
        writeRange(writer, values);
        return true;
    case PropertyId::ScrollTimeline:
    case PropertyId::ViewTimeline:
        writer.word(values[0]);
        writer.wordUnless(values[1], "block");
        if (count > 2)
            writer.wordUnless(values[2], "auto");
        return true;
    case PropertyId::Columns:
        writer.wordUnless(values[0], "auto");
        if (values[1] != "auto" || writer.isEmpty())
            writer.word(values[1]);
        return true;
    case PropertyId::Container:
        writer.word(values[0]);
        if (values[1] != "normal")
            writer.slash(values[1]);
        return true;
    case PropertyId::Offset:
        writer.wordUnless(values[0], "normal");
        writer.word(values[1]);
        writer.word(values[2]);
        writer.word(values[3]);
        if (values[4] != "auto")
            writer.slash(values[4]);
        return true;
    case PropertyId::Marker:
        writer.word(values[0]);
        return allEqual(values, count);
    case PropertyId::PositionTry:
        writer.wordUnless(values[0], "normal");
        writer.word(values[1]);
        return true;
    default:
        if (count == 1)
            writer.word(values[0]);
        else if (count == 2)
            writePair(writer, values[0], values[1]);
        return count == 1 || count == 2;
    }
}

}

namespace {

void writeChanged(PropertyId shorthand, const StringView* values, Writer& writer)
{
    const ShorthandInfo& info = shorthandInfo(shorthand);
    StringView keyword = values[0];
    for (u32 index = 0; index < info.longhandCount; ++index) {
        const StringView initial = StringView::fromCString(propertyInfo(kShorthandLonghands[info.longhandOffset + index]).initial);
        writer.wordUnless(values[index], initial);
        if (values[index] == "none")
            keyword = values[index];
    }
    if (writer.isEmpty())
        writer.word(shorthand == PropertyId::ListStyle ? values[0] : keyword);
}

void writeChangedBackground(Writer& writer, const StringView* values)
{
    enum { Image, X, Y, Size, Repeat, Attachment, Origin, Clip, Color };
    const u32 layers = partCount(values[Image], ',');
    for (u32 layer = 0; layer < layers; ++layer) {
        if (layer)
            writer.comma();
        const StringView x = layerOf(values[X], layer), y = layerOf(values[Y], layer), size = layerOf(values[Size], layer);
        const StringView origin = layerOf(values[Origin], layer), clip = layerOf(values[Clip], layer);
        writer.wordUnless(layerOf(values[Image], layer), "none");
        if (x != "0%" || y != "0%" || size != "auto") {
            writer.word(x);
            writer.word(y);
            if (size != "auto")
                writer.slash(size);
        }
        writer.wordUnless(layerOf(values[Repeat], layer), "repeat");
        writer.wordUnless(layerOf(values[Attachment], layer), "scroll");
        if (origin != "padding-box" || clip != "border-box")
            writePair(writer, origin, clip);
        if (layer + 1 == layers)
            writer.wordUnless(values[Color], "transparent");
        if (writer.isEmpty())
            writer.word("none");
    }
}

bool sameLayers(const StringView* values, u32 first, u32 last)
{
    for (u32 index = first; index < last; ++index) {
        if (partCount(values[index], ',') != partCount(values[0], ','))
            return false;
    }
    return true;
}

bool writeAsWritten(PropertyId shorthand, const StringView* values, u32 count, Writer& writer)
{
    switch (shorthand) {
    case PropertyId::Border: {
        for (u32 index = 0; index < 12; index += 4) {
            if (!allEqual(values + index, 4))
                return false;
        }
        const StringView sides[] = { values[0], values[4], values[8] };
        writeChanged(PropertyId::BorderTop, sides, writer);
        return values[12] == "none";
    }
    case PropertyId::BorderTop:
    case PropertyId::BorderRight:
    case PropertyId::BorderBottom:
    case PropertyId::BorderLeft:
    case PropertyId::BorderBlockStart:
    case PropertyId::BorderBlockEnd:
    case PropertyId::BorderInlineStart:
    case PropertyId::BorderInlineEnd:
    case PropertyId::Outline:
    case PropertyId::ColumnRule:
    case PropertyId::TextEmphasis:
    case PropertyId::WebkitTextStroke:
    case PropertyId::ListStyle:
    case PropertyId::FlexFlow:
        writeChanged(shorthand, values, writer);
        return true;
    case PropertyId::Background:
        if (!sameLayers(values, 1, 8))
            return false;
        writeChangedBackground(writer, values);
        return true;
    case PropertyId::Mask:
        return sameLayers(values, 1, 8) && write(shorthand, values, count, "currentcolor", writer);
    case PropertyId::Transition:
        return sameLayers(values, 1, count) && write(shorthand, values, count, "currentcolor", writer);
    case PropertyId::Animation:
        return sameLayers(values, 1, 8) && write(shorthand, values, count, "currentcolor", writer);
    default:
        return write(shorthand, values, count, "currentcolor", writer);
    }
}

}

bool serializeWrittenShorthand(PropertyId shorthand, const StringView* longhands, Vector<char>& output)
{
    const usize start = output.size();
    Writer writer(output);
    if (writeAsWritten(shorthand, longhands, shorthandInfo(shorthand).longhandCount, writer))
        return true;
    output.resize(start);
    return false;
}

bool serializeShorthand(PropertyId shorthand, const StringView* longhands, StringView currentColor, Vector<char>& output)
{
    const usize start = output.size();
    const u32 count = shorthandInfo(shorthand).longhandCount;
    for (u32 index = 0; index < count; ++index) {
        if (longhands[index].isEmpty())
            return false;
    }
    Writer writer(output);
    if (write(shorthand, longhands, count, currentColor, writer))
        return true;
    output.resize(start);
    return false;
}

}
