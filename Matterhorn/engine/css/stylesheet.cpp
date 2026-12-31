#include "css/stylesheet.h"

#include "base/decimal.h"

#include <string.h>

namespace mh::css {

StyleSheet::StyleSheet(CascadeOrigin origin, usize chunkSize)
    : m_arena(Pool::Style, chunkSize)
    , m_origin(origin)
{
}

void destroyStyleSheet(StyleSheet* sheet)
{
    if (!sheet)
        return;
    destroyAt(sheet);
    memory::deallocate(Pool::Style, sheet, sizeof(StyleSheet));
}

namespace {

constexpr double kLargestPixelLength = 3.0e38;

class DeclarationCollector {
public:
    explicit DeclarationCollector(Arena& arena)
        : m_arena(arena)
    {
    }

    void add(const Declaration& declaration) { m_items.push(declaration); }
    bool isEmpty() const { return m_items.isEmpty(); }
    void clear() { m_items.clear(); }

    DeclarationBlock finish()
    {
        DeclarationBlock block;
        usize count = m_items.size();
        if (count == 0)
            return block;
        u64 seen[(kPropertyCount + 63) / 64];
        memset(seen, 0, sizeof(seen));
        u64 important[(kPropertyCount + 63) / 64];
        memset(important, 0, sizeof(important));
        Vector<u8, Pool::Style> keep;
        keep.resize(count);
        u32 kept = 0;
        for (usize reverse = count; reverse > 0; --reverse) {
            usize index = reverse - 1;
            const Declaration& declaration = m_items[index];
            bool isImportant = declaration.flags & kDeclarationImportant;
            bool retain = true;
            if (declaration.flags & kDeclarationCustom) {
                for (usize later = index + 1; later < count; ++later) {
                    const Declaration& other = m_items[later];
                    if (keep[later] && (other.flags & kDeclarationCustom) && other.name == declaration.name && (!isImportant || (other.flags & kDeclarationImportant))) {
                        retain = false;
                        break;
                    }
                }
            } else {
                u32 id = static_cast<u32>(declaration.property);
                u64 bit = 1ull << (id & 63);
                bool laterSeen = seen[id >> 6] & bit;
                bool laterImportant = important[id >> 6] & bit;
                if (laterSeen && (!isImportant || laterImportant))
                    retain = false;
                seen[id >> 6] |= bit;
                if (isImportant)
                    important[id >> 6] |= bit;
            }
            keep[index] = retain ? 1 : 0;
            if (retain)
                ++kept;
        }
        Declaration* storage = m_arena.makeArray<Declaration>(kept);
        u32 position = 0;
        for (usize index = 0; index < count; ++index) {
            if (!keep[index])
                continue;
            storage[position++] = m_items[index];
            if (m_items[index].flags & kDeclarationImportant)
                block.hasImportant = true;
            if (m_items[index].flags & kDeclarationPending)
                block.hasPending = true;
            if (m_items[index].property == PropertyId::Content || m_items[index].property == PropertyId::All)
                block.hasContent = true;
            if (m_items[index].flags & kDeclarationCustom)
                block.hasCustom = true;
            else if (isFlowProperty(m_items[index].property))
                block.hasFlow = true;
        }
        block.items = storage;
        block.count = kept;
        m_items.clear();
        return block;
    }

private:
    Arena& m_arena;
    Vector<Declaration, Pool::Style> m_items;
};

usize numberLength(StringView text)
{
    usize offset = 0;
    const auto digits = [&] {
        const usize start = offset;
        while (offset < text.length() && isAsciiDigit(text[offset]))
            ++offset;
        return offset != start;
    };
    const auto sign = [&] {
        if (offset < text.length() && (text[offset] == '+' || text[offset] == '-'))
            ++offset;
    };
    sign();
    const bool whole = digits();
    if (offset < text.length() && text[offset] == '.') {
        ++offset;
        if (!digits())
            return 0;
    } else if (!whole) {
        return 0;
    }
    if (offset < text.length() && asciiToLower(text[offset]) == 'e') {
        ++offset;
        sign();
        if (!digits())
            return 0;
    }
    return offset;
}

bool acceptsPixels(PropertyId property, double pixels)
{
    if (property == PropertyId::Invalid || isShorthand(property) || !(pixels > -kLargestPixelLength && pixels < kLargestPixelLength))
        return false;
    switch (propertyInfo(property).grammar) {
    case Grammar::LengthPercentage:
        return true;
    case Grammar::Size:
    case Grammar::MaxSize:
    case Grammar::Padding:
    case Grammar::NonNegativeLengthPercentage:
        return pixels >= 0;
    default:
        return false;
    }
}

bool parsePixelDeclarations(StringView text, DeclarationCollector& collector)
{
    usize offset = 0;
    while (offset < text.length()) {
        const usize nameStart = offset;
        while (offset < text.length() && (isAsciiAlpha(text[offset]) || (text[offset] == '-' && offset != nameStart)))
            ++offset;
        if (offset == nameStart || offset == text.length() || text[offset] != ':')
            return false;
        const StringView name = text.substring(nameStart, offset - nameStart);
        const StringView value = text.substring(offset + 1, text.length() - offset - 1);
        const usize length = numberLength(value);
        double pixels = 0;
        if (!length || !value.substring(length, value.length() - length).startsWith("px") || !parseDecimal(value.data(), length, pixels))
            return false;
        offset += 1 + length + 2;
        if (offset < text.length() && text[offset++] != ';')
            return false;
        const PropertyId property = lookupProperty(name);
        if (!acceptsPixels(property, pixels))
            return false;
        Declaration declaration;
        declaration.value = Value::dimension(static_cast<float>(pixels), Unit::Px);
        declaration.property = property;
        declaration.flags = 0;
        declaration.reserved = 0;
        collector.add(declaration);
    }
    return !text.isEmpty();
}

enum class FontFaceDescriptorResult : u8 {
    Valid,
    Invalid,
    Unknown,
};

class SheetBuilder {
public:
    SheetBuilder(StyleSheet& sheet, Arena& arena, const StyleSheetParseOptions& options, const TokenList& tokens, StringView source)
        : m_sheet(sheet)
        , m_options(options)
        , m_tokens(tokens)
        , m_source(source)
        , m_parser(tokens)
        , m_arena(arena)
    {
        if (!options.baseUrl.isEmpty())
            m_baseUrl = arena.make<StringView>(arena.copyString(options.baseUrl.data(), options.baseUrl.length()), options.baseUrl.length());
    }

    void topLevel()
    {
        SyntaxItems items;
        m_parser.parseStylesheet(items);
        processItems(items, nullptr, nullptr, 0, true);
    }

    void declarations(TokenRange range, DeclarationCollector& collector)
    {
        SyntaxItems items;
        m_parser.parseBlockContents(range, items);
        for (const SyntaxItem& item : items) {
            if (item.kind == SyntaxKind::Declaration)
                declaration(item, collector);
        }
    }

