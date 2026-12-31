#include "style/computed_value.h"

#include "css/color.h"
#include "css/shorthand_serializer.h"

#include <math.h>
#include <stdio.h>

namespace mh::style {

namespace {

void appendText(Vector<char>& output, StringView text)
{
    output.append(text.data(), text.length());
}

void appendColor(Vector<char>& output, u32 rgba)
{
    char buffer[48];
    u32 alpha = rgba & 0xff;
    int length;
    if (alpha == 255) {
        length = snprintf(buffer, sizeof(buffer), "rgb(%u, %u, %u)", rgba >> 24, (rgba >> 16) & 0xff, (rgba >> 8) & 0xff);
    } else {
        length = snprintf(buffer, sizeof(buffer), "rgba(%u, %u, %u, ", rgba >> 24, (rgba >> 16) & 0xff, (rgba >> 8) & 0xff);
        output.append(buffer, static_cast<usize>(length));
        const u32 percent = (alpha * 100 + 127) / 255;
        const bool exact = (percent * 255 + 50) / 100 == alpha;
        appendCssNumber(output, exact ? percent / 100.0 : static_cast<double>((alpha * 1000 + 127) / 255) / 1000.0);
        output.push(')');
        return;
    }
    output.append(buffer, static_cast<usize>(length));
}

enum class Form : u8 { Computed, Written };

void appendValue(const css::Value& value, Vector<char>& output, Form form);
void appendCalcNode(Vector<char>& output, const css::CalcNode* node, bool nested, Form form);

void appendLength(Vector<char>& output, const Length& length)
{
    switch (length.type()) {
    case LengthType::Fixed:
        appendCssNumber(output, length.value());
        appendText(output, "px");
        return;
    case LengthType::Percent:
        appendCssNumber(output, length.percentValue());
        output.push('%');
        return;
    case LengthType::Calc:
        appendText(output, "calc(");
        appendCssNumber(output, length.percentValue());
        appendText(output, length.value() < 0 ? "% - " : "% + ");
        appendCssNumber(output, length.value() < 0 ? -length.value() : length.value());
        appendText(output, "px)");
        return;
    case LengthType::Expression:
        if (const CalcExpression* expression = length.expressionValue()) {
            appendText(output, "calc(");
            appendCalcNode(output, expression->root, false, Form::Computed);
            output.push(')');
        }
        return;
    case LengthType::Number:
        appendCssNumber(output, length.value());
        return;
    case LengthType::Keyword:
        appendText(output, css::keywordName(length.keywordValue()));
        return;
    }
}

void appendCalcNode(Vector<char>& output, const css::CalcNode* node, bool nested, Form form)
{
    switch (node->op) {
    case css::CalcOp::Leaf:
        appendValue(node->leaf, output, form);
        return;
    case css::CalcOp::Sum:
        if (nested)
            output.push('(');
        for (u16 index = 0; index < node->childCount; ++index) {
            const css::CalcNode* child = node->children[index];
            if (index) {
                bool subtracted = child->op == css::CalcOp::Negate && child->childCount == 1;
                if (subtracted)
                    child = child->children[0];
                if (child->op == css::CalcOp::Leaf && child->leaf.kind == css::ValueKind::Dimension && child->leaf.number < 0) {
                    css::Value opposite = child->leaf;
                    opposite.number = -opposite.number;
                    appendText(output, subtracted ? StringView(" + ") : StringView(" - "));
                    appendValue(opposite, output, form);
                    continue;
                }
                appendText(output, subtracted ? StringView(" - ") : StringView(" + "));
            }
            appendCalcNode(output, child, true, form);
        }
        if (nested)
            output.push(')');
        return;
    case css::CalcOp::Product:
        for (u16 index = 0; index < node->childCount; ++index) {
            const css::CalcNode* child = node->children[index];
            if (index) {
                if (child->op == css::CalcOp::Invert && child->childCount == 1) {
                    appendText(output, " / ");
                    appendCalcNode(output, child->children[0], true, form);
                    continue;
                }
                appendText(output, " * ");
            }
            appendCalcNode(output, child, true, form);
        }
        return;
    case css::CalcOp::Negate:
        appendText(output, "-1 * ");
        appendCalcNode(output, node->children[0], true, form);
        return;
    case css::CalcOp::Invert:
        appendText(output, "1 / ");
        appendCalcNode(output, node->children[0], true, form);
        return;
    case css::CalcOp::Radians:
        appendCalcNode(output, node->children[0], nested, form);
        return;
    default:
        break;
    }
    appendText(output, StringView::fromCString(css::calcFunction(node->op).name));
    output.push('(');
    for (u16 index = 0; index < node->childCount; ++index) {
        if (index)
            appendText(output, ", ");
        appendCalcNode(output, node->children[index], false, form);
    }
    output.push(')');
}

void appendIdentifier(Vector<char>& output, StringView text)
{
    for (usize index = 0; index < text.length(); ++index) {
        const char c = text[index];
        const bool digit = c >= '0' && c <= '9';
        const bool leading = index == 0 || (index == 1 && text[0] == '-');
        if ((digit && leading) || (c > 0 && c < ' ') || c == 0x7f) {
            char buffer[8];
            const int length = snprintf(buffer, sizeof(buffer), "\\%x ", static_cast<unsigned>(c));
            output.append(buffer, static_cast<usize>(length));
            continue;
        }
        const bool plain = digit || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c & 0x80) || c == '_' || (c == '-' && text.length() > 1);
        if (!plain)
            output.push('\\');
        output.push(c);
    }
}

void appendString(Vector<char>& output, StringView text)
{
    output.push('"');
    for (char c : text) {
        if (c == '"' || c == '\\')
            output.push('\\');
        if (c == '\n') {
            appendText(output, "\\a ");
            continue;
        }
        output.push(c);
    }
    output.push('"');
}

void appendGradient(Vector<char>& output, const css::Gradient& gradient, Form form)
{
    if (gradient.repeating)
        appendText(output, "repeating-");
    switch (gradient.kind) {
    case css::GradientKind::Linear:
        appendText(output, "linear-gradient(");
        break;
    case css::GradientKind::Radial:
        appendText(output, "radial-gradient(");
        break;
    case css::GradientKind::Conic:
        appendText(output, "conic-gradient(");
        break;
    }
    const auto isPosition = [](const css::Value& value, float number, css::Unit unit) {
        return value.isEmpty() || (value.kind == css::ValueKind::Dimension && value.number == number && value.unit == unit);
    };
    const usize start = output.size();
    if (gradient.kind == css::GradientKind::Linear) {
        if (gradient.side && gradient.side != css::kSideBottom) {
            appendText(output, "to");
            if (gradient.side & css::kSideTop)
                appendText(output, " top");
            if (gradient.side & css::kSideBottom)
                appendText(output, " bottom");
            if (gradient.side & css::kSideLeft)
                appendText(output, " left");
            if (gradient.side & css::kSideRight)
                appendText(output, " right");
        } else if (!gradient.side && !isPosition(gradient.angle, 180, css::Unit::Deg)) {
            appendValue(gradient.angle, output, form);
        }
    } else if (gradient.kind == css::GradientKind::Radial) {
        static const char* const kExtents[] = { "farthest-corner", "farthest-side", "closest-corner", "closest-side" };
        if (gradient.shape == css::RadialShape::Circle)
            appendText(output, "circle");
        const auto appendPart = [&](auto&& append) {
            if (output.size() > start)
                output.push(' ');
            append();
        };
        if (gradient.extent != css::RadialExtent::Explicit) {
            if (gradient.extent != css::RadialExtent::FarthestCorner)
                appendPart([&] { appendText(output, StringView::fromCString(kExtents[static_cast<u32>(gradient.extent)])); });
        } else {
            for (const css::Value& size : gradient.size) {
                if (!size.isEmpty())
                    appendPart([&] { appendValue(size, output, form); });
            }
        }
    } else if (!isPosition(gradient.angle, 0, css::Unit::Deg)) {
        appendText(output, "from ");
        appendValue(gradient.angle, output, form);
    }
    if (gradient.kind != css::GradientKind::Linear && (!isPosition(gradient.centerX, 50, css::Unit::Percent) || !isPosition(gradient.centerY, 50, css::Unit::Percent))) {
        appendText(output, output.size() > start ? StringView(" at ") : StringView("at "));
        appendValue(gradient.centerX, output, form);
        output.push(' ');
        appendValue(gradient.centerY, output, form);
    }
    const bool prefix = output.size() > start;
    for (u32 index = 0; index < gradient.stopCount; ++index) {
        const css::GradientStop& stop = gradient.stops[index];
        if (prefix || index)
            appendText(output, ", ");
        if (!stop.color.isEmpty())
            appendValue(stop.color, output, form);
        if (!stop.position.isEmpty()) {
            if (!stop.color.isEmpty())
                output.push(' ');
            appendValue(stop.position, output, form);
        }
    }
    output.push(')');
}

void appendWords(Vector<char>& output, const css::Value* values, u32 count, Form form)
{
    bool first = true;
    for (u32 index = 0; index < count; ++index) {
        if (values[index].isEmpty())
            continue;
        if (!first)
            output.push(' ');
        first = false;
        appendValue(values[index], output, form);
    }
}

void appendShadow(Vector<char>& output, const css::Value& shadow, const u32* currentColor, Form form)
{
    const u32 lengths = shadow.count == 6 ? 4 : 3;
    const css::Value& color = shadow.items()[lengths];
    if (form == Form::Written) {
        const css::Value& spread = shadow.items()[3];
        appendValue(color, output, form);
        if (!color.isEmpty())
            output.push(' ');
        appendWords(output, shadow.items(), lengths == 4 && spread.kind == css::ValueKind::Dimension && !spread.number ? 3 : lengths, form);
        if (shadow.count == 6 && !shadow.items()[5].isEmpty()) {
            output.push(' ');
            appendValue(shadow.items()[5], output, form);
        }
        return;
    }
    if (color.kind == css::ValueKind::Color)
        appendColor(output, color.rgba());
    else if (currentColor)
        appendColor(output, *currentColor);
    else
        appendText(output, "currentcolor");
    output.push(' ');
    appendWords(output, shadow.items(), lengths, form);
    if (shadow.count == 6 && !shadow.items()[5].isEmpty()) {
        output.push(' ');
        appendValue(shadow.items()[5], output, form);
    }
}

bool sameValue(const css::Value& first, const css::Value& second)
{
    return first.kind == second.kind && first.unit == second.unit && first.number == second.number
        && first.detail == second.detail && first.pointer == second.pointer;
}

void appendOffsets(Vector<char>& output, const css::Value* sides, Form form)
{
    const u32 count = !sameValue(sides[1], sides[3]) ? 4 : !sameValue(sides[0], sides[2]) ? 3 : !sameValue(sides[0], sides[1]) ? 2 : 1;
    appendWords(output, sides, count, form);
}

void appendRadii(Vector<char>& output, const css::Value& radii, Form form)
{
    if (radii.isEmpty())
        return;
    appendText(output, " round ");
    if (radii.kind != css::ValueKind::List || radii.count != 2 || radii.separator() != css::ListSeparator::Slash) {
        appendValue(radii, output, form);
        return;
    }
    Vector<char> horizontal, vertical;
    const auto append = [form](Vector<char>& target, const css::Value& value) {
        if (value.kind == css::ValueKind::List && value.count == 4)
            appendOffsets(target, value.items(), form);
        else
            appendValue(value, target, form);
    };
    append(horizontal, radii.items()[0]);
    append(vertical, radii.items()[1]);
    output.append(horizontal.data(), horizontal.size());
    if (StringView(horizontal.data(), horizontal.size()) != StringView(vertical.data(), vertical.size())) {
        appendText(output, " / ");
        output.append(vertical.data(), vertical.size());
    }
}

void appendCenter(Vector<char>& output, const css::Value* center, bool separated, Form form)
{
    const auto isMiddle = [](const css::Value& value) { return value.kind == css::ValueKind::Dimension && value.unit == css::Unit::Percent && value.number == 50; };
    if (isMiddle(center[0]) && isMiddle(center[1]))
        return;
    appendText(output, separated ? StringView(" at ") : StringView("at "));
    appendWords(output, center, 2, form);
}

bool appendShapeArguments(Vector<char>& output, const css::Value& function, Form form)
{
    const css::Value* items = function.items();
    switch (function.functionName()) {
    case Keyword::Inset:
        appendOffsets(output, items, form);
        appendRadii(output, items[4], form);
        return true;
    case Keyword::Rect:
        if (function.count == 4)
            return false;
        [[fallthrough]];
    case Keyword::Xywh:
        appendWords(output, items, 4, form);
        appendRadii(output, items[4], form);
        return true;
    case Keyword::Circle:
    case Keyword::Ellipse: {
        const u32 radii = function.count - 2;
        bool initial = true;
        for (u32 index = 0; index < radii; ++index)
            initial = initial && items[index].isKeyword(Keyword::ClosestSide);
        if (!initial)
            appendWords(output, items, radii, form);
        appendCenter(output, items + radii, !initial, form);
        return true;
    }
    case Keyword::Polygon: {
        const bool evenOdd = items[0].isKeyword(Keyword::Evenodd);
        if (evenOdd)
            appendValue(items[0], output, form);
        if (!items[1].isEmpty()) {
            appendText(output, evenOdd ? StringView(" round ") : StringView("round "));
            appendValue(items[1], output, form);
        }
        for (u32 index = 2; index + 1 < function.count; index += 2) {
            if (index > 2 || evenOdd || !items[1].isEmpty())
                appendText(output, ", ");
            appendWords(output, items + index, 2, form);
        }
        return true;
    }
    case Keyword::Path:
        if (items[0].isKeyword(Keyword::Evenodd))
            appendText(output, "evenodd, ");
        appendValue(items[1], output, form);
        return true;
    case Keyword::Steps:
        appendValue(items[0], output, form);
        if (function.count > 1 && !items[1].isKeyword(Keyword::JumpEnd)) {
            appendText(output, ", ");
            if (items[1].isKeyword(Keyword::JumpStart))
                appendText(output, "start");
            else
                appendValue(items[1], output, form);
        }
        return true;
    case Keyword::Repeat:
        appendValue(items[0], output, form);
        appendText(output, ", ");
        appendWords(output, items + 1, function.count - 1, form);
        return true;
    case Keyword::Symbols:
        if (items[0].isKeyword(Keyword::Symbolic))
            appendWords(output, items + 1, function.count - 1, form);
        else
            appendWords(output, items, function.count, form);
        return true;
    case Keyword::Ray:
        appendValue(items[0], output, form);
        for (u32 index = 1; index < 3; ++index) {
            if (items[index].isEmpty() || items[index].isKeyword(Keyword::ClosestSide))
                continue;
            output.push(' ');
            appendValue(items[index], output, form);
        }
        if (!items[3].isEmpty()) {
            appendText(output, " at ");
            appendWords(output, items + 3, 2, form);
        }
        return true;
    case Keyword::Anchor:
    case Keyword::AnchorSize:
        appendWords(output, items, 2, form);
        if (function.count > 2) {
            if (!items[0].isEmpty() || !items[1].isEmpty())
                appendText(output, ", ");
            appendValue(items[2], output, form);
        }
        return true;
    default:
        return false;
    }
}

bool isPlainFamily(StringView name)
{
    if (name.isEmpty() || (name[0] >= '0' && name[0] <= '9') || (name[0] == '-' && (name.length() == 1 || (name[1] >= '0' && name[1] <= '9'))))
        return false;
    for (char c : name) {
        const bool word = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '-' || c == '_' || (c & 0x80);
        if (!word)
            return false;
    }
    switch (css::lookupKeyword(name)) {
    case Keyword::Serif:
    case Keyword::SansSerif:
    case Keyword::Monospace:
    case Keyword::Cursive:
    case Keyword::Fantasy:
    case Keyword::SystemUi:
    case Keyword::UiSerif:
    case Keyword::UiSansSerif:
    case Keyword::UiMonospace:
    case Keyword::UiRounded:
    case Keyword::Emoji:
    case Keyword::Math:
    case Keyword::Fangsong:
    case Keyword::WebkitBody:
    case Keyword::Initial:
    case Keyword::Inherit:
    case Keyword::Unset:
    case Keyword::Revert:
    case Keyword::RevertLayer:
    case Keyword::Default:
        return false;
    default:
        return true;
    }
}

void appendPropertyItem(Vector<char>& output, css::PropertyId property, const css::Value& value, const ComputedStyle* style)
{
    const Form form = style ? Form::Computed : Form::Written;
    using css::PropertyId;
    const bool pair = value.kind == css::ValueKind::List && value.count == 2;
    switch (property) {
    case PropertyId::BackgroundRepeat:
    case PropertyId::MaskRepeat:
        if (pair) {
            const css::Value& x = value.items()[0];
            const css::Value& y = value.items()[1];
            if (x.isKeyword(Keyword::Repeat) && y.isKeyword(Keyword::NoRepeat))
                appendText(output, "repeat-x");
            else if (x.isKeyword(Keyword::NoRepeat) && y.isKeyword(Keyword::Repeat))
                appendText(output, "repeat-y");
            else
                appendWords(output, value.items(), sameValue(x, y) ? 1 : 2, form);
            return;
        }
        break;
    case PropertyId::BackgroundSize:
    case PropertyId::MaskSize:
        if (pair && value.items()[0].isKeyword(Keyword::Auto) && value.items()[1].isKeyword(Keyword::Auto)) {
            appendValue(value.items()[0], output, form);
            return;
        }
        break;
    case PropertyId::BoxShadow:
    case PropertyId::TextShadow:
        if (value.kind == css::ValueKind::List && value.count >= 4) {
            const u32 color = style ? style->color() : 0;
            appendShadow(output, value, &color, form);
            return;
        }
        break;
    case PropertyId::FontFamily:
        if (value.kind == css::ValueKind::String && isPlainFamily(value.text())) {
            appendText(output, value.text());
            return;
        }
        break;
    case PropertyId::FontFeatureSettings:
        if (pair && value.items()[1].kind == css::ValueKind::Integer && value.items()[1].integer == 1) {
            appendValue(value.items()[0], output, form);
            return;
        }
        break;
    case PropertyId::TransitionProperty:
    case PropertyId::WillChange:
        if (value.kind == css::ValueKind::Integer) {
            appendText(output, css::propertyName(static_cast<PropertyId>(value.integer)));
            return;
        }
        break;
    case PropertyId::TransitionTimingFunction:
    case PropertyId::AnimationTimingFunction:
        if (style && (value.isKeyword(Keyword::StepStart) || value.isKeyword(Keyword::StepEnd))) {
            appendText(output, value.isKeyword(Keyword::StepStart) ? StringView("steps(1, start)") : StringView("steps(1)"));
            return;
        }
        break;
    default:
        break;
    }
    appendValue(value, output, form);
}

void appendPropertyTree(Vector<char>& output, css::PropertyId property, const css::Value& value, const ComputedStyle* style)
{
    const Form form = style ? Form::Computed : Form::Written;
    using css::PropertyId;
    if (value.kind == css::ValueKind::List && value.separator() == css::ListSeparator::Comma) {
        for (u32 index = 0; index < value.count; ++index) {
            if (index)
                appendText(output, ", ");
            appendPropertyItem(output, property, value.items()[index], style);
        }
        return;
    }
    const css::Value* items = value.kind == css::ValueKind::List ? value.items() : nullptr;
    const bool pair = items && value.count == 2;
    switch (property) {
    case PropertyId::TextEmphasisStyle:
        if (pair) {
            if (items[0].isKeyword(Keyword::Open))
                appendText(output, "open ");
            if (items[1].isEmpty() && !style)
                appendText(output, items[0].isKeyword(Keyword::Open) ? StringView() : StringView("filled"));
            else if (items[1].isEmpty())
                appendText(output, style->text().writingMode == Keyword::HorizontalTb ? StringView("dot") : StringView("sesame"));
            else
                appendValue(items[1], output, form);
            return;
        }
        break;
    case PropertyId::TextEmphasisPosition:
        if (pair && items[1].isKeyword(Keyword::Right)) {
            appendValue(items[0], output, form);
            return;
        }
        break;
    case PropertyId::Display:
        if (pair && items[0].isKeyword(Keyword::InlineListItem)) {
            appendText(output, "inline ");
            appendValue(items[1], output, form);
            appendText(output, " list-item");
            return;
        }
        break;
    case PropertyId::GridAutoFlow:
        if (pair && items[0].isKeyword(Keyword::Row)) {
            appendValue(items[1], output, form);
            return;
        }
        break;
    case PropertyId::ScrollSnapType:
        if (pair && items[1].isKeyword(Keyword::Proximity)) {
            appendValue(items[0], output, form);
            return;
        }
        break;
    case PropertyId::OverflowClipMargin:
        if (pair && items[0].isKeyword(Keyword::PaddingBox)) {
            appendValue(items[1], output, form);
            return;
        }
        break;
    case PropertyId::JustifyItems:
        if (style && value.isKeyword(Keyword::Legacy)) {
            appendText(output, "normal");
            return;
        }
        break;
    case PropertyId::OffsetRotate:
        if (style && (value.isKeyword(Keyword::Auto) || value.isKeyword(Keyword::Reverse))) {
            appendText(output, value.isKeyword(Keyword::Auto) ? StringView("auto 0deg") : StringView("auto 180deg"));
            return;
        }
        break;
    case PropertyId::Rotate:
        if (items && value.count == 4) {
            float axis[3];
            for (u32 index = 0; index < 3; ++index)
                axis[index] = items[index].kind == css::ValueKind::Integer ? static_cast<float>(items[index].integer) : items[index].number;
            const bool x = axis[0] == 1 && !axis[1] && !axis[2], y = !axis[0] && axis[1] == 1 && !axis[2], z = !axis[0] && !axis[1] && axis[2] == 1;
            if (x || y)
                appendText(output, x ? StringView("x ") : StringView("y "));
            if (x || y || z) {
                appendValue(items[3], output, form);
                return;
            }
        }
        break;
    case PropertyId::TransformOrigin:
        if (items && value.count == 3 && items[2].kind == css::ValueKind::Dimension && !items[2].number) {
            appendWords(output, items, 2, form);
            return;
        }
        break;
    case PropertyId::StrokeDasharray:
        if (items) {
            for (u32 index = 0; index < value.count; ++index) {
                if (index)
                    appendText(output, ", ");
                appendValue(items[index], output, form);
            }
            return;
        }
        break;
    default:
        break;
    }
    appendPropertyItem(output, property, value, style);
}

}

