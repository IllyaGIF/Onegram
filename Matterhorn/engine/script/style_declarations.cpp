#include "script/style_declarations.h"

#include "css/color.h"
#include "css/shorthand_serializer.h"
#include "css/stylesheet.h"
#include "style/computed_value.h"

namespace mh::script {

namespace {

constexpr u32 kMaximumLonghands = 24;

void append(Vector<char>& output, StringView text) { output.append(text.data(), text.length()); }

StringView view(const Vector<char>& text) { return StringView(text.data(), text.size()); }

void appendWritten(css::PropertyId property, const css::Value& value, Arena& arena, Vector<char>& output)
{
    css::Value initial;
    if (value.isOmitted() && css::parseInitialValue(property, arena, initial))
        style::serializeWrittenValue(property, initial, output);
    else if (property == css::PropertyId::Invalid)
        style::serializeCssValue(value, output);
    else
        style::serializeWrittenValue(property, value, output);
}

class Entries {
public:
    explicit Entries(Arena& arena)
        : m_arena(arena)
    {
    }

    void add(const css::Declaration& declaration, StringView customName = StringView())
    {
        const bool custom = declaration.flags & css::kDeclarationCustom;
        if (!m_text.isEmpty())
            m_text.push('\0');
        append(m_text, custom ? customName : css::propertyName(declaration.property));
        m_text.push('\0');
        const bool joined = (declaration.flags & css::kDeclarationPending) && declaration.value.detail;
        if (!joined)
            appendWritten(custom ? css::PropertyId::Invalid : declaration.property, declaration.value, m_arena, m_text);
        m_text.push('\0');
        if (declaration.flags & css::kDeclarationImportant)
            append(m_text, "important");
        m_text.push('\0');
        if (joined)
            append(m_text, css::propertyName(static_cast<css::PropertyId>(declaration.value.detail)));
        m_text.push('\0');
        if (joined)
            append(m_text, declaration.value.text());
    }

    static bool isPlain(const css::Declaration& declaration, css::PropertyId property)
    {
        return declaration.property == property && !(declaration.flags & (css::kDeclarationCustom | css::kDeclarationPending | css::kDeclarationImportant));
    }

    js::Value text(js::Context* context) const { return js::newStringLen(context, m_text.data(), m_text.size()); }

private:
    Arena& m_arena;
    Vector<char> m_text;
};

bool isWholeValue(const css::TokenList& tokens)
{
    u32 depth = 0;
    for (const css::Token& token : tokens) {
        if (token.type == css::TokenType::BadString || token.type == css::TokenType::BadUrl)
            return false;
        if (token.opensBlock()) {
            ++depth;
        } else if (token.type == css::TokenType::RightParen || token.type == css::TokenType::RightBracket || token.type == css::TokenType::RightBrace) {
            if (!depth)
                return false;
            --depth;
        } else if (!depth && (token.type == css::TokenType::Semicolon || token.isDelim('!'))) {
            return false;
        }
    }
    return true;
}

const css::PropertyId* longhandsOf(css::PropertyId shorthand, u32& count)
{
    struct Table {
        struct Range {
            u16 first;
            u16 count;
        };

        Range ranges[css::kPropertyCount - css::kLonghandCount];
        Vector<css::PropertyId> longhands;

        Table()
        {
            for (u32 id = css::kLonghandCount; id < css::kPropertyCount; ++id) {
                const css::ShorthandInfo& info = css::shorthandInfo(static_cast<css::PropertyId>(id));
                Range& range = ranges[id - css::kLonghandCount];
                range.first = static_cast<u16>(longhands.size());
                for (u32 index = 0; index < info.longhandCount; ++index) {
                    const css::PropertyId longhand = css::kShorthandLonghands[info.longhandOffset + index];
                    if (css::isAvailable(longhand))
                        longhands.push(longhand);
                }
                range.count = static_cast<u16>(longhands.size() - range.first);
            }
        }
    };
    static const Table table;
    const Table::Range& range = table.ranges[static_cast<u32>(shorthand) - css::kLonghandCount];
    count = range.count;
    return table.longhands.data() + range.first;
}

}

js::Value styleDeclarations(js::Context* context, AtomTable& atoms, StringView text, bool quirks)
{
    Arena arena(Pool::Style, 4 * 1024);
    css::StyleSheetParseOptions options { atoms };
    options.quirks = quirks;
    css::DeclarationBlock block;
    css::parseDeclarationList(text, options, arena, block);
    Entries entries(arena);
    const auto isOverridden = [&](const css::Declaration& declaration) {
        for (u32 index = 0; block.hasImportant && index < block.count; ++index) {
            const css::Declaration& other = block.items[index];
            if ((other.flags & css::kDeclarationImportant) && other.property == declaration.property && other.name == declaration.name)
                return !(declaration.flags & css::kDeclarationImportant);
        }
        return false;
    };
    for (u32 index = 0; index < block.count; ++index) {
        const css::Declaration& declaration = block.items[index];
        if (isOverridden(declaration))
            continue;
        entries.add(declaration, declaration.flags & css::kDeclarationCustom ? atoms.string(declaration.name) : StringView());
    }
    return entries.text(context);
}

StyleValueCache::Outcome StyleValueCache::find(css::PropertyId property, StringView written, bool quirks, StringView& result)
{
    const bool kept = written.length() <= kMaximumLength;
    u32 hash = static_cast<u32>(property) * 0x9e3779b1u;
    for (usize index = 0; kept && index < written.length(); ++index)
        hash = (hash ^ static_cast<u8>(written[index])) * 0x01000193u;
    Entry& entry = m_entries[(hash * 0x9e3779b1u) >> kEntryShift];
    if (kept && entry.outcome != Outcome::Unknown && entry.property == static_cast<u16>(property) && entry.quirks == quirks
        && StringView(entry.written, entry.writtenLength) == written) {
        result = StringView(entry.result, entry.resultLength);
        return entry.outcome;
    }
    Arena arena(Pool::Style, 4 * 1024);
    css::TokenList tokens;
    css::tokenize(written, arena, tokens);
    css::PropertySink sink;
    const css::PropertyParserContext parser { arena, quirks };
    Outcome outcome = Outcome::Rejected;
    m_longResult.clear();
    if (isWholeValue(tokens) && css::parseProperty(property, tokens, written, { 0, static_cast<u32>(tokens.size()) }, false, parser, sink)) {
        if (sink.count != 1 || !Entries::isPlain(sink.items[0], property))
            return Outcome::Unknown;
        appendWritten(property, sink.items[0].value, arena, m_longResult);
        if (m_longResult.isEmpty() || view(m_longResult).find('\0') != StringView::kNotFound)
            return Outcome::Unknown;
        outcome = Outcome::Written;
    }
    result = view(m_longResult);
    if (kept && result.length() <= kMaximumLength) {
        entry = { static_cast<u16>(property), static_cast<u8>(written.length()), static_cast<u8>(result.length()), outcome, quirks, {}, {} };
        memcpy(entry.written, written.data(), written.length());
        memcpy(entry.result, result.data(), result.length());
    }
    return outcome;
}

namespace {

struct PropertyRelations {
    static constexpr usize kMaximumShorthands = 6;