    bool standaloneFontFaceDescriptor(StringView name, TokenRange range, FontFaceRule& rule, Vector<FontSource, Pool::Style>& sources, Vector<UnicodeRange, Pool::Style>& ranges)
    {
        TokenRange trimmed = m_parser.trim(range);
        while (trimmed.end > trimmed.begin && m_tokens[trimmed.end - 1].type == TokenType::EndOfFile)
            --trimmed.end;
        if (trimmed.end <= trimmed.begin)
            return false;
        if (name.equalsIgnoringAsciiCase("font-feature-settings"))
            return fontFeatureSettings(trimmed);
        if (name.equalsIgnoringAsciiCase("size-adjust"))
            return sizeAdjust(trimmed);
        if (fontFaceDescriptor(name, trimmed, rule, sources, ranges) != FontFaceDescriptorResult::Valid)
            return false;
        for (FontSource& source : sources)
            source.location = copy(source.location);
        rule.family = copy(rule.family);
        return true;
    }

    bool supports(TokenRange range, bool& result)
    {
        TokenRange trimmed = m_parser.trim(range);
        while (trimmed.end > trimmed.begin && m_tokens[trimmed.end - 1].type == TokenType::EndOfFile)
            --trimmed.end;
        return trimmed.end > trimmed.begin && evaluateSupports(trimmed, result);
    }

private:
    StringView text(TokenRange range) const
    {
        ValueStream stream(m_tokens, m_source, range, m_arena);
        TokenRange trimmed = m_parser.trim(range);
        while (trimmed.end > trimmed.begin && m_tokens[trimmed.end - 1].type == TokenType::EndOfFile)
            --trimmed.end;
        return stream.text(trimmed.begin, trimmed.end);
    }

    StringView copy(StringView value)
    {
        if (value.isEmpty())
            return StringView();
        return StringView(m_arena.copyString(value.data(), value.length()), value.length());
    }

    void declaration(const SyntaxItem& item, DeclarationCollector& collector)
    {
        if (item.name.startsWith("--")) {
            Declaration declaration;
            declaration.value = makeText(m_arena, ValueKind::Unparsed, text(item.prelude));
            declaration.property = PropertyId::Invalid;
            declaration.flags = static_cast<u8>(kDeclarationCustom | (item.important ? kDeclarationImportant : 0));
            declaration.reserved = 0;
            declaration.name = m_options.atoms.intern(item.name);
            collector.add(declaration);
            return;
        }
        PropertyId property = lookupProperty(item.name);
        if (property == PropertyId::Invalid)
            return;
        PropertySink sink;
        PropertyParserContext context { m_arena, m_options.quirks };
        if (!parseProperty(property, m_tokens, m_source, item.prelude, item.important, context, sink))
            return;
        for (u32 index = 0; index < sink.count; ++index)
            collector.add(sink.items[index]);
    }

    const RuleCondition* makeCondition(const RuleCondition* parent, RuleConditionType type)
    {
        RuleCondition* condition = m_arena.make<RuleCondition>();
        condition->parent = parent;
        condition->media = nullptr;
        condition->container = nullptr;
        condition->scopeStart = nullptr;
        condition->scopeEnd = nullptr;
        condition->containerName = Atom();
        condition->type = type;
        return condition;
    }

    void emitStyleRule(const SelectorList* selectors, DeclarationCollector& collector, const RuleCondition* condition, u16 layer)
    {
        if (collector.isEmpty())
            return;
        StyleRule rule;
        rule.selectors = selectors;
        rule.block = collector.finish();
        rule.block.baseUrl = m_baseUrl;
        rule.condition = condition;
        rule.layer = layer;
        m_sheet.styleRules.push(rule);
    }

    const SelectorList* parseSelectors(TokenRange prelude, const SelectorList* parent)
    {
        SelectorParseContext context { m_arena, m_options.atoms };
        context.parent = parent;
        context.nested = parent != nullptr;
        context.scoped = m_scopeHasRoot && parent && parent == m_scopeSelector;
        context.namespacePrefixes = &m_sheet.namespacePrefixes;
        return parseSelectorList(m_tokens, m_parser.trim(prelude), context);
    }

    void processItems(const SyntaxItems& items, const SelectorList* parent, const RuleCondition* condition, u16 layer, bool topLevel)
    {
        DeclarationCollector collector(m_arena);
        for (const SyntaxItem& item : items) {
            switch (item.kind) {
            case SyntaxKind::Declaration:
                if (parent)
                    declaration(item, collector);
                break;
            case SyntaxKind::QualifiedRule:
                if (parent)
                    emitStyleRule(parent, collector, condition, layer);
                styleRule(item, parent, condition, layer);
                if (topLevel)
                    m_seenRule = true;
                break;
            case SyntaxKind::AtRule:
                if (parent)
                    emitStyleRule(parent, collector, condition, layer);
                atRule(item, parent, condition, layer, topLevel);
                break;
            case SyntaxKind::Invalid:
                break;
            }
        }
        if (parent)
            emitStyleRule(parent, collector, condition, layer);
    }

    void styleRule(const SyntaxItem& item, const SelectorList* parent, const RuleCondition* condition, u16 layer)
    {
        if (!item.hasBlock || m_depth > 64)
            return;
        const SelectorList* selectors = parseSelectors(item.prelude, parent);
        if (!selectors)
            return;
        ++m_depth;
        SyntaxItems contents;
        m_parser.parseBlockContents(item.block, contents);
        processItems(contents, selectors, condition, layer, false);
        --m_depth;
    }

    void groupBody(const SyntaxItem& item, const SelectorList* parent, const RuleCondition* condition, u16 layer)
    {
        if (!item.hasBlock || m_depth > 64)
            return;
        ++m_depth;
        SyntaxItems contents;
        if (parent)
            m_parser.parseBlockContents(item.block, contents);
        else
            m_parser.parseRuleList(item.block, contents);
        processItems(contents, parent, condition, layer, false);
        --m_depth;
    }

    u16 registerLayer(StringView name)
    {
        char buffer[512];
        usize length = 0;
        if (!m_layerPrefix.isEmpty()) {
            usize prefix = m_layerPrefix.length() < 400 ? m_layerPrefix.length() : 400;
            memcpy(buffer, m_layerPrefix.data(), prefix);
            length = prefix;
            buffer[length++] = '.';
        }
        usize take = name.length() < sizeof(buffer) - length ? name.length() : sizeof(buffer) - length;
        memcpy(buffer + length, name.data(), take);
        length += take;
        Atom atom = m_options.atoms.intern(StringView(buffer, length));
        for (usize index = 0; index < m_sheet.layerNames.size(); ++index) {
            if (m_sheet.layerNames[index] == atom)
                return static_cast<u16>(index + 1);
        }
        if (m_sheet.layerNames.size() >= 65534)
            return 0;
        m_sheet.layerNames.push(atom);
        return static_cast<u16>(m_sheet.layerNames.size());
    }