void appendCssNumber(Vector<char>& output, double value)
{
    double magnitude = value < 0 ? -value : value;
    if (magnitude < 1e6 && magnitude == static_cast<u32>(magnitude)) {
        char digits[8];
        usize start = sizeof(digits);
        u32 rest = static_cast<u32>(magnitude);
        do {
            digits[--start] = static_cast<char>('0' + rest % 10);
            rest /= 10;
        } while (rest);
        if (value < 0)
            digits[--start] = '-';
        output.append(digits + start, sizeof(digits) - start);
        return;
    }
    char buffer[48];
    int length = magnitude >= 1e6 ? snprintf(buffer, sizeof(buffer), "%.0f", value) : snprintf(buffer, sizeof(buffer), "%.6g", value);
    if (length <= 0)
        return;
    if (length == 2 && buffer[0] == '-' && buffer[1] == '0') {
        output.push('0');
        return;
    }
    output.append(buffer, static_cast<usize>(length));
}

namespace {

void appendValue(const css::Value& value, Vector<char>& output, Form form)
{
    switch (value.kind) {
    case css::ValueKind::Empty:
        return;
    case css::ValueKind::Keyword:
        appendText(output, value.isKeyword(Keyword::InlineListItem) ? StringView("inline list-item") : css::keywordName(value.keywordValue()));
        return;
    case css::ValueKind::Number:
        appendCssNumber(output, value.number);
        return;
    case css::ValueKind::Integer: {
        char buffer[16];
        int length = snprintf(buffer, sizeof(buffer), "%d", value.integer);
        output.append(buffer, static_cast<usize>(length));
        return;
    }
    case css::ValueKind::Dimension:
        if (value.unit == css::Unit::Ms && (form == Form::Computed || value.detail)) {
            appendCssNumber(output, static_cast<double>(value.number) / 1000);
            output.push('s');
            return;
        }
        appendCssNumber(output, value.number);
        appendText(output, css::unitName(value.unit));
        return;
    case css::ValueKind::Color:
        if (form == Form::Written && value.colorForm() == css::ColorForm::Deferred) {
            appendText(output, value.text());
            return;
        }
        if (const StringView name = css::writtenColorName(value); form == Form::Written && !name.isEmpty()) {
            appendText(output, name);
            return;
        }
        appendColor(output, value.rgba());
        return;
    case css::ValueKind::String:
        appendString(output, value.text());
        return;
    case css::ValueKind::Url:
        appendText(output, "url(");
        appendString(output, value.text());
        output.push(')');
        return;
    case css::ValueKind::CustomIdent:
        appendIdentifier(output, value.text());
        return;
    case css::ValueKind::Unparsed:
        appendText(output, value.text());
        return;
    case css::ValueKind::Calc: {
        const css::CalcValue* calc = static_cast<const css::CalcValue*>(value.pointer);
        appendText(output, "calc(");
        appendCalcNode(output, calc->root, false, form);
        output.push(')');
        return;
    }
    case css::ValueKind::List: {
        StringView separator = " ";
        switch (value.separator()) {
        case css::ListSeparator::Comma:
            separator = ", ";
            break;
        case css::ListSeparator::Slash:
            separator = " / ";
            break;
        default:
            break;
        }
        if (value.separator() == css::ListSeparator::Bracket)
            output.push('[');
        for (u32 index = 0, written = 0; index < value.count; ++index) {
            if (value.items()[index].isEmpty())
                continue;
            if (written++)
                appendText(output, separator);
            appendValue(value.items()[index], output, form);
        }
        if (value.separator() == css::ListSeparator::Bracket)
            output.push(']');
        return;
    }
    case css::ValueKind::Function:
        if (value.functionName() == Keyword::PositionArea) {
            appendWords(output, value.items(), value.count, form);
            return;
        }
        appendText(output, css::keywordName(value.functionName()));
        output.push('(');
        if (value.functionName() == Keyword::DropShadow && value.count == 1 && value.items()[0].kind == css::ValueKind::List) {
            appendShadow(output, value.items()[0], nullptr, form);
            output.push(')');
            return;
        }
        if (appendShapeArguments(output, value, form)) {
            output.push(')');
            return;
        }
        for (u32 index = 0; index < value.count; ++index) {
            if (index)
                appendText(output, ", ");
            appendValue(value.items()[index], output, form);
        }
        output.push(')');
        return;
    case css::ValueKind::Gradient:
        appendGradient(output, *static_cast<const css::Gradient*>(value.pointer), form);
        return;
    case css::ValueKind::ImageSet: {
        const css::ImageSet* set = static_cast<const css::ImageSet*>(value.pointer);
        appendText(output, "image-set(");
        for (u32 index = 0; index < set->count; ++index) {
            if (index)
                appendText(output, ", ");
            appendValue(set->options[index].image, output, form);
            output.push(' ');
            appendCssNumber(output, set->options[index].resolution);
            appendText(output, "dppx");
        }
        output.push(')');
        return;
    }
    }
}

}

