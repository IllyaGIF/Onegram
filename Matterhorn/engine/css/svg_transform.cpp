#include "css/svg_transform.h"
#include "css/tokenizer.h"

namespace mh::css {

bool parseSvgTransform(StringView input, PlaneTransform& transform)
{
    Arena arena(Pool::Style);
    TokenList tokens;
    tokenize(input, arena, tokens);
    usize index = 0;
    auto whitespace = [&] {
        const usize start = index;
        while (tokens[index].is(TokenType::Whitespace))
            ++index;
        return index != start;
    };
    auto separator = [&] {
        const bool space = whitespace();
        if (!tokens[index].is(TokenType::Comma))
            return space;
        ++index;
        whitespace();
        return true;
    };
    PlaneTransform matrix;
    whitespace();
    while (!tokens[index].is(TokenType::EndOfFile)) {
        const auto type = tokens[index].value;
        if (!tokens[index++].is(TokenType::Function))
            return false;
        whitespace();
        float values[6];
        usize count = 0;
        do {
            const auto& token = tokens[index];
            if (count == 6 || !token.is(TokenType::Number) || !isfinite(token.number) || fabs(token.number) > 3.402823466e38)
                return false;
            values[count++] = static_cast<float>(token.number);
            ++index;
            const bool space = whitespace();
            if (tokens[index].is(TokenType::RightParen))
                break;
            if (!space && !tokens[index].is(TokenType::Comma))
                return false;
            if (tokens[index].is(TokenType::Comma)) {
                ++index;
                whitespace();
            }
        } while (true);
        ++index;
        constexpr double radians = 0.017453292519943295;
        PlaneTransform operation;
        const float x = values[0];
        if (type == "matrix" && count == 6)
            operation = { values[0], values[1], values[2], values[3], values[4], values[5] };
        else if (type == "translate" && count <= 2)
            operation = PlaneTransform::translation(x, count == 2 ? values[1] : 0);
        else if (type == "scale" && count <= 2)
            operation = { x, 0, 0, count == 2 ? values[1] : x };
        else if (type == "rotate" && (count == 1 || count == 3)) {
            const float cosine = static_cast<float>(cos(x * radians)), sine = static_cast<float>(sin(x * radians));
            operation = { fabsf(cosine) < 1e-7f ? 0 : cosine, fabsf(sine) < 1e-7f ? 0 : sine,
                fabsf(sine) < 1e-7f ? 0 : -sine, fabsf(cosine) < 1e-7f ? 0 : cosine };
            if (count == 3)
                operation = PlaneTransform::translation(values[1], values[2]) * operation
                    * PlaneTransform::translation(-values[1], -values[2]);
        } else if (type == "skewX" && count == 1)
            operation.c = static_cast<float>(tan(x * radians));
        else if (type == "skewY" && count == 1)
            operation.b = static_cast<float>(tan(x * radians));
        else
            return false;
        matrix = matrix * operation;
        if (!(isfinite(matrix.a) && isfinite(matrix.b) && isfinite(matrix.c) && isfinite(matrix.d) && isfinite(matrix.e) && isfinite(matrix.f)))
            return false;
        const bool space = whitespace();
        if (tokens[index].is(TokenType::EndOfFile))
            break;
        if ((!space && !tokens[index].is(TokenType::Comma)) ||
            (tokens[index].is(TokenType::Comma) && (!separator() || tokens[index].is(TokenType::EndOfFile))))
            return false;
    }
    transform = matrix;
    return true;
}

}