    bool layerName(ValueStream& stream, char* buffer, usize capacity, usize& length)
    {
        length = 0;
        while (true) {
            const Token& token = stream.peek();
            if (token.type != TokenType::Ident)
                return false;
            Keyword keyword = lookupKeyword(token.value);
            if (keyword == Keyword::Initial || keyword == Keyword::Inherit || keyword == Keyword::Unset || keyword == Keyword::Revert || keyword == Keyword::RevertLayer || keyword == Keyword::Default)
                return false;
            stream.next();
            if (length + token.value.length() + 1 >= capacity)
                return false;
            memcpy(buffer + length, token.value.data(), token.value.length());
            length += token.value.length();
            u32 position = stream.mark();
            if (position < stream.end() && m_tokens[position].isDelim('.') && position + 1 < stream.end() && m_tokens[position + 1].type == TokenType::Ident) {
                stream.next();
                buffer[length++] = '.';
                continue;
            }
            return true;
        }
    }

    u16 layerFromPrelude(ValueStream& stream, StringView& qualified)
    {
        char buffer[256];
        usize length;
        if (!layerName(stream, buffer, sizeof(buffer), length))
            return 0xffff;
        qualified = copy(StringView(buffer, length));
        return registerLayer(qualified);
    }

    void layerRule(const SyntaxItem& item, const SelectorList* parent, const RuleCondition* condition)
    {
        ValueStream stream(m_tokens, m_source, item.prelude, m_arena);
        if (!item.hasBlock) {
            do {
                StringView name;
                if (layerFromPrelude(stream, name) == 0xffff)
                    return;
            } while (stream.consumeComma());
            return;
        }
        StringView name;
        u16 layer;
        if (stream.atEnd()) {
            char anonymous[32];
            int length = 0;
            unsigned value = ++m_anonymousLayers;
            char digits[16];
            int count = 0;
            do {
                digits[count++] = static_cast<char>('0' + value % 10);
                value /= 10;
            } while (value);
            anonymous[length++] = '\x01';
            while (count)
                anonymous[length++] = digits[--count];
            name = copy(StringView(anonymous, static_cast<usize>(length)));
            layer = registerLayer(name);
        } else {
            layer = layerFromPrelude(stream, name);
            if (layer == 0xffff || !stream.atEnd())
                return;
        }
        StringView saved = m_layerPrefix;
        char buffer[512];
        usize length = 0;
        if (!saved.isEmpty()) {
            memcpy(buffer, saved.data(), saved.length() < 400 ? saved.length() : 400);
            length = saved.length() < 400 ? saved.length() : 400;
            buffer[length++] = '.';
        }
        usize take = name.length() < sizeof(buffer) - length ? name.length() : sizeof(buffer) - length;
        memcpy(buffer + length, name.data(), take);
        length += take;
        m_layerPrefix = copy(StringView(buffer, length));
        groupBody(item, parent, condition, layer);
        m_layerPrefix = saved;
    }

    bool supportsDeclaration(ValueStream& inner, bool& result)
    {
        const Token& name = inner.next();
        if (name.type != TokenType::Ident || inner.peek().type != TokenType::Colon)
            return false;
        inner.next();
        TokenRange value = inner.remaining();
        bool important = false;
        u32 end = value.end;
        while (end > value.begin && (m_tokens[end - 1].type == TokenType::Whitespace || m_tokens[end - 1].type == TokenType::EndOfFile))
            --end;
        if (end > value.begin && m_tokens[end - 1].isIdent("important")) {
            u32 bang = end - 1;
            while (bang > value.begin && m_tokens[bang - 1].type == TokenType::Whitespace)
                --bang;
            if (bang > value.begin && m_tokens[bang - 1].isDelim('!')) {
                important = true;
                end = bang - 1;
            }
        }
        while (!inner.atEnd())
            inner.next();
        if (name.value.startsWith("--")) {
            result = true;
            return true;
        }
        PropertyId property = lookupProperty(name.value);
        PropertySink sink;
        PropertyParserContext context { m_arena, false };
        result = property != PropertyId::Invalid && parseProperty(property, m_tokens, m_source, TokenRange { value.begin, end }, important, context, sink) && !sink.asksForAbsent;
        return true;
    }

    bool supportsInParens(ValueStream& stream, bool& result)
    {
        const Token& token = stream.peek();
        if (token.type == TokenType::LeftParen) {
            stream.next();
            ValueStream inner(m_tokens, m_source, stream.blockContents(token), m_arena);
            const Token& first = inner.peek();
            if (first.type == TokenType::LeftParen || first.isIdent("not") || first.type == TokenType::Function) {
                u32 saved = inner.mark();
                if (supportsCondition(inner, result) && inner.atEnd())
                    return true;
                inner.reset(saved);
            }
            if (first.type == TokenType::Ident) {
                u32 saved = inner.mark();
                if (supportsDeclaration(inner, result))
                    return true;
                inner.reset(saved);
            }
            result = false;
            return true;
        }
        if (token.type == TokenType::Function) {
            stream.next();
            TokenRange inside = stream.blockContents(token);
            if (token.isFunction("selector")) {
                SelectorParseContext context { m_arena, m_options.atoms };
                context.namespacePrefixes = &m_sheet.namespacePrefixes;
                const SelectorList* list = parseSelectorList(m_tokens, m_parser.trim(inside), context);
                result = list && list->count == 1;
                return true;
            }
            if (token.isFunction("font-format")) {
                ValueStream inner(m_tokens, m_source, inside, m_arena);
                const Token& name = inner.next();
                StringView format = name.value;
                result = name.type == TokenType::Ident && inner.atEnd() && (format.equalsIgnoringAsciiCase("woff") || format.equalsIgnoringAsciiCase("woff2") || format.equalsIgnoringAsciiCase("truetype") || format.equalsIgnoringAsciiCase("opentype") || format.equalsIgnoringAsciiCase("collection"));
                return true;
            }
            if (token.isFunction("font-tech")) {
                ValueStream inner(m_tokens, m_source, inside, m_arena);
                const Token& name = inner.next();
                StringView tech = name.value;
                result = name.type == TokenType::Ident && inner.atEnd() && (tech.equalsIgnoringAsciiCase("features-opentype") || tech.equalsIgnoringAsciiCase("variations") || tech.equalsIgnoringAsciiCase("color-colrv0") || tech.equalsIgnoringAsciiCase("color-colrv1") || tech.equalsIgnoringAsciiCase("color-cbdt") || tech.equalsIgnoringAsciiCase("color-sbix"));
                return true;
            }
            result = false;
            return true;
        }
        return false;
    }

    bool supportsCondition(ValueStream& stream, bool& result)
    {
        if (stream.peek().isIdent("not")) {
            stream.next();
            bool inner;
            if (!supportsInParens(stream, inner))
                return false;
            result = !inner;
            return true;
        }
        if (!supportsInParens(stream, result))
            return false;
        bool sawAnd = false;
        bool sawOr = false;
        while (!stream.atEnd()) {
            const Token& token = stream.peek();
            bool isAnd = token.isIdent("and");
            bool isOr = token.isIdent("or");
            if (!isAnd && !isOr)
                return false;
            if ((isAnd && sawOr) || (isOr && sawAnd))
                return false;
            sawAnd = sawAnd || isAnd;
            sawOr = sawOr || isOr;
            stream.next();
            bool next;
            if (!supportsInParens(stream, next))
                return false;
            result = isAnd ? (result && next) : (result || next);
        }
        return true;
    }

