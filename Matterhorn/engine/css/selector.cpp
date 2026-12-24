#include "css/selector.h"

namespace mh::css {

namespace {


struct PseudoClassName {
    const char* name;
    PseudoClass value;
};

const PseudoClassName kPseudoClasses[] = {
    { "root", PseudoClass::Root },
    { "host", PseudoClass::Host },
    { "empty", PseudoClass::Empty },
    { "first-child", PseudoClass::FirstChild },
    { "last-child", PseudoClass::LastChild },
    { "only-child", PseudoClass::OnlyChild },
    { "first-of-type", PseudoClass::FirstOfType },
    { "last-of-type", PseudoClass::LastOfType },
    { "only-of-type", PseudoClass::OnlyOfType },
    { "link", PseudoClass::Link },
    { "any-link", PseudoClass::AnyLink },
    { "visited", PseudoClass::Visited },
    { "hover", PseudoClass::Hover },
    { "active", PseudoClass::Active },
    { "focus", PseudoClass::Focus },
    { "focus-visible", PseudoClass::FocusVisible },
    { "focus-within", PseudoClass::FocusWithin },
    { "target", PseudoClass::Target },
    { "checked", PseudoClass::Checked },
    { "disabled", PseudoClass::Disabled },
    { "enabled", PseudoClass::Enabled },
    { "required", PseudoClass::Required },
    { "optional", PseudoClass::Optional },
    { "read-only", PseudoClass::ReadOnly },
    { "read-write", PseudoClass::ReadWrite },
    { "placeholder-shown", PseudoClass::PlaceholderShown },
    { "default", PseudoClass::Default },
    { "indeterminate", PseudoClass::Indeterminate },
    { "valid", PseudoClass::Valid },
    { "invalid", PseudoClass::Invalid },
    { "in-range", PseudoClass::InRange },
    { "out-of-range", PseudoClass::OutOfRange },
    { "scope", PseudoClass::Scope },
    { "defined", PseudoClass::Defined },
    { "autofill", PseudoClass::Autofill },
    { "-webkit-autofill", PseudoClass::Autofill },
    { "playing", PseudoClass::Playing },
    { "paused", PseudoClass::Paused },
    { "fullscreen", PseudoClass::Fullscreen },
    { "modal", PseudoClass::Modal },
    { "popover-open", PseudoClass::PopoverOpen },
    { "user-invalid", PseudoClass::Never },
    { "user-valid", PseudoClass::Never },
    { "picture-in-picture", PseudoClass::Never },
    { "blank", PseudoClass::Never },
    { "current", PseudoClass::Never },
    { "past", PseudoClass::Never },
    { "future", PseudoClass::Never },
    { "target-within", PseudoClass::Never },
    { "local-link", PseudoClass::Never },
    { "open", PseudoClass::Never },
    { "closed", PseudoClass::Never },
    { "muted", PseudoClass::Never },
    { "seeking", PseudoClass::Never },
    { "buffering", PseudoClass::Never },
    { "stalled", PseudoClass::Never },
    { "volume-locked", PseudoClass::Never },
};

struct PseudoElementName {
    const char* name;
    PseudoElement value;
};

const PseudoElementName kPseudoElements[] = {
    { "before", PseudoElement::Before },
    { "after", PseudoElement::After },
    { "first-line", PseudoElement::FirstLine },
    { "first-letter", PseudoElement::FirstLetter },
    { "marker", PseudoElement::Marker },
    { "placeholder", PseudoElement::Placeholder },
    { "selection", PseudoElement::Selection },
    { "backdrop", PseudoElement::Backdrop },
    { "file-selector-button", PseudoElement::FileSelectorButton },
};

class Parser {
public:
    Parser(const TokenList& tokens, SelectorParseContext& context)
        : m_tokens(tokens)
        , m_context(context)
    {
    }

    const SelectorList* list(TokenRange range, bool forgiving, bool relative);

private:
    struct Building {
        Vector<SimpleSelector, Pool::Style> simples;
        Vector<Compound, Pool::Style> compounds;
        u32 specificity { 0 };
        PseudoElement pseudoElement { PseudoElement::None };
    };