void serializeCssValue(const css::Value& value, Vector<char>& output) { appendValue(value, output, Form::Computed); }

void serializeWrittenValue(css::PropertyId property, const css::Value& value, Vector<char>& output) { appendPropertyTree(output, property, value, nullptr); }

namespace {

bool serializeComputedShorthand(const ComputedStyle& style, css::PropertyId property, Vector<char>& output)
{
    constexpr u32 kMaximumLonghands = 19;
    const css::ShorthandInfo& info = css::shorthandInfo(property);
    MH_DCHECK(info.longhandCount <= kMaximumLonghands);
    Vector<char> text;
    usize ends[kMaximumLonghands];
    for (u32 index = 0; index < info.longhandCount; ++index) {
        css::PropertyId longhand = css::kShorthandLonghands[info.longhandOffset + index];
        if (css::propertyInfo(longhand).logical())
            longhand = physicalProperty(longhand, style.text().writingMode, style.text().direction);
        const Length& lineHeight = style.text().lineHeight;
        if (longhand == css::PropertyId::LineHeight && lineHeight.isNumber()) {
            appendCssNumber(text, lineHeight.value() * style.fontSize());
            appendText(text, "px");
        } else if (!serializeComputedValue(style, longhand, text)) {
            return false;
        }
        ends[index] = text.size();
    }
    StringView values[kMaximumLonghands];
    for (u32 index = 0; index < info.longhandCount; ++index) {
        const usize start = index ? ends[index - 1] : 0;
        values[index] = StringView(text.data() + start, ends[index] - start);
    }
    Vector<char> color;
    appendColor(color, style.color());
    return css::serializeShorthand(property, values, StringView(color.data(), color.size()), output);
}

}