    bool evaluateSupports(TokenRange prelude, bool& result)
    {
        ValueStream stream(m_tokens, m_source, prelude, m_arena);
        return supportsCondition(stream, result) && stream.atEnd();
    }

    void importRule(const SyntaxItem& item)
    {
        if (m_seenRule || item.hasBlock)
            return;
        ValueStream stream(m_tokens, m_source, item.prelude, m_arena);
        const Token& first = stream.peek();
        StringView url;
        if (first.type == TokenType::String || first.type == TokenType::Url) {
            stream.next();
            url = first.value;
        } else {
            Value value;
            if (!consumeUrl(stream, value))
                return;
            url = value.text();
        }
        ImportRule rule;
        rule.url = copy(url);
        rule.layer = 0;
        rule.supported = true;
        rule.media = nullptr;
        const Token& next = stream.peek();
        if (next.isIdent("layer")) {
            stream.next();
            char anonymous[32];
            int value = ++m_anonymousLayers;
            int length = 0;
            anonymous[length++] = '\x01';
            char digits[16];
            int count = 0;
            do {
                digits[count++] = static_cast<char>('0' + value % 10);
                value /= 10;
            } while (value);
            while (count)
                anonymous[length++] = digits[--count];
            rule.layer = registerLayer(copy(StringView(anonymous, static_cast<usize>(length))));
        } else if (next.isFunction("layer")) {
            stream.next();
            ValueStream inner(m_tokens, m_source, stream.blockContents(next), m_arena);
            StringView name;
            u16 layer = layerFromPrelude(inner, name);
            if (layer == 0xffff || !inner.atEnd())
                return;
            rule.layer = layer;
        }
        const Token& supports = stream.peek();
        if (supports.isFunction("supports")) {
            stream.next();
            ValueStream inner(m_tokens, m_source, stream.blockContents(supports), m_arena);
            bool result = false;
            u32 saved = inner.mark();
            if (!(supportsCondition(inner, result) && inner.atEnd())) {
                inner.reset(saved);
                if (!supportsDeclaration(inner, result))
                    result = false;
            }
            rule.supported = result;
        }
        rule.media = parseMediaQueryList(m_tokens, m_source, stream.remaining(), m_arena);
        m_sheet.imports.push(rule);
    }

    void namespaceRule(const SyntaxItem& item)
    {
        if (m_seenRule || item.hasBlock)
            return;
        ValueStream stream(m_tokens, m_source, item.prelude, m_arena);
        const Token& first = stream.peek();
        if (first.type == TokenType::Ident) {
            stream.next();
            Atom prefix = m_options.atoms.intern(first.value);
            const Token& url = stream.next();
            if (url.type != TokenType::String && url.type != TokenType::Url && !url.isFunction("url"))
                return;
            if (!stream.atEnd())
                return;
            m_sheet.namespacePrefixes.push(prefix);
        }
    }

    void keyframesRule(const SyntaxItem& item, const RuleCondition* condition, u16 layer)
    {
        if (!item.hasBlock)
            return;
        ValueStream stream(m_tokens, m_source, item.prelude, m_arena);
        const Token& name = stream.next();
        StringView text;
        if (name.type == TokenType::String) {
            text = name.value;
        } else if (name.type == TokenType::Ident) {
            Keyword keyword = lookupKeyword(name.value);
            if (keyword == Keyword::None || keyword == Keyword::Initial || keyword == Keyword::Inherit || keyword == Keyword::Unset || keyword == Keyword::Default || keyword == Keyword::Revert || keyword == Keyword::RevertLayer)
                return;
            text = name.value;
        } else {
            return;
        }
        if (!stream.atEnd())
            return;
        SyntaxItems items;
        m_parser.parseRuleList(item.block, items);
        Vector<Keyframe, Pool::Style> frames;
        for (const SyntaxItem& frameItem : items) {
            if (frameItem.kind != SyntaxKind::QualifiedRule || !frameItem.hasBlock)
                continue;
            ValueStream selectors(m_tokens, m_source, frameItem.prelude, m_arena);
            Vector<float, Pool::Style> offsets;
            if (!parseKeyframeOffsets(selectors, offsets))
                continue;
            DeclarationCollector collector(m_arena);
            SyntaxItems contents;
            m_parser.parseBlockContents(frameItem.block, contents);
            for (const SyntaxItem& entry : contents) {
                if (entry.kind != SyntaxKind::Declaration || entry.important)
                    continue;
                PropertyId property = entry.name.startsWith("--") ? PropertyId::Invalid : lookupProperty(entry.name);
                if (isAnimationProperty(property))
                    continue;
                declaration(entry, collector);
            }
            Keyframe frame;
            auto* storage = m_arena.makeArray<float>(offsets.size());
            for (usize index = 0; index < offsets.size(); ++index)
                storage[index] = offsets[index];
            frame.offsets = storage;
            frame.offsetCount = static_cast<u32>(offsets.size());
            frame.block = collector.finish();
            frames.push(frame);
        }
        KeyframesRule rule;
        rule.name = m_options.atoms.intern(text);
        Keyframe* storage = m_arena.makeArray<Keyframe>(frames.size());
        for (usize index = 0; index < frames.size(); ++index)
            storage[index] = frames[index];
        rule.frames = storage;
        rule.frameCount = static_cast<u32>(frames.size());
        rule.condition = condition;
        rule.layer = layer;
        m_sheet.keyframes.push(rule);
    }

    static bool isAnimationProperty(PropertyId property)
    {
        switch (property) {
        case PropertyId::Animation:
        case PropertyId::AnimationName:
        case PropertyId::AnimationDuration:
        case PropertyId::AnimationDelay:
        case PropertyId::AnimationIterationCount:
        case PropertyId::AnimationDirection:
        case PropertyId::AnimationFillMode:
        case PropertyId::AnimationPlayState:
        case PropertyId::AnimationTimeline:
        case PropertyId::AnimationRange:
        case PropertyId::AnimationRangeStart:
        case PropertyId::AnimationRangeEnd:
            return true;
        default:
            return false;
        }
    }

    bool parseUnicodeRanges(StringView text, Vector<UnicodeRange, Pool::Style>& ranges)
    {
        usize index = 0;
        auto skipSpace = [&]() {
            while (index < text.length() && isAsciiWhitespace(text[index]))
                ++index;
        };
        auto hex = [](char c) -> int {
            if (c >= '0' && c <= '9')
                return c - '0';
            char lower = asciiToLower(c);
            return lower >= 'a' && lower <= 'f' ? lower - 'a' + 10 : -1;
        };
        while (true) {
            skipSpace();
            if (index + 1 >= text.length() || asciiToLower(text[index]) != 'u' || text[index + 1] != '+')
                return false;
            index += 2;
            u32 first = 0;
            u32 last = 0;
            u32 digits = 0;
            u32 wildcards = 0;
            while (index < text.length() && digits + wildcards < 6) {
                int digit = hex(text[index]);
                if (digit >= 0 && wildcards == 0) {
                    first = first * 16 + static_cast<u32>(digit);
                    ++digits;
                } else if (text[index] == '?') {
                    ++wildcards;
                } else {
                    break;
                }
                ++index;
            }
            if (digits + wildcards == 0)
                return false;
            if (wildcards) {
                last = first;
                for (u32 count = 0; count < wildcards; ++count) {
                    first = first * 16;
                    last = last * 16 + 15;
                }
            } else if (index < text.length() && text[index] == '-') {
                ++index;
                u32 count = 0;
                while (index < text.length() && count < 6 && hex(text[index]) >= 0) {
                    last = last * 16 + static_cast<u32>(hex(text[index]));
                    ++index;
                    ++count;
                }
                if (count == 0)
                    return false;
            } else {
                last = first;
            }
            if (last > 0x10ffff)
                last = 0x10ffff;
            if (first > last)
                return false;
            ranges.push(UnicodeRange { first, last });
            skipSpace();
            if (index >= text.length())
                return true;
            if (text[index] != ',')
                return false;
            ++index;
        }
    }

