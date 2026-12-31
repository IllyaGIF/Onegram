#include "css/custom_syntax.h"

#include "css/property_parser.h"

namespace mh::css {
namespace {

struct SyntaxTypeName {
    const char* name;
    SyntaxType type;
};

constexpr SyntaxTypeName kSyntaxTypes[] = {
    { "angle", SyntaxType::Angle },
    { "color", SyntaxType::Color },
    { "custom-ident", SyntaxType::CustomIdent },
    { "image", SyntaxType::Image },
    { "integer", SyntaxType::Integer },
    { "length", SyntaxType::Length },
    { "length-percentage", SyntaxType::LengthPercentage },
    { "number", SyntaxType::Number },
    { "percentage", SyntaxType::Percentage },
    { "resolution", SyntaxType::Resolution },
    { "string", SyntaxType::String },
    { "time", SyntaxType::Time },
    { "transform-function", SyntaxType::TransformFunction },
    { "transform-list", SyntaxType::TransformList },
    { "url", SyntaxType::Url },
};

constexpr u32 kMaximumComponents = 32;

bool isWide(StringView text)
{
    static constexpr const char* names[] = { "initial", "inherit", "unset", "revert", "revert-layer", "default" };
    for (const char* name : names) {
        if (text.equalsIgnoringAsciiCase(StringView::fromCString(name)))
            return true;
    }
    return false;
}

bool parseComponent(StringView text, Arena& arena, SyntaxComponent& component)
{
    component.multiplier = SyntaxMultiplier::Single;
    if (text.isEmpty())
        return false;
    const char last = text[text.length() - 1];
    if (last == '+' || last == '#') {
        component.multiplier = last == '+' ? SyntaxMultiplier::SpaceList : SyntaxMultiplier::CommaList;
        text = StringView(text.data(), text.length() - 1);
    }
    if (text.isEmpty())
        return false;
    if (text[0] == '<') {
        if (text.length() < 3 || text[text.length() - 1] != '>')
            return false;
        const StringView name(text.data() + 1, text.length() - 2);
        for (const SyntaxTypeName& known : kSyntaxTypes) {
            if (name == StringView::fromCString(known.name)) {
                component.type = known.type;
                return known.type != SyntaxType::TransformList || component.multiplier == SyntaxMultiplier::Single;
            }
        }
        return false;
    }
    TokenList tokens;
    tokenize(text, arena, tokens);
    if (tokens.size() < 1 || tokens[0].type != TokenType::Ident || (tokens.size() > 1 && tokens[1].type != TokenType::EndOfFile) || isWide(tokens[0].value))
        return false;
    component.type = SyntaxType::Ident;
    component.ident = StringView(arena.copyString(tokens[0].value.data(), tokens[0].value.length()), tokens[0].value.length());
    return true;
}

bool consumeType(const SyntaxComponent& component, ValueStream& stream)
{
    Value value;
    switch (component.type) {
    case SyntaxType::Ident:
        return stream.peek().type == TokenType::Ident && stream.next().value == component.ident;
    case SyntaxType::Angle:
        return consumeAngle(stream, value);
    case SyntaxType::Color:
        return consumeColor(stream, value);
    case SyntaxType::CustomIdent:
        return stream.peek().type == TokenType::Ident && !isWide(stream.peek().value) && consumeCustomIdent(stream, value);
    case SyntaxType::Image:
        return consumeImage(stream, value);
    case SyntaxType::Integer:
        return consumeInteger(stream, value);
    case SyntaxType::Length:
        return consumeLength(stream, value, {});
    case SyntaxType::LengthPercentage:
        return consumeLengthPercentage(stream, value);
    case SyntaxType::Number:
        return consumeNumber(stream, value);
    case SyntaxType::Percentage:
        return consumePercentage(stream, value);
    case SyntaxType::Resolution:
        return consumeResolution(stream, value);
    case SyntaxType::String:
        return consumeString(stream, value);
    case SyntaxType::Time:
        return consumeTime(stream, value);
    case SyntaxType::TransformFunction:
    case SyntaxType::TransformList:
        return consumeTransformFunction(stream, value);
    case SyntaxType::Url:
        return consumeUrl(stream, value);
    }
    return false;
}

bool consumeComponent(const SyntaxComponent& component, ValueStream& stream)
{
    if (!consumeType(component, stream))
        return false;
    if (component.multiplier == SyntaxMultiplier::CommaList) {
        while (stream.consumeComma()) {
            if (!consumeType(component, stream))
                return false;
        }
    } else if (component.multiplier == SyntaxMultiplier::SpaceList || component.type == SyntaxType::TransformList) {
        while (!stream.atEnd()) {
            if (!consumeType(component, stream))
                return false;
        }
    }
    return stream.atEnd();
}

bool isRelativeUnit(StringView unit)
{
    static constexpr const char* names[] = { "em", "ex", "ch", "cap", "ic", "lh", "rem", "rex", "rch", "rcap", "ric", "rlh", "cqw", "cqh", "cqi", "cqb", "cqmin", "cqmax" };
    for (const char* name : names) {
        if (unit.equalsIgnoringAsciiCase(StringView::fromCString(name)))
            return true;
    }
    return false;
}

}

bool parseCustomSyntax(StringView text, Arena& arena, CustomSyntax& syntax)
{
    syntax = {};
    text = text.trimmedAsciiWhitespace();
    if (text.isEmpty())
        return false;
    if (text == "*")
        return true;
    SyntaxComponent components[kMaximumComponents];
    u32 count = 0;
    usize start = 0;
    while (true) {
        const usize found = text.find("|", start);
        const usize end = found == StringView::kNotFound ? text.length() : found;
        if (count == kMaximumComponents || !parseComponent(StringView(text.data() + start, end - start).trimmedAsciiWhitespace(), arena, components[count]))
            return false;
        ++count;
        if (found == StringView::kNotFound)
            break;
        start = found + 1;
    }
    SyntaxComponent* stored = arena.makeArray<SyntaxComponent>(count);
    for (u32 index = 0; index < count; ++index)
        stored[index] = components[index];
    syntax.components = stored;
    syntax.count = count;
    return true;
}

bool matchesCustomSyntax(const CustomSyntax& syntax, StringView text, Arena& arena)
{
    if (syntax.universal())
        return true;
    TokenList tokens;
    tokenize(text, arena, tokens);
    ValueStream stream(tokens, text, TokenRange { 0, static_cast<u32>(tokens.size() - 1) }, arena);
    if (stream.atEnd())
        return false;
    const u32 start = stream.mark();
    for (u32 index = 0; index < syntax.count; ++index) {
        stream.reset(start);
        if (consumeComponent(syntax.components[index], stream))
            return true;
    }
    return false;
}

bool isIndependentValue(const CustomSyntax& syntax, StringView text, Arena& arena)
{
    TokenList tokens;
    tokenize(text, arena, tokens);
    const TokenRange range { 0, static_cast<u32>(tokens.size() - 1) };
    if (containsVariableReference(tokens, range))
        return false;
    u32 depth = 0, significant = 0;
    for (u32 index = range.begin; index < range.end; ++index) {
        const Token& token = tokens[index];
        switch (token.type) {
        case TokenType::Whitespace:
            continue;
        case TokenType::BadString:
        case TokenType::BadUrl:
            return false;
        case TokenType::Function:
        case TokenType::LeftParen:
        case TokenType::LeftBracket:
        case TokenType::LeftBrace:
            ++depth;
            break;
        case TokenType::RightParen:
        case TokenType::RightBracket:
        case TokenType::RightBrace:
            if (!depth)
                return false;
            --depth;
            break;
        case TokenType::Semicolon:
            if (!depth)
                return false;
            break;
        case TokenType::Delim:
            if (!depth && token.delim == '!')
                return false;
            break;
        case TokenType::Dimension:
            if (!syntax.universal() && isRelativeUnit(token.value))
                return false;
            break;
        default:
            break;
        }
        ++significant;
    }
    if (significant == 1) {
        for (u32 index = range.begin; index < range.end; ++index) {
            if (tokens[index].type == TokenType::Ident && isWide(tokens[index].value) && !tokens[index].value.equalsIgnoringAsciiCase("default"))
                return false;
        }
    }
    return matchesCustomSyntax(syntax, text, arena);
}

}