    bool complex(TokenRange range, bool relative, Selector& out);
    bool compound(u32& index, u32 end, Building& building);
    bool attribute(TokenRange range, SimpleSelector& simple);
    bool namespaceAllowed(const Token& prefix) const;
    bool pseudo(u32& index, u32 end, Building& building);
    bool functionalPseudo(TokenRange arguments, PseudoClass kind, SimpleSelector& simple, u32& specificity);
    bool functionalArguments(TokenRange arguments, PseudoClass kind, SimpleSelector& simple, u32& specificity);
    StringView copy(StringView text);
    Atom lowered(StringView text) { return m_context.atoms.internAsciiLowercase(text); }
    const Token& at(u32 index) const { return m_tokens[index]; }
    bool adjacentDelim(u32 index, u32 end, u32 delim) const { return index < end && at(index).isDelim(delim); }

    const TokenList& m_tokens;
    SelectorParseContext& m_context;
    u32 m_depth { 0 };
    bool m_sawNesting { false };
};

StringView Parser::copy(StringView text)
{
    if (text.isEmpty())
        return StringView("", 0);
    return StringView(m_context.arena.copyString(text.data(), text.length()), text.length());
}

bool Parser::attribute(TokenRange range, SimpleSelector& simple)
{
    u32 index = range.begin;
    u32 end = range.end;
    while (index < end && at(index).type == TokenType::Whitespace)
        ++index;
    simple.kind = SimpleKind::Attribute;
    simple.anyNamespace = true;
    if (index + 1 < end && (at(index).isDelim('*') || at(index).type == TokenType::Ident) && at(index + 1).isDelim('|') && index + 2 < end && at(index + 2).type == TokenType::Ident) {
        if (!namespaceAllowed(at(index)))
            return false;
        index += 2;
    } else if (index < end && at(index).isDelim('|') && index + 1 < end && at(index + 1).type == TokenType::Ident) {
        simple.anyNamespace = false;
        index += 1;
    }
    if (index >= end || at(index).type != TokenType::Ident)
        return false;
    simple.name = lowered(at(index).value);
    simple.atom = m_context.atoms.intern(at(index).value);
    ++index;
    while (index < end && at(index).type == TokenType::Whitespace)
        ++index;
    if (index >= end) {
        simple.detail = static_cast<u8>(AttributeMatch::Exists);
        return true;
    }
    AttributeMatch match;
    const Token& op = at(index);
    if (op.isDelim('=')) {
        match = AttributeMatch::Equals;
        index += 1;
    } else if (index + 1 < end && at(index + 1).isDelim('=') && op.type == TokenType::Delim) {
        switch (op.delim) {
        case '~':
            match = AttributeMatch::Includes;
            break;
        case '|':
            match = AttributeMatch::DashMatch;
            break;
        case '^':
            match = AttributeMatch::Prefix;
            break;
        case '$':
            match = AttributeMatch::Suffix;
            break;
        case '*':
            match = AttributeMatch::Substring;
            break;
        default:
            return false;
        }
        index += 2;
    } else {
        return false;
    }
    while (index < end && at(index).type == TokenType::Whitespace)
        ++index;
    if (index >= end || (at(index).type != TokenType::Ident && at(index).type != TokenType::String))
        return false;
    simple.value = copy(at(index).value);
    simple.detail = static_cast<u8>(match);
    ++index;
    while (index < end && at(index).type == TokenType::Whitespace)
        ++index;
    if (index < end && at(index).type == TokenType::Ident) {
        if (at(index).value.equalsIgnoringAsciiCase("i"))
            simple.caseInsensitive = true;
        else if (!at(index).value.equalsIgnoringAsciiCase("s"))
            return false;
        ++index;
        while (index < end && at(index).type == TokenType::Whitespace)
            ++index;
    }
    return index == end;
}

bool Parser::functionalPseudo(TokenRange arguments, PseudoClass kind, SimpleSelector& simple, u32& specificity)
{
    simple.detail = static_cast<u8>(kind);
    ++m_depth;
    bool ok = functionalArguments(arguments, kind, simple, specificity);
    --m_depth;
    return ok;
}

bool Parser::functionalArguments(TokenRange arguments, PseudoClass kind, SimpleSelector& simple, u32& specificity)
{
    switch (kind) {
    case PseudoClass::Host: {
        const SelectorList* inner = list(arguments, false, false);
        if (!inner || inner->count != 1 || inner->selectors[0].compoundCount != 1 || inner->selectors[0].pseudoElement != PseudoElement::None)
            return false;
        simple.list = inner;
        specificity += specificityB + inner->selectors[0].specificity;
        return true;
    }
    case PseudoClass::Not:
    case PseudoClass::Is:
    case PseudoClass::Where: {
        const SelectorList* inner = list(arguments, kind != PseudoClass::Not, false);
        if (!inner)
            return false;
        simple.list = inner;
        if (kind != PseudoClass::Where)
            specificity += maximumSpecificity(*inner);
        return true;
    }
    case PseudoClass::Has: {
        const SelectorList* inner = list(arguments, false, true);
        if (!inner || !inner->count)
            return false;
        simple.list = inner;
        specificity += maximumSpecificity(*inner);
        return true;
    }
    case PseudoClass::NthChild:
    case PseudoClass::NthLastChild:
    case PseudoClass::NthOfType:
    case PseudoClass::NthLastOfType: {
        u32 split = arguments.end;
        if (kind == PseudoClass::NthChild || kind == PseudoClass::NthLastChild) {
            for (u32 index = arguments.begin; index < arguments.end; ++index) {
                if (at(index).isIdent("of")) {
                    split = index;
                    break;
                }
            }
        }
        if (!parseNth(m_tokens, TokenRange { arguments.begin, split }, simple.a, simple.b))
            return false;
        specificity += specificityB;
        if (split < arguments.end) {
            const SelectorList* inner = list(TokenRange { split + 1, arguments.end }, false, false);
            if (!inner)
                return false;
            simple.list = inner;
            specificity += maximumSpecificity(*inner);
        }
        return true;
    }
    case PseudoClass::Lang:
    case PseudoClass::Dir: {
        TokenRange trimmed = arguments;
        while (trimmed.begin < trimmed.end && at(trimmed.begin).type == TokenType::Whitespace)
            ++trimmed.begin;
        while (trimmed.end > trimmed.begin && at(trimmed.end - 1).type == TokenType::Whitespace)
            --trimmed.end;
        if (trimmed.isEmpty())
            return false;
        const Token& value = at(trimmed.begin);
        if (value.type != TokenType::Ident && value.type != TokenType::String)
            return false;
        if (kind == PseudoClass::Dir && (trimmed.end != trimmed.begin + 1 || value.type != TokenType::Ident || !(value.value.equalsIgnoringAsciiCase("ltr") || value.value.equalsIgnoringAsciiCase("rtl"))))
            return false;
        simple.value = copy(value.value);
        specificity += specificityB;
        return true;
    }
    default:
        break;
    }
    return false;
}

bool Parser::pseudo(u32& index, u32 end, Building& building)
{
    ++index;
    bool element = false;
    if (index < end && at(index).type == TokenType::Colon) {
        element = true;
        ++index;
    }
    if (index >= end)
        return false;
    const Token& name = at(index);
    if (name.type != TokenType::Ident && name.type != TokenType::Function)
        return false;
    bool legacy = !element && name.type == TokenType::Ident && (name.value.equalsIgnoringAsciiCase("before") || name.value.equalsIgnoringAsciiCase("after") || name.value.equalsIgnoringAsciiCase("first-line") || name.value.equalsIgnoringAsciiCase("first-letter"));
    if (element || legacy) {
        if (building.pseudoElement != PseudoElement::None)
            return false;
        if (name.type == TokenType::Function) {
            if (!element)
                return false;
            StringView fn = name.value;
            if (!(fn.equalsIgnoringAsciiCase("slotted") || fn.equalsIgnoringAsciiCase("part") || fn.equalsIgnoringAsciiCase("highlight") || fn.equalsIgnoringAsciiCase("cue") || fn.equalsIgnoringAsciiCase("cue-region") || fn.equalsIgnoringAsciiCase("view-transition-group") || fn.equalsIgnoringAsciiCase("view-transition-image-pair") || fn.equalsIgnoringAsciiCase("view-transition-old") || fn.equalsIgnoringAsciiCase("view-transition-new")))
                return false;
            u32 close = name.match < end ? name.match : end;
            building.pseudoElement = PseudoElement::ShadowPart;
            building.specificity += specificityC;
            index = close < end ? close + 1 : end;
            return true;
        }
        for (const PseudoElementName& entry : kPseudoElements) {
            if (name.value.equalsIgnoringAsciiCase(StringView::fromCString(entry.name))) {
                building.pseudoElement = entry.value;
                building.specificity += specificityC;
                ++index;
                return true;
            }
        }
        return false;
    }
    SimpleSelector simple {};
    simple.kind = SimpleKind::PseudoClass;
    if (name.type == TokenType::Ident) {
        for (const PseudoClassName& entry : kPseudoClasses) {
            if (name.value.equalsIgnoringAsciiCase(StringView::fromCString(entry.name))) {
                simple.detail = static_cast<u8>(entry.value);
                building.specificity += specificityB;
                building.simples.push(simple);
                ++index;
                return true;
            }
        }
        return false;
    }
    PseudoClass kind;
    StringView fn = name.value;
    if (fn.equalsIgnoringAsciiCase("not"))
        kind = PseudoClass::Not;
    else if (fn.equalsIgnoringAsciiCase("is") || fn.equalsIgnoringAsciiCase("matches") || fn.equalsIgnoringAsciiCase("-webkit-any"))
        kind = PseudoClass::Is;
    else if (fn.equalsIgnoringAsciiCase("where"))
        kind = PseudoClass::Where;
    else if (fn.equalsIgnoringAsciiCase("has"))
        kind = PseudoClass::Has;
    else if (fn.equalsIgnoringAsciiCase("host"))
        kind = PseudoClass::Host;
    else if (fn.equalsIgnoringAsciiCase("nth-child"))
        kind = PseudoClass::NthChild;
    else if (fn.equalsIgnoringAsciiCase("nth-last-child"))
        kind = PseudoClass::NthLastChild;
    else if (fn.equalsIgnoringAsciiCase("nth-of-type"))
        kind = PseudoClass::NthOfType;
    else if (fn.equalsIgnoringAsciiCase("nth-last-of-type"))
        kind = PseudoClass::NthLastOfType;
    else if (fn.equalsIgnoringAsciiCase("lang"))
        kind = PseudoClass::Lang;
    else if (fn.equalsIgnoringAsciiCase("dir"))
        kind = PseudoClass::Dir;
    else
        return false;
    u32 close = name.match < end ? name.match : end;
    if (!functionalPseudo(TokenRange { index + 1, close }, kind, simple, building.specificity))
        return false;
    building.simples.push(simple);
    index = close < end ? close + 1 : end;
    return true;
}

bool Parser::namespaceAllowed(const Token& prefix) const
{
    if (prefix.isDelim('*'))
        return true;
    if (!m_context.namespacePrefixes)
        return false;
    Atom atom = m_context.atoms.find(prefix.value);
    for (Atom declared : *m_context.namespacePrefixes) {
        if (declared == atom)
            return true;
    }
    return false;
}

bool Parser::compound(u32& index, u32 end, Building& building)
{
    usize before = building.simples.size();
    bool sawType = false;
    const Token& first = at(index);
    u32 typeIndex = index;
    bool anyNamespace = true;
    if (index + 1 < end && at(index + 1).isDelim('|') && (first.type == TokenType::Ident || first.isDelim('*')) && index + 2 < end && (at(index + 2).type == TokenType::Ident || at(index + 2).isDelim('*'))) {
        if (!namespaceAllowed(first))
            return false;
        typeIndex = index + 2;
        index += 2;
    } else if (first.isDelim('|') && index + 1 < end && (at(index + 1).type == TokenType::Ident || at(index + 1).isDelim('*'))) {
        anyNamespace = false;
        typeIndex = index + 1;
        index += 1;
    }
    const Token& type = at(typeIndex);
    if (index < end && type.type == TokenType::Ident) {
        SimpleSelector simple {};
        simple.kind = SimpleKind::Tag;
        simple.name = lowered(type.value);
        simple.atom = m_context.atoms.intern(type.value);
        simple.anyNamespace = anyNamespace;
        building.simples.push(simple);
        building.specificity += specificityC;
        ++index;
        sawType = true;
    } else if (index < end && type.isDelim('*')) {
        SimpleSelector simple {};
        simple.kind = SimpleKind::Universal;
        simple.anyNamespace = anyNamespace;
        building.simples.push(simple);
        ++index;
        sawType = true;
    }
    while (index < end) {
        const Token& token = at(index);
        if (token.type == TokenType::Hash) {
            if (!(token.flags & kTokenIdHash))
                return false;
            SimpleSelector simple {};
            simple.kind = SimpleKind::Id;
            simple.atom = m_context.atoms.intern(token.value);
            building.simples.push(simple);
            building.specificity += specificityA;
            ++index;
            continue;
        }
        if (token.isDelim('.')) {
            if (index + 1 >= end || at(index + 1).type != TokenType::Ident)
                return false;
            SimpleSelector simple {};
            simple.kind = SimpleKind::Class;
            simple.atom = m_context.atoms.intern(at(index + 1).value);
            building.simples.push(simple);
            building.specificity += specificityB;
            index += 2;
            continue;
        }
        if (token.type == TokenType::LeftBracket) {
            u32 close = token.match < end ? token.match : end;
            SimpleSelector simple {};
            if (!attribute(TokenRange { index + 1, close }, simple))
                return false;
            building.simples.push(simple);
            building.specificity += specificityB;
            index = close < end ? close + 1 : end;
            continue;
        }
        if (token.type == TokenType::Colon) {
            if (!pseudo(index, end, building))
                return false;
            continue;
        }
        if (token.isDelim('&')) {
            SimpleSelector simple {};
            simple.kind = SimpleKind::Nesting;
            simple.list = m_context.parent;
            if (m_context.parent)
                building.specificity += maximumSpecificity(*m_context.parent);
            building.simples.push(simple);
            m_sawNesting = true;
            ++index;
            continue;
        }
        break;
    }
    if (building.simples.size() == before && !sawType && building.pseudoElement == PseudoElement::None)
        return false;
    if (building.simples.size() == before) {
        SimpleSelector simple {};
        simple.kind = SimpleKind::Universal;
        simple.anyNamespace = true;
        building.simples.push(simple);
    }
    return true;
}

bool Parser::complex(TokenRange range, bool relative, Selector& out)
{
    u32 index = range.begin;
    u32 end = range.end;
    while (index < end && at(index).type == TokenType::Whitespace)
        ++index;
    while (end > index && at(end - 1).type == TokenType::Whitespace)
        --end;
    if (index >= end)
        return false;
    Building building;
    bool outermost = m_depth == 0;
    if (outermost)
        m_sawNesting = false;
    Combinator leading = Combinator::None;
    if (relative || (m_context.nested && outermost)) {
        const Token& token = at(index);
        if (token.isDelim('>'))
            leading = Combinator::Child;
        else if (token.isDelim('+'))
            leading = Combinator::NextSibling;
        else if (token.isDelim('~'))
            leading = Combinator::SubsequentSibling;
        if (leading != Combinator::None) {
            ++index;
            while (index < end && at(index).type == TokenType::Whitespace)
                ++index;
        }
    }
    Vector<Compound, Pool::Style> leftToRight;
    Vector<Combinator, Pool::Style> combinators;
    while (true) {
        if (building.pseudoElement != PseudoElement::None)
            return false;
        Compound current {};
        current.first = static_cast<u16>(building.simples.size());
        if (!compound(index, end, building))
            return false;
        current.count = static_cast<u16>(building.simples.size() - current.first);
        leftToRight.push(current);
        if (index >= end)
            break;
        bool whitespace = false;
        while (index < end && at(index).type == TokenType::Whitespace) {
            ++index;
            whitespace = true;
        }
        if (index >= end)
            break;
        Combinator combinator = Combinator::None;
        const Token& token = at(index);
        if (token.isDelim('>'))
            combinator = Combinator::Child;
        else if (token.isDelim('+'))
            combinator = Combinator::NextSibling;
        else if (token.isDelim('~'))
            combinator = Combinator::SubsequentSibling;
        if (combinator != Combinator::None) {
            ++index;
            while (index < end && at(index).type == TokenType::Whitespace)
                ++index;
            if (index >= end)
                return false;
        } else if (whitespace) {
            combinator = Combinator::Descendant;
        } else {
            return false;
        }
        combinators.push(combinator);
    }
    bool implicitNesting = outermost && m_context.nested && !relative && !m_sawNesting && m_context.parent;
    usize count = leftToRight.size() + (implicitNesting ? 1 : 0);
    Compound* compounds = m_context.arena.makeArray<Compound>(count);
    SimpleSelector* simples = m_context.arena.makeArray<SimpleSelector>(building.simples.size() + (implicitNesting ? 1 : 0));
    for (usize index2 = 0; index2 < building.simples.size(); ++index2)
        simples[index2] = building.simples[index2];
    for (usize position = 0; position < leftToRight.size(); ++position) {
        Compound compoundValue = leftToRight[leftToRight.size() - 1 - position];
        usize leftIndex = leftToRight.size() - 1 - position;
        compoundValue.combinator = leftIndex > 0 ? combinators[leftIndex - 1] : Combinator::None;
        compounds[position] = compoundValue;
    }
    if (implicitNesting) {
        compounds[leftToRight.size() - 1].combinator = leading == Combinator::None ? Combinator::Descendant : leading;
        SimpleSelector& nest = simples[building.simples.size()];
        nest = SimpleSelector {};
        nest.kind = SimpleKind::Nesting;
        nest.list = m_context.parent;
        compounds[leftToRight.size()] = Compound { static_cast<u16>(building.simples.size()), 1, Combinator::None };
        building.specificity += maximumSpecificity(*m_context.parent);
        leading = Combinator::None;
    }
    out.compounds = compounds;
    out.simples = simples;
    out.compoundCount = static_cast<u16>(count);
    out.specificity = building.specificity;
    out.pseudoElement = building.pseudoElement;
    out.relative = relative;
    out.leadingCombinator = relative && leading == Combinator::None ? Combinator::Descendant : leading;
    for (u32& hash : out.ancestorHashes)
        hash = 0;
    usize hashCount = 0;
    bool ancestor = false;
    for (usize position = 1; position < count && hashCount < 4; ++position) {
        Combinator relation = compounds[position - 1].combinator;
        if (relation == Combinator::Descendant || relation == Combinator::Child)
            ancestor = true;
        else if (relation == Combinator::NextSibling || relation == Combinator::SubsequentSibling)
            ancestor = false;
        if (!ancestor)
            continue;
        const Compound& current = compounds[position];
        for (u16 offset = 0; offset < current.count && hashCount < 4; ++offset) {
            const SimpleSelector& simple = simples[current.first + offset];
            u32 hash = 0;
            if (simple.kind == SimpleKind::Tag)
                hash = combineHash(kBloomTagSalt, m_context.atoms.hash(simple.name));
            else if (simple.kind == SimpleKind::Id)
                hash = combineHash(kBloomIdSalt, m_context.atoms.hash(simple.atom));
            else if (simple.kind == SimpleKind::Class)
                hash = combineHash(kBloomClassSalt, m_context.atoms.hash(simple.atom));
            if (hash)
                out.ancestorHashes[hashCount++] = hash;
        }
    }
    return true;
}

const SelectorList* Parser::list(TokenRange range, bool forgiving, bool relative)
{
    Vector<Selector, Pool::Style> selectors;
    u32 start = range.begin;
    u32 index = range.begin;
    while (true) {
        if (index >= range.end || at(index).type == TokenType::Comma) {
            Selector selector {};
            bool ok = complex(TokenRange { start, index }, relative, selector);
            if (ok)
                selectors.push(selector);
            else if (!forgiving)
                return nullptr;
            if (index >= range.end)
                break;
            ++index;
            start = index;
            continue;
        }
        const Token& token = at(index);
        index = token.opensBlock() ? (token.match < range.end ? token.match + 1 : range.end) : index + 1;
    }
    SelectorList* result = m_context.arena.make<SelectorList>();
    Selector* storage = selectors.isEmpty() ? nullptr : m_context.arena.makeArray<Selector>(selectors.size());
    for (usize position = 0; position < selectors.size(); ++position)
        storage[position] = selectors[position];
    result->selectors = storage;
    result->count = static_cast<u32>(selectors.size());
    return result;
}

bool parseInteger(const Token& token, bool requireUnsigned, i32& value)
{
    if (token.type != TokenType::Number || !token.isInteger())
        return false;
    if (requireUnsigned && (token.flags & kTokenSigned))
        return false;
    double number = token.number;
    if (number > 2147483647.0)
        number = 2147483647.0;
    if (number < -2147483648.0)
        number = -2147483648.0;
    value = static_cast<i32>(number);
    return true;
}

bool parseDigits(StringView text, i32& value)
{
    if (text.isEmpty())
        return false;
    i64 result = 0;
    for (char c : text) {
        if (c < '0' || c > '9')
            return false;
        if (result < 2147483647)
            result = result * 10 + (c - '0');
    }
    value = result > 2147483647 ? 2147483647 : static_cast<i32>(result);
    return true;
}

}

u32 maximumSpecificity(const SelectorList& list)
{
    u32 maximum = 0;
    for (u32 index = 0; index < list.count; ++index) {
        if (list.selectors[index].specificity > maximum)
            maximum = list.selectors[index].specificity;
    }
    return maximum;
}

bool parseNth(const TokenList& tokens, TokenRange range, i32& a, i32& b)
{
    u32 index = range.begin;
    u32 end = range.end;
    while (index < end && tokens[index].type == TokenType::Whitespace)
        ++index;
    while (end > index && tokens[end - 1].type == TokenType::Whitespace)
        --end;
    if (index >= end)
        return false;
    const Token& first = tokens[index];
    a = 0;
    b = 0;
    if (first.type == TokenType::Ident && index + 1 == end) {
        if (first.value.equalsIgnoringAsciiCase("odd")) {
            a = 2;
            b = 1;
            return true;
        }
        if (first.value.equalsIgnoringAsciiCase("even")) {
            a = 2;
            return true;
        }
    }
    if (first.type == TokenType::Number) {
        if (index + 1 != end)
            return false;
        return parseInteger(first, false, b);
    }
    StringView rest;
    if (first.type == TokenType::Dimension) {
        if (!first.isInteger())
            return false;
        double number = first.number;
        a = number > 2147483647.0 ? 2147483647 : number < -2147483648.0 ? -2147483647 - 1 : static_cast<i32>(number);
        rest = first.value;
    } else if (first.type == TokenType::Ident) {
        rest = first.value;
        if (!rest.isEmpty() && rest[0] == '-') {
            a = -1;
            rest = rest.substring(1);
        } else {
            a = 1;
        }
    } else if (first.isDelim('+') && index + 1 < end && tokens[index + 1].type == TokenType::Ident) {
        ++index;
        rest = tokens[index].value;
        if (!rest.isEmpty() && rest[0] == '-')
            return false;
        a = 1;
    } else {
        return false;
    }
    if (rest.isEmpty() || (rest[0] != 'n' && rest[0] != 'N'))
        return false;
    rest = rest.substring(1);
    ++index;
    if (!rest.isEmpty()) {
        if (rest[0] != '-')
            return false;
        StringView digits = rest.substring(1);
        if (digits.isEmpty()) {
            while (index < end && tokens[index].type == TokenType::Whitespace)
                ++index;
            if (index >= end)
                return false;
            i32 value;
            if (!parseInteger(tokens[index], true, value))
                return false;
            b = -value;
            return index + 1 == end;
        }
        i32 value;
        if (!parseDigits(digits, value))
            return false;
        b = -value;
        return index == end;
    }
    while (index < end && tokens[index].type == TokenType::Whitespace)
        ++index;
    if (index >= end)
        return true;
    const Token& next = tokens[index];
    if (next.type == TokenType::Number) {
        if (!(next.flags & kTokenSigned) || !next.isInteger())
            return false;
        i32 value;
        parseInteger(next, false, value);
        b = value;
        return index + 1 == end;
    }
    if (next.isDelim('+') || next.isDelim('-')) {
        bool negative = next.isDelim('-');
        ++index;
        while (index < end && tokens[index].type == TokenType::Whitespace)
            ++index;
        if (index >= end)
            return false;
        i32 value;
        if (!parseInteger(tokens[index], true, value))
            return false;
        b = negative ? -value : value;
        return index + 1 == end;
    }
    return false;
}

PseudoElement pseudoElementForName(StringView name)
{
    for (const auto& entry : kPseudoElements) {
        if (name.equalsIgnoringAsciiCase(StringView::fromCString(entry.name)))
            return entry.value;
    }
    return PseudoElement::None;
}

StringView pseudoElementName(PseudoElement pseudo)
{
    for (const auto& entry : kPseudoElements) {
        if (entry.value == pseudo)
            return StringView::fromCString(entry.name);
    }
    return {};
}

const SelectorList* parseSelectorList(const TokenList& tokens, TokenRange range, SelectorParseContext& context)
{
    Parser parser(tokens, context);
    return parser.list(range, false, false);
}

const SelectorList* parseRelativeSelectorList(const TokenList& tokens, TokenRange range, SelectorParseContext& context)
{
    Parser parser(tokens, context);
    return parser.list(range, false, true);
}

}