    bool parseFontWeightRange(ValueStream& stream, float& minimum, float& maximum)
    {
        if (stream.peek().isIdent("auto")) {
            stream.next();
            minimum = 1;
            maximum = 1000;
            return stream.atEnd();
        }
        float values[2];
        u32 count = 0;
        while (count < 2 && !stream.atEnd()) {
            Value value;
            if (stream.peek().isIdent("normal")) {
                stream.next();
                values[count++] = 400;
            } else if (stream.peek().isIdent("bold")) {
                stream.next();
                values[count++] = 700;
            } else if (consumeNumber(stream, value) && value.kind == ValueKind::Number && value.number >= 1 && value.number <= 1000) {
                values[count++] = value.number;
            } else {
                return false;
            }
        }
        if (count == 0 || !stream.atEnd())
            return false;
        minimum = values[0];
        maximum = count > 1 ? values[1] : values[0];
        if (minimum > maximum) {
            float swap = minimum;
            minimum = maximum;
            maximum = swap;
        }
        return true;
    }

    bool parseFontStretchRange(ValueStream& stream, float& minimum, float& maximum)
    {
        if (stream.peek().isIdent("auto")) {
            stream.next();
            minimum = 50;
            maximum = 200;
            return stream.atEnd();
        }
        float values[2];
        u32 count = 0;
        static constexpr StringView kNames[] = { "ultra-condensed", "extra-condensed", "condensed", "semi-condensed", "normal", "semi-expanded", "expanded", "extra-expanded", "ultra-expanded" };
        static constexpr float kPercents[] = { 50, 62.5f, 75, 87.5f, 100, 112.5f, 125, 150, 200 };
        while (count < 2 && !stream.atEnd()) {
            const Token& token = stream.peek();
            bool matched = false;
            if (token.type == TokenType::Ident) {
                for (u32 index = 0; index < 9; ++index) {
                    if (token.value.equalsIgnoringAsciiCase(kNames[index])) {
                        values[count++] = kPercents[index];
                        stream.next();
                        matched = true;
                        break;
                    }
                }
            } else {
                Value value;
                if (consumePercentage(stream, value, NumberRange::NonNegative) && value.kind == ValueKind::Dimension) {
                    values[count++] = value.number;
                    matched = true;
                }
            }
            if (!matched)
                return false;
        }
        if (count == 0 || !stream.atEnd())
            return false;
        minimum = values[0];
        maximum = count > 1 ? values[1] : values[0];
        if (minimum > maximum) {
            float swap = minimum;
            minimum = maximum;
            maximum = swap;
        }
        return true;
    }

    bool parseFontStyleDescriptor(ValueStream& stream, FontFaceRule& rule)
    {
        const Token& token = stream.next();
        if (token.isIdent("auto") || token.isIdent("normal")) {
            rule.style = 0;
            return stream.atEnd();
        }
        if (token.isIdent("italic")) {
            rule.style = 1;
            return stream.atEnd();
        }
        if (!token.isIdent("oblique"))
            return false;
        rule.style = 2;
        rule.obliqueMinimum = rule.obliqueMaximum = 14;
        Value first;
        if (consumeAngle(stream, first, false) && first.kind == ValueKind::Dimension) {
            rule.obliqueMinimum = rule.obliqueMaximum = first.number;
            Value second;
            if (consumeAngle(stream, second, false) && second.kind == ValueKind::Dimension)
                rule.obliqueMaximum = second.number;
        }
        return stream.atEnd();
    }

    u8 formatFlag(StringView format)
    {
        if (format.equalsIgnoringAsciiCase("woff"))
            return kFontFormatWoff;
        if (format.equalsIgnoringAsciiCase("woff2"))
            return kFontFormatWoff2;
        if (format.equalsIgnoringAsciiCase("truetype"))
            return kFontFormatTrueType;
        if (format.equalsIgnoringAsciiCase("opentype"))
            return kFontFormatOpenType;
        if (format.equalsIgnoringAsciiCase("collection"))
            return kFontFormatCollection;
        if (format.equalsIgnoringAsciiCase("woff-variations"))
            return kFontFormatWoff;
        if (format.equalsIgnoringAsciiCase("woff2-variations"))
            return kFontFormatWoff2;
        if (format.equalsIgnoringAsciiCase("truetype-variations"))
            return kFontFormatTrueType;
        if (format.equalsIgnoringAsciiCase("opentype-variations"))
            return kFontFormatOpenType;
        return kFontFormatUnsupported;
    }

    bool parseFontSources(TokenRange range, Vector<FontSource, Pool::Style>& sources)
    {
        ValueStream stream(m_tokens, m_source, range, m_arena);
        do {
            FontSource source;
            source.formats = 0;
            const Token& token = stream.peek();
            if (token.isFunction("local")) {
                stream.next();
                ValueStream inner(m_tokens, m_source, stream.blockContents(token), m_arena);
                const Token& name = inner.peek();
                if (name.type == TokenType::String) {
                    inner.next();
                    source.location = copy(name.value);
                } else {
                    char buffer[256];
                    usize length = 0;
                    while (inner.peek().type == TokenType::Ident) {
                        const Token& word = inner.next();
                        if (length && length < sizeof(buffer))
                            buffer[length++] = ' ';
                        usize take = word.value.length() < sizeof(buffer) - length ? word.value.length() : sizeof(buffer) - length;
                        memcpy(buffer + length, word.value.data(), take);
                        length += take;
                    }
                    if (!length)
                        return false;
                    source.location = copy(StringView(buffer, length));
                }
                if (!inner.atEnd())
                    return false;
                source.kind = FontSourceKind::Local;
            } else {
                Value url;
                if (!consumeUrl(stream, url))
                    return false;
                source.location = url.text();
                source.kind = FontSourceKind::Url;
                const Token& format = stream.peek();
                if (format.isFunction("format")) {
                    stream.next();
                    ValueStream inner(m_tokens, m_source, stream.blockContents(format), m_arena);
                    do {
                        const Token& name = inner.next();
                        if (name.type != TokenType::String && name.type != TokenType::Ident)
                            return false;
                        source.formats |= formatFlag(name.value);
                    } while (inner.consumeComma());
                    if (!inner.atEnd())
                        return false;
                }
                const Token& tech = stream.peek();
                if (tech.isFunction("tech")) {
                    stream.next();
                    ValueStream inner(m_tokens, m_source, stream.blockContents(tech), m_arena);
                    do {
                        const Token& name = inner.next();
                        if (name.type != TokenType::Ident)
                            return false;
                        StringView value = name.value;
                        if (!(value.equalsIgnoringAsciiCase("features-opentype") || value.equalsIgnoringAsciiCase("variations") || value.equalsIgnoringAsciiCase("color-colrv0") || value.equalsIgnoringAsciiCase("color-colrv1") || value.equalsIgnoringAsciiCase("color-cbdt") || value.equalsIgnoringAsciiCase("color-sbix") || value.equalsIgnoringAsciiCase("palettes")))
                            source.formats |= kFontFormatUnsupported;
                    } while (inner.consumeComma());
                }
            }
            sources.push(source);
        } while (stream.consumeComma());
        return stream.atEnd();
    }