    u8 group { 0 };
    u8 shorthandCount { 0 };
    css::PropertyId shorthands[kMaximumShorthands] {};
};

const PropertyRelations& relationsOf(css::PropertyId property)
{
    struct Table {
        PropertyRelations items[css::kLonghandCount];

        Table()
        {
            for (u32 id = 0; id < css::kLonghandCount; ++id)
                items[id].group = css::kPropertyInfo[id].logicalGroup;
            for (u32 group = 1; group < 16; ++group) {
                for (css::PropertyId physical : css::kLogicalGroups[group].physical) {
                    PropertyRelations& related = items[static_cast<u32>(physical)];
                    if (physical != css::PropertyId::Invalid && !related.group)
                        related.group = static_cast<u8>(group);
                }
            }
            for (u32 id = css::kLonghandCount; id < css::kPropertyCount; ++id) {
                u32 count;
                const css::PropertyId* longhands = longhandsOf(static_cast<css::PropertyId>(id), count);
                for (u32 index = 0; count <= kMaximumLonghands && index < count; ++index) {
                    PropertyRelations& related = items[static_cast<u32>(longhands[index])];
                    if (related.shorthandCount < PropertyRelations::kMaximumShorthands)
                        related.shorthands[related.shorthandCount] = static_cast<css::PropertyId>(id);
                    ++related.shorthandCount;
                }
            }
        }
    };
    static const Table table;
    return table.items[static_cast<u32>(property)];
}

struct SerializedDeclaration {
    StringView name;
    usize start;
    usize valueStart;
    usize valueEnd;
};

enum class DeclarationStep : u8 { Found, Finished, Unreadable };

DeclarationStep nextDeclaration(StringView text, usize& position, SerializedDeclaration& declaration)
{
    if (position >= text.length())
        return DeclarationStep::Finished;
    declaration.start = position;
    while (position < text.length() && text[position] != ':')
        ++position;
    declaration.name = StringView(text.data() + declaration.start, position - declaration.start);
    if (position + 2 >= text.length() || text[position + 1] != ' ')
        return DeclarationStep::Unreadable;
    declaration.valueStart = position += 2;
    u32 depth = 0;
    for (; position < text.length(); ++position) {
        switch (text[position]) {
        case '(':
            ++depth;
            break;
        case ')':
            if (!depth--)
                return DeclarationStep::Unreadable;
            break;
        case '"': case '\'': case '\\': case '[': case ']': case '{': case '}': case '!':
            return DeclarationStep::Unreadable;
        case ';':
            if (depth)
                return DeclarationStep::Unreadable;
            declaration.valueEnd = position++;
            if (position < text.length() && text[position++] != ' ')
                return DeclarationStep::Unreadable;
            return DeclarationStep::Found;
        }
    }
    return DeclarationStep::Unreadable;
}

bool includes(css::PropertyId shorthand, css::PropertyId property)
{
    u32 count;
    const css::PropertyId* longhands = longhandsOf(shorthand, count);
    for (u32 index = 0; index < count; ++index) {
        if (longhands[index] == property)
            return true;
    }
    return false;
}

struct DeclarationPlace {
    SerializedDeclaration own;
    bool found { false };
};

bool locateDeclaration(StringView text, css::PropertyId property, bool editing, DeclarationPlace& place)
{
    const PropertyRelations& relations = relationsOf(property);
    if (relations.shorthandCount > PropertyRelations::kMaximumShorthands)
        return false;
    const StringView wanted = css::propertyName(property);
    u32 present[PropertyRelations::kMaximumShorthands] {};
    usize position = 0;
    for (;;) {
        SerializedDeclaration declaration;
        switch (nextDeclaration(text, position, declaration)) {
        case DeclarationStep::Unreadable:
            return false;
        case DeclarationStep::Finished:
            for (u32 index = 0; editing && index < relations.shorthandCount; ++index) {
                u32 count;
                longhandsOf(relations.shorthands[index], count);
                if (present[index] + 1 >= count)
                    return false;
            }
            return true;
        case DeclarationStep::Found:
            break;
        }
        if (declaration.name == wanted) {
            place.own = declaration;
            place.found = true;
            continue;
        }
        if ((!relations.shorthandCount && !relations.group) || (declaration.name.length() > 2 && declaration.name[0] == '-' && declaration.name[1] == '-'))
            continue;
        const css::PropertyId other = css::lookupProperty(declaration.name);
        if (other == css::PropertyId::Invalid || css::isShorthand(other) || (editing && relations.group && relationsOf(other).group == relations.group))
            return false;
        for (u32 index = 0; index < relations.shorthandCount; ++index)
            present[index] += includes(relations.shorthands[index], other);
    }
}

}

StyleEdit editSerializedStyle(StringView text, css::PropertyId property, StringView value, Vector<char>& output)
{
    DeclarationPlace place;
    if (!locateDeclaration(text, property, true, place))
        return StyleEdit::Declined;
    const SerializedDeclaration& own = place.own;
    if (!place.found) {
        if (value.isEmpty())
            return StyleEdit::Unchanged;
        append(output, text);
        if (!text.isEmpty())
            output.push(' ');
        append(output, css::propertyName(property));
        output.append(": ", 2);
        append(output, value);
        output.push(';');
        return StyleEdit::Changed;
    }
    if (StringView(text.data() + own.valueStart, own.valueEnd - own.valueStart) == value)
        return StyleEdit::Unchanged;
    if (value.isEmpty()) {
        usize head = own.start;
        usize tail = own.valueEnd + 1;
        if (tail < text.length())
            ++tail;
        else if (head)
            --head;
        output.append(text.data(), head);
        output.append(text.data() + tail, text.length() - tail);
        return StyleEdit::Changed;
    }
    output.append(text.data(), own.valueStart);
    append(output, value);
    output.append(text.data() + own.valueEnd, text.length() - own.valueEnd);
    return StyleEdit::Changed;
}

bool readSerializedStyle(StringView text, css::PropertyId property, StringView& value)
{
    DeclarationPlace place;
    if (!locateDeclaration(text, property, false, place))
        return false;
    value = place.found ? StringView(text.data() + place.own.valueStart, place.own.valueEnd - place.own.valueStart) : StringView();
    return true;
}

js::Value styleValue(js::Context* context, StringView name, js::Value written, bool quirks)
{
    Vector<char> source;
    if (!js::appendText(context, written, source))
        return js::kException;
    const StringView value = view(source);
    const css::PropertyId property = css::lookupProperty(name);
    if (property == css::PropertyId::Invalid)
        return js::kUndefined;
    Arena arena(Pool::Style, 4 * 1024);
    css::TokenList tokens;
    css::tokenize(value, arena, tokens);
    css::PropertySink sink;
    const css::PropertyParserContext parser { arena, quirks };
    if (!isWholeValue(tokens) || !css::parseProperty(property, tokens, value, { 0, static_cast<u32>(tokens.size()) }, false, parser, sink))
        return js::kUndefined;
    if (sink.count == 1 && Entries::isPlain(sink.items[0], property)) {
        Vector<char> output;
        appendWritten(property, sink.items[0].value, arena, output);
        if (!output.isEmpty() && view(output).find('\0') == StringView::kNotFound)
            return view(output) == value ? written : js::newStringLen(context, output.data(), output.size());
    }
    Entries entries(arena);
    for (u32 index = 0; index < sink.count; ++index)
        entries.add(sink.items[index]);
    return entries.text(context);
}

js::Value styleCustomValue(js::Context* context, StringView value)
{
    Arena arena(Pool::Style, 1024);
    css::TokenList tokens;
    css::tokenize(value, arena, tokens);
    return js::newBool(context, isWholeValue(tokens));
}

js::Value styleProperty(js::Context* context, StringView name)
{
    const css::PropertyId property = css::lookupProperty(name);
    if (property == css::PropertyId::Invalid)
        return js::kNull;
    const auto text = [&](css::PropertyId id) {
        const StringView value = css::propertyName(id);
        return js::newStringLen(context, value.data(), value.length());
    };
    const js::Value longhands = js::newArray(context), shorthands = js::newArray(context);
    if (js::isException(longhands) || js::isException(shorthands))
        return js::kException;
    u32 group = 0;
    bool logical = false;
    if (css::isShorthand(property)) {
        u32 count;
        const css::PropertyId* ids = longhandsOf(property, count);
        for (u32 index = 0; index < count; ++index) {
            if (js::defineElement(context, longhands, index, text(ids[index]), js::kOpenProperty) < 0)
                return js::kException;
        }
    } else {
        const css::PropertyInfo& info = css::propertyInfo(property);
        logical = info.logical();
        group = info.logicalGroup;
        for (u32 candidate = 1; !group && candidate < 16; ++candidate) {
            for (css::PropertyId physical : css::kLogicalGroups[candidate].physical) {
                if (physical == property)
                    group = candidate;
            }
        }
        u32 found = 0;
        for (u32 size = kMaximumLonghands; size; --size) {
            for (u32 id = css::kLonghandCount; id < css::kPropertyCount; ++id) {
                u32 count;
                const css::PropertyId* ids = longhandsOf(static_cast<css::PropertyId>(id), count);
                if (count != size)
                    continue;
                for (u32 index = 0; index < count; ++index) {
                    if (ids[index] == property && js::defineElement(context, shorthands, found++, text(static_cast<css::PropertyId>(id)), js::kOpenProperty) < 0)
                        return js::kException;
                }
            }
        }
    }
    const js::Value items[] = { text(property), longhands, shorthands, js::newInt32(context, static_cast<i32>(group)), js::newBool(context, logical), js::newInt32(context, css::isShorthand(property) ? -1 : static_cast<i32>(property)) };
    return js::newArrayFrom(context, 6, items);
}

js::Value styleNames(js::Context* context)
{
    const js::Value names = js::newArray(context);
    if (js::isException(names))
        return js::kException;
    u32 count = 0;
    for (u32 id = 0; id < css::kLonghandCount; ++id) {
        const auto property = static_cast<css::PropertyId>(id);
        const StringView name = css::propertyName(property);
        if (property != css::PropertyId::Invalid && css::lookupProperty(name) == property && js::defineElement(context, names, count++, js::newStringLen(context, name.data(), name.length()), js::kOpenProperty) < 0)
            return js::kException;
    }
    return names;
}

js::Value styleShorthand(js::Context* context, StringView name, int count, const js::Value* values)
{
    const css::PropertyId shorthand = css::lookupProperty(name);
    if (shorthand == css::PropertyId::Invalid || !css::isShorthand(shorthand))
        return js::kUndefined;
    u32 available;
    longhandsOf(shorthand, available);
    const css::ShorthandInfo& info = css::shorthandInfo(shorthand);
    if (count != static_cast<int>(available) || info.longhandCount > kMaximumLonghands)
        return js::kUndefined;
    Vector<char> texts[kMaximumLonghands];
    StringView views[kMaximumLonghands];
    for (u32 index = 0, given = 0; index < info.longhandCount; ++index) {
        const css::PropertyId longhand = css::kShorthandLonghands[info.longhandOffset + index];
        if (!css::isAvailable(longhand)) {
            views[index] = StringView::fromCString(css::propertyInfo(longhand).initial);
            continue;
        }
        if (!js::appendText(context, values[given++], texts[index]))
            return js::kException;
        views[index] = view(texts[index]);
    }
    Vector<char> output;
    if (!css::serializeWrittenShorthand(shorthand, views, output))
        output.clear();
    return js::newStringLen(context, output.data(), output.size());
}

}