static bool isOpacity(css::PropertyId property)
{
    switch (property) {
    case css::PropertyId::Opacity:
    case css::PropertyId::FillOpacity:
    case css::PropertyId::StrokeOpacity:
    case css::PropertyId::StopOpacity:
    case css::PropertyId::FloodOpacity:
        return true;
    default:
        return false;
    }
}

bool serializeComputedValue(const ComputedStyle& style, css::PropertyId property, Vector<char>& output)
{
    if (css::isShorthand(property))
        return serializeComputedShorthand(style, property, output);
    const PropertyStorage& storage = kPropertyStorage[static_cast<u32>(property)];
    if (storage.group == StyleGroup::None)
        return false;
    const void* field = static_cast<const u8*>(style.groups[static_cast<u32>(storage.group)]) + storage.offset;
    switch (storage.kind) {
    case StorageKind::Keyword:
        appendText(output, css::keywordName(*static_cast<const Keyword*>(field)));
        return true;
    case StorageKind::Length:
        if (property == css::PropertyId::WordSpacing && static_cast<const Length*>(field)->isKeyword())
            appendText(output, "0px");
        else
            appendLength(output, *static_cast<const Length*>(field));
        return true;
    case StorageKind::LengthPair: {
        const LengthPair& pair = *static_cast<const LengthPair*>(field);
        appendLength(output, pair.first);
        if (pair.second != pair.first) {
            output.push(' ');
            appendLength(output, pair.second);
        }
        return true;
    }
    case StorageKind::Color: {
        const StyleColor& color = *static_cast<const StyleColor*>(field);
        if (property == css::PropertyId::AccentColor && color == StyleColor::automatic()) {
            appendText(output, "auto");
            return true;
        }
        appendColor(output, color.resolve(style.color()));
        return true;
    }
    case StorageKind::Number:
    case StorageKind::Float:
        appendCssNumber(output, isOpacity(property) ? fminf(1, fmaxf(0, *static_cast<const float*>(field))) : *static_cast<const float*>(field));
        if (property == css::PropertyId::FontSize)
            appendText(output, "px");
        else if (property == css::PropertyId::FontStretch)
            output.push('%');
        return true;
    case StorageKind::Integer: {
        if (*static_cast<const i32*>(field) == kIntegerAuto) {
            appendText(output, StringView::fromCString(css::propertyInfo(property).initial));
            return true;
        }
        char buffer[16];
        int length = snprintf(buffer, sizeof(buffer), "%d", *static_cast<const i32*>(field));
        output.append(buffer, static_cast<usize>(length));
        return true;
    }
    case StorageKind::Tree: {
        const TreeRef& tree = *static_cast<const TreeRef*>(field);
        if (const css::Value* root = tree.get())
            appendPropertyTree(output, property, *root, &style);
        else if (property == css::PropertyId::JustifyItems || property == css::PropertyId::OffsetRotate)
            appendText(output, property == css::PropertyId::JustifyItems ? StringView("normal") : StringView("auto 0deg"));
        else
            appendText(output, StringView::fromCString(css::propertyInfo(property).initial));
        return true;
    }
    }
    return false;
}

}