    FontFaceDescriptorResult fontFaceDescriptor(StringView name, TokenRange prelude, FontFaceRule& rule, Vector<FontSource, Pool::Style>& sources, Vector<UnicodeRange, Pool::Style>& ranges)
    {
        ValueStream stream(m_tokens, m_source, prelude, m_arena);
        if (name.equalsIgnoringAsciiCase("font-family")) {
            Value families;
            if (!consumeFamilyList(stream, families) || !stream.atEnd() || families.count != 1 || families.items()[0].kind != ValueKind::String)
                return FontFaceDescriptorResult::Invalid;
            rule.family = families.items()[0].text();
            return FontFaceDescriptorResult::Valid;
        }
        if (name.equalsIgnoringAsciiCase("src")) {
            sources.clear();
            if (parseFontSources(prelude, sources))
                return FontFaceDescriptorResult::Valid;
            sources.clear();
            return FontFaceDescriptorResult::Invalid;
        }
        if (name.equalsIgnoringAsciiCase("unicode-range")) {
            ranges.clear();
            if (parseUnicodeRanges(text(prelude), ranges))
                return FontFaceDescriptorResult::Valid;
            ranges.clear();
            return FontFaceDescriptorResult::Invalid;
        }
        if (name.equalsIgnoringAsciiCase("font-weight")) {
            float minimum;
            float maximum;
            if (!parseFontWeightRange(stream, minimum, maximum))
                return FontFaceDescriptorResult::Invalid;
            rule.weightMinimum = minimum;
            rule.weightMaximum = maximum;
            return FontFaceDescriptorResult::Valid;
        }
        if (name.equalsIgnoringAsciiCase("font-stretch") || name.equalsIgnoringAsciiCase("font-width")) {
            float minimum;
            float maximum;
            if (!parseFontStretchRange(stream, minimum, maximum))
                return FontFaceDescriptorResult::Invalid;
            rule.stretchMinimum = minimum;
            rule.stretchMaximum = maximum;
            return FontFaceDescriptorResult::Valid;
        }
        if (name.equalsIgnoringAsciiCase("font-style")) {
            FontFaceRule probe = rule;
            if (!parseFontStyleDescriptor(stream, probe))
                return FontFaceDescriptorResult::Invalid;
            rule.style = probe.style;
            rule.obliqueMinimum = probe.obliqueMinimum;
            rule.obliqueMaximum = probe.obliqueMaximum;
            return FontFaceDescriptorResult::Valid;
        }
        if (name.equalsIgnoringAsciiCase("font-display")) {
            static constexpr StringView kDisplay[] = { "auto", "block", "swap", "fallback", "optional" };
            const Token& token = stream.next();
            for (u8 index = 0; index < 5; ++index) {
                if (token.isIdent(kDisplay[index]) && stream.atEnd()) {
                    rule.display = index;
                    return FontFaceDescriptorResult::Valid;
                }
            }
            return FontFaceDescriptorResult::Invalid;
        }
        return FontFaceDescriptorResult::Unknown;
    }

    bool fontFeatureSettings(TokenRange range)
    {
        ValueStream stream(m_tokens, m_source, range, m_arena);
        if (stream.peek().isIdent("normal")) {
            stream.next();
            return stream.atEnd();
        }
        do {
            const Token& tag = stream.next();
            if (tag.type != TokenType::String || tag.value.length() != 4)
                return false;
            for (char character : tag.value) {
                if (character < 0x20 || character > 0x7E)
                    return false;
            }
            const Token& value = stream.peek();
            if (value.type == TokenType::Number) {
                if (!value.isInteger() || value.number < 0)
                    return false;
                stream.next();
            } else if (value.isIdent("on") || value.isIdent("off")) {
                stream.next();
            }
        } while (stream.consumeComma());
        return stream.atEnd();
    }

    bool sizeAdjust(TokenRange range)
    {
        ValueStream stream(m_tokens, m_source, range, m_arena);
        const Token& token = stream.next();
        return token.type == TokenType::Percentage && token.number >= 0 && stream.atEnd();
    }

    void fontFaceRule(const SyntaxItem& item, const RuleCondition* condition, u16 layer)
    {
        if (!item.hasBlock)
            return;
        FontFaceRule rule;
        rule.family = StringView();
        rule.sources = nullptr;
        rule.ranges = nullptr;
        rule.descriptors = nullptr;
        rule.condition = condition;
        rule.sourceCount = 0;
        rule.rangeCount = 0;
        rule.descriptorCount = 0;
        rule.weightMinimum = rule.weightMaximum = 400;
        rule.stretchMinimum = rule.stretchMaximum = 100;
        rule.obliqueMinimum = rule.obliqueMaximum = 0;
        rule.style = 0;
        rule.display = 0;
        rule.layer = layer;
        SyntaxItems items;
        m_parser.parseBlockContents(item.block, items);
        Vector<FontSource, Pool::Style> sources;
        Vector<UnicodeRange, Pool::Style> ranges;
        DeclarationCollector extras(m_arena);
        for (const SyntaxItem& entry : items) {
            if (entry.kind != SyntaxKind::Declaration)
                continue;
            StringView name = entry.name;
            if (fontFaceDescriptor(name, entry.prelude, rule, sources, ranges) == FontFaceDescriptorResult::Unknown) {
                Declaration declaration;
                declaration.value = makeText(m_arena, ValueKind::Unparsed, text(entry.prelude));
                declaration.property = PropertyId::Invalid;
                declaration.flags = kDeclarationCustom;
                declaration.reserved = 0;
                declaration.name = m_options.atoms.internAsciiLowercase(name);
                extras.add(declaration);
            }
        }
        if (rule.family.isEmpty() || sources.isEmpty())
            return;
        rule.family = copy(rule.family);
        FontSource* sourceStorage = m_arena.makeArray<FontSource>(sources.size());
        for (usize index = 0; index < sources.size(); ++index) {
            sourceStorage[index] = sources[index];
            sourceStorage[index].location = copy(sources[index].location);
        }
        rule.sources = sourceStorage;
        rule.sourceCount = static_cast<u32>(sources.size());
        if (!ranges.isEmpty()) {
            UnicodeRange* rangeStorage = m_arena.makeArray<UnicodeRange>(ranges.size());
            for (usize index = 0; index < ranges.size(); ++index)
                rangeStorage[index] = ranges[index];
            rule.ranges = rangeStorage;
            rule.rangeCount = static_cast<u32>(ranges.size());
        }
        DeclarationBlock block = extras.finish();
        rule.descriptors = block.items;
        rule.descriptorCount = block.count;
        m_sheet.fontFaces.push(rule);
    }

    void propertyRule(const SyntaxItem& item)
    {
        if (!item.hasBlock)
            return;
        ValueStream stream(m_tokens, m_source, item.prelude, m_arena);
        const Token& name = stream.next();
        if (name.type != TokenType::Ident || !name.value.startsWith("--") || !stream.atEnd())
            return;
        PropertyRule rule;
        rule.name = m_options.atoms.intern(name.value);
        rule.initial = StringView();
        rule.inherits = false;
        rule.hasInitial = false;
        bool hasSyntax = false;
        bool hasInherits = false;
        SyntaxItems items;
        m_parser.parseBlockContents(item.block, items);
        for (const SyntaxItem& entry : items) {
            if (entry.kind != SyntaxKind::Declaration)
                continue;
            ValueStream value(m_tokens, m_source, entry.prelude, m_arena);
            if (entry.name.equalsIgnoringAsciiCase("syntax")) {
                const Token& token = value.next();
                if (token.type == TokenType::String && value.atEnd()) {
                    hasSyntax = parseCustomSyntax(token.value, m_arena, rule.syntax);
                }
            } else if (entry.name.equalsIgnoringAsciiCase("inherits")) {
                const Token& token = value.next();
                if ((token.isIdent("true") || token.isIdent("false")) && value.atEnd()) {
                    rule.inherits = token.isIdent("true");
                    hasInherits = true;
                }
            } else if (entry.name.equalsIgnoringAsciiCase("initial-value")) {
                rule.initial = copy(text(entry.prelude));
                rule.hasInitial = true;
            }
        }
        if (!hasSyntax || !hasInherits)
            return;
        if (rule.hasInitial && !isIndependentValue(rule.syntax, rule.initial, m_arena))
            return;
        m_sheet.properties.push(rule);
    }

    void recordRule(const SyntaxItem& item, Vector<AtRuleRecord, Pool::Style>& target, const RuleCondition* condition, u16 layer, bool declarations)
    {
        if (!item.hasBlock)
            return;
        AtRuleRecord record;
        record.name = copy(item.name);
        record.prelude = copy(text(item.prelude));
        record.condition = condition;
        record.layer = layer;
        record.descriptors = nullptr;
        record.descriptorCount = 0;
        SyntaxItems items;
        m_parser.parseBlockContents(item.block, items);
        if (declarations) {
            DeclarationCollector collector(m_arena);
            for (const SyntaxItem& entry : items) {
                if (entry.kind == SyntaxKind::Declaration)
                    declaration(entry, collector);
            }
            record.block = collector.finish();
        }
        Vector<NamedDescriptor, Pool::Style> descriptors;
        for (const SyntaxItem& entry : items) {
            if (entry.kind != SyntaxKind::Declaration)
                continue;
            descriptors.push(NamedDescriptor { copy(entry.name), copy(text(entry.prelude)) });
        }
        if (!descriptors.isEmpty()) {
            NamedDescriptor* storage = m_arena.makeArray<NamedDescriptor>(descriptors.size());
            for (usize index = 0; index < descriptors.size(); ++index)
                storage[index] = descriptors[index];
            record.descriptors = storage;
            record.descriptorCount = static_cast<u32>(descriptors.size());
        }
        target.push(record);
    }

    void scopeRule(const SyntaxItem& item, const SelectorList* parent, const RuleCondition* condition, u16 layer)
    {
        ValueStream stream(m_tokens, m_source, item.prelude, m_arena);
        const SelectorList* start = nullptr;
        const SelectorList* end = nullptr;
        const Token& first = stream.peek();
        if (first.type == TokenType::LeftParen) {
            stream.next();
            start = parseSelectors(stream.blockContents(first), parent);
            if (!start)
                return;
        }
        if (stream.peek().isIdent("to")) {
            stream.next();
            const Token& limit = stream.peek();
            if (limit.type != TokenType::LeftParen)
                return;
            stream.next();
            end = parseSelectors(stream.blockContents(limit), nullptr);
            if (!end)
                return;
        }
        if (!stream.atEnd())
            return;
        RuleCondition* scope = const_cast<RuleCondition*>(makeCondition(condition, RuleConditionType::Scope));
        scope->scopeStart = start;
        scope->scopeEnd = end;
        const SelectorList* implicit = scopeParent();
        const bool outerRoot = m_scopeHasRoot;
        m_scopeHasRoot = start != nullptr;
        groupBodyAsRules(item, parent ? parent : implicit, scope, layer, parent == nullptr);
        m_scopeHasRoot = outerRoot;
    }

    const SelectorList* scopeParent()
    {
        if (m_scopeSelector)
            return m_scopeSelector;
        static constexpr char kText[] = ":where(:scope)";
        StringView text(kText, sizeof(kText) - 1);
        TokenList tokens;
        tokenize(text, m_arena, tokens);
        SelectorParseContext context { m_arena, m_options.atoms };
        m_scopeSelector = parseSelectorList(tokens, TokenRange { 0, static_cast<u32>(tokens.size() - 1) }, context);
        return m_scopeSelector;
    }

    void groupBodyAsRules(const SyntaxItem& item, const SelectorList* parent, const RuleCondition* condition, u16 layer, bool implicitScope)
    {
        if (!item.hasBlock || m_depth > 64)
            return;
        ++m_depth;
        SyntaxItems contents;
        m_parser.parseBlockContents(item.block, contents);
        DeclarationCollector collector(m_arena);
        for (const SyntaxItem& entry : contents) {
            switch (entry.kind) {
            case SyntaxKind::Declaration:
                declaration(entry, collector);
                break;
            case SyntaxKind::QualifiedRule:
                emitStyleRule(parent, collector, condition, layer);
                styleRule(entry, parent, condition, layer);
                break;
            case SyntaxKind::AtRule:
                emitStyleRule(parent, collector, condition, layer);
                atRule(entry, parent, condition, layer, false);
                break;
            case SyntaxKind::Invalid:
                break;
            }
        }
        if (!implicitScope || !collector.isEmpty())
            emitStyleRule(parent, collector, condition, layer);
        --m_depth;
    }

    void atRule(const SyntaxItem& item, const SelectorList* parent, const RuleCondition* condition, u16 layer, bool topLevel)
    {
        StringView name = item.name;
        if (name.equalsIgnoringAsciiCase("media")) {
            RuleCondition* media = const_cast<RuleCondition*>(makeCondition(condition, RuleConditionType::Media));
            media->media = parseMediaQueryList(m_tokens, m_source, item.prelude, m_arena);
            if (topLevel)
                m_seenRule = true;
            groupBody(item, parent, media, layer);
            return;
        }
        if (name.equalsIgnoringAsciiCase("supports")) {
            bool result = false;
            if (topLevel)
                m_seenRule = true;
            if (evaluateSupports(item.prelude, result) && result)
                groupBody(item, parent, condition, layer);
            return;
        }
        if (name.equalsIgnoringAsciiCase("layer")) {
            if (topLevel && item.hasBlock)
                m_seenRule = true;
            layerRule(item, parent, condition);
            return;
        }
        if (name.equalsIgnoringAsciiCase("container")) {
            if (topLevel)
                m_seenRule = true;
            ValueStream stream(m_tokens, m_source, item.prelude, m_arena);
            Atom containerName;
            const Token& first = stream.peek();
            if (first.type == TokenType::Ident && !first.isIdent("not") && !first.isIdent("and") && !first.isIdent("or")) {
                Keyword keyword = lookupKeyword(first.value);
                if (keyword == Keyword::None || keyword == Keyword::Initial || keyword == Keyword::Inherit || keyword == Keyword::Unset || keyword == Keyword::Default)
                    return;
                containerName = m_options.atoms.intern(first.value);
                stream.next();
            }
            const Condition* query = stream.atEnd() ? nullptr : parseCondition(stream, ConditionDomain::Container, true);
            if ((!query && containerName.isNull()) || !stream.atEnd())
                return;
            RuleCondition* container = const_cast<RuleCondition*>(makeCondition(condition, RuleConditionType::Container));
            container->container = query;
            container->containerName = containerName;
            groupBody(item, parent, container, layer);
            return;
        }
        if (name.equalsIgnoringAsciiCase("starting-style")) {
            if (topLevel)
                m_seenRule = true;
            if (!m_parser.trim(item.prelude).isEmpty())
                return;
            const RuleCondition* starting = makeCondition(condition, RuleConditionType::StartingStyle);
            groupBody(item, parent, starting, layer);
            return;
        }
        if (name.equalsIgnoringAsciiCase("scope")) {
            if (topLevel)
                m_seenRule = true;
            scopeRule(item, parent, condition, layer);
            return;
        }
        if (parent)
            return;
        if (name.equalsIgnoringAsciiCase("import")) {
            if (topLevel)
                importRule(item);
            return;
        }
        if (name.equalsIgnoringAsciiCase("namespace")) {
            if (topLevel)
                namespaceRule(item);
            return;
        }
        if (name.equalsIgnoringAsciiCase("charset"))
            return;
        if (topLevel)
            m_seenRule = true;
        if (name.equalsIgnoringAsciiCase("font-face")) {
            fontFaceRule(item, condition, layer);
        } else if (name.equalsIgnoringAsciiCase("keyframes") || name.equalsIgnoringAsciiCase("-webkit-keyframes")) {
            keyframesRule(item, condition, layer);
        } else if (name.equalsIgnoringAsciiCase("property")) {
            propertyRule(item);
        } else if (name.equalsIgnoringAsciiCase("counter-style")) {
            recordRule(item, m_sheet.counterStyles, condition, layer, false);
        } else if (name.equalsIgnoringAsciiCase("page")) {
            recordRule(item, m_sheet.pages, condition, layer, true);
        } else if (name.equalsIgnoringAsciiCase("position-try")) {
            recordRule(item, m_sheet.positionTries, condition, layer, true);
        } else if (name.equalsIgnoringAsciiCase("font-feature-values")) {
            recordRule(item, m_sheet.fontFeatureValues, condition, layer, false);
        } else if (name.equalsIgnoringAsciiCase("font-palette-values")) {
            recordRule(item, m_sheet.fontPaletteValues, condition, layer, false);
        } else if (name.equalsIgnoringAsciiCase("view-transition")) {
            recordRule(item, m_sheet.viewTransitions, condition, layer, false);
        }
    }

    StyleSheet& m_sheet;
    const StyleSheetParseOptions& m_options;
    const TokenList& m_tokens;
    StringView m_source;
    SyntaxParser m_parser;
    Arena& m_arena;
    StringView m_layerPrefix;
    const StringView* m_baseUrl { nullptr };
    const SelectorList* m_scopeSelector { nullptr };
    bool m_scopeHasRoot { false };
    u32 m_anonymousLayers { 0 };
    u32 m_depth { 0 };
    bool m_seenRule { false };
};

}

StyleSheet* parseStyleSheet(StringView text, const StyleSheetParseOptions& options)
{
    constexpr usize kMinimumChunk = 1024, kMaximumChunk = 16 * 1024;
    const usize chunkSize = min(max(text.length() * 4, kMinimumChunk), kMaximumChunk);
    StyleSheet* sheet = constructAt<StyleSheet>(memory::allocate(Pool::Style, sizeof(StyleSheet)), options.origin, chunkSize);
    Arena scratch(Pool::Style, 32 * 1024);
    TokenList tokens;
    tokenize(text, scratch, tokens);
    SheetBuilder builder(*sheet, sheet->arena(), options, tokens, text);
    builder.topLevel();
    return sheet;
}

bool parseDeclarationList(StringView text, const StyleSheetParseOptions& options, Arena& arena, DeclarationBlock& block)
{
    DeclarationCollector collector(arena);
    if (parsePixelDeclarations(text, collector)) {
        block = collector.finish();
        block.onlyPixelLengths = true;
        return true;
    }
    collector.clear();
    StyleSheet sheet(options.origin);
    Arena scratch(Pool::Style, 8 * 1024);
    TokenList tokens;
    tokenize(text, scratch, tokens);
    SheetBuilder builder(sheet, arena, options, tokens, text);
    builder.declarations(TokenRange { 0, static_cast<u32>(tokens.size()) }, collector);
    block = collector.finish();
    return true;
}

bool parseFontFaceDescriptor(StringView name, StringView value, const StyleSheetParseOptions& options, Arena& arena, FontFaceRule& rule,
    Vector<FontSource, Pool::Style>& sources, Vector<UnicodeRange, Pool::Style>& ranges)
{
    StyleSheet sheet(options.origin);
    Arena scratch(Pool::Style, 4 * 1024);
    TokenList tokens;
    tokenize(value, scratch, tokens);
    SheetBuilder builder(sheet, arena, options, tokens, value);
    return builder.standaloneFontFaceDescriptor(name, TokenRange { 0, static_cast<u32>(tokens.size()) }, rule, sources, ranges);
}

bool evaluateSupportsCondition(StringView text, const StyleSheetParseOptions& options)
{
    StyleSheet sheet(options.origin);
    Arena scratch(Pool::Style, 4 * 1024);
    TokenList tokens;
    tokenize(text, scratch, tokens);
    SheetBuilder builder(sheet, scratch, options, tokens, text);
    bool result = false;
    return builder.supports(TokenRange { 0, static_cast<u32>(tokens.size()) }, result) && result;
}

bool parseKeyframeOffsets(ValueStream& stream, Vector<float, Pool::Style>& offsets)
{
    do {
        const auto& token = stream.next();
        if (token.isIdent("from"))
            offsets.push(0);
        else if (token.isIdent("to"))
            offsets.push(1);
        else if (token.type == TokenType::Percentage && token.number >= 0 && token.number <= 100)
            offsets.push(static_cast<float>(token.number / 100));
        else
            return false;
    } while (stream.consumeComma());
    return stream.atEnd();
}

}
