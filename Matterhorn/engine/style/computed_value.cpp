#include "style/computed_value.h"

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
        double rounded = static_cast<double>(static_cast<int>(alpha * 1000.0 / 255.0 + 0.5)) / 1000.0;
        appendCssNumber(output, rounded);
        output.push(')');
        return;
    }
    output.append(buffer, static_cast<usize>(length));
}

void appendCalcNode(Vector<char>& output, const css::CalcNode* node, bool nested);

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
            appendCalcNode(output, expression->root, false);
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

void appendCalcChildren(Vector<char>& output, const css::CalcNode* node, StringView separator)
{
    for (u16 index = 0; index < node->childCount; ++index) {
        if (index)
            appendText(output, separator);
        appendCalcNode(output, node->children[index], true);
    }
}

void appendCalcNode(Vector<char>& output, const css::CalcNode* node, bool nested)
{
    switch (node->op) {
    case css::CalcOp::Leaf:
        serializeCssValue(node->leaf, output);
        return;
    case css::CalcOp::Sum:
        if (nested)
            output.push('(');
        for (u16 index = 0; index < node->childCount; ++index) {
            const css::CalcNode* child = node->children[index];
            if (index) {
                if (child->op == css::CalcOp::Negate && child->childCount == 1) {
                    appendText(output, " - ");
                    appendCalcNode(output, child->children[0], true);
                    continue;
                }
                appendText(output, " + ");
            }
            appendCalcNode(output, child, true);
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
                    appendCalcNode(output, child->children[0], true);
                    continue;
                }
                appendText(output, " * ");
            }
            appendCalcNode(output, child, true);
        }
        return;
    case css::CalcOp::Negate:
        appendText(output, "-1 * ");
        appendCalcChildren(output, node, ", ");
        return;
    case css::CalcOp::Invert:
        appendText(output, "1 / ");
        appendCalcChildren(output, node, ", ");
        return;
    default:
        break;
    }
    static const char* const kNames[] = { "", "", "", "", "", "min", "max", "clamp", "round", "mod", "rem", "abs", "sign" };
    appendText(output, StringView::fromCString(kNames[static_cast<u32>(node->op)]));
    output.push('(');
    appendCalcChildren(output, node, ", ");
    output.push(')');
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

void appendGradient(Vector<char>& output, const css::Gradient& gradient)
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
    bool prefix = false;
    if (gradient.kind == css::GradientKind::Linear) {
        if (gradient.side) {
            appendText(output, "to");
            if (gradient.side & css::kSideTop)
                appendText(output, " top");
            if (gradient.side & css::kSideBottom)
                appendText(output, " bottom");
            if (gradient.side & css::kSideLeft)
                appendText(output, " left");
            if (gradient.side & css::kSideRight)
                appendText(output, " right");
            prefix = true;
        } else if (!gradient.angle.isEmpty()) {
            serializeCssValue(gradient.angle, output);
            prefix = true;
        }
    } else if (gradient.kind == css::GradientKind::Radial) {
        appendText(output, gradient.shape == css::RadialShape::Circle ? StringView("circle") : StringView("ellipse"));
        static const char* const kExtents[] = { " farthest-corner", " farthest-side", " closest-corner", " closest-side" };
        if (gradient.extent != css::RadialExtent::Explicit) {
            appendText(output, StringView::fromCString(kExtents[static_cast<u32>(gradient.extent)]));
        } else {
            for (const css::Value& size : gradient.size) {
                if (size.isEmpty())
                    continue;
                output.push(' ');
                serializeCssValue(size, output);
            }
        }
        prefix = true;
    } else if (!gradient.angle.isEmpty()) {
        appendText(output, "from ");
        serializeCssValue(gradient.angle, output);
        prefix = true;
    }
    if (gradient.kind != css::GradientKind::Linear && (!gradient.centerX.isEmpty() || !gradient.centerY.isEmpty())) {
        appendText(output, prefix ? StringView(" at ") : StringView("at "));
        serializeCssValue(gradient.centerX, output);
        output.push(' ');
        serializeCssValue(gradient.centerY, output);
        prefix = true;
    }
    for (u32 index = 0; index < gradient.stopCount; ++index) {
        const css::GradientStop& stop = gradient.stops[index];
        if (prefix || index)
            appendText(output, ", ");
        if (!stop.color.isEmpty())
            serializeCssValue(stop.color, output);
        if (!stop.position.isEmpty()) {
            if (!stop.color.isEmpty())
                output.push(' ');
            serializeCssValue(stop.position, output);
        }
    }
    output.push(')');
}

}

void appendCssNumber(Vector<char>& output, double value)
{
    char buffer[40];
    double magnitude = value < 0 ? -value : value;
    int length = magnitude >= 1e6 ? snprintf(buffer, sizeof(buffer), "%.0f", value) : snprintf(buffer, sizeof(buffer), "%.6g", value);
    if (length <= 0)
        return;
    if (length == 2 && buffer[0] == '-' && buffer[1] == '0') {
        output.push('0');
        return;
    }
    output.append(buffer, static_cast<usize>(length));
}

void serializeCssValue(const css::Value& value, Vector<char>& output)
{
    switch (value.kind) {
    case css::ValueKind::Empty:
        return;
    case css::ValueKind::Keyword:
        appendText(output, css::keywordName(value.keywordValue()));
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
        appendCssNumber(output, value.number);
        appendText(output, css::unitName(value.unit));
        return;
    case css::ValueKind::Color:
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
    case css::ValueKind::Unparsed:
        appendText(output, value.text());
        return;
    case css::ValueKind::Calc: {
        const css::CalcValue* calc = static_cast<const css::CalcValue*>(value.pointer);
        appendText(output, "calc(");
        appendCalcNode(output, calc->root, false);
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
        for (u32 index = 0; index < value.count; ++index) {
            if (index)
                appendText(output, separator);
            serializeCssValue(value.items()[index], output);
        }
        if (value.separator() == css::ListSeparator::Bracket)
            output.push(']');
        return;
    }
    case css::ValueKind::Function:
        appendText(output, css::keywordName(value.functionName()));
        output.push('(');
        for (u32 index = 0; index < value.count; ++index) {
            if (index)
                appendText(output, ", ");
            serializeCssValue(value.items()[index], output);
        }
        output.push(')');
        return;
    case css::ValueKind::Gradient:
        appendGradient(output, *static_cast<const css::Gradient*>(value.pointer));
        return;
    case css::ValueKind::ImageSet: {
        const css::ImageSet* set = static_cast<const css::ImageSet*>(value.pointer);
        appendText(output, "image-set(");
        for (u32 index = 0; index < set->count; ++index) {
            if (index)
                appendText(output, ", ");
            serializeCssValue(set->options[index].image, output);
            output.push(' ');
            appendCssNumber(output, set->options[index].resolution);
            output.push('x');
        }
        output.push(')');
        return;
    }
    }
}

bool serializeComputedValue(const ComputedStyle& style, css::PropertyId property, Vector<char>& output)
{
    if (css::isShorthand(property))
        return false;
    const PropertyStorage& storage = kPropertyStorage[static_cast<u32>(property)];
    if (storage.group == StyleGroup::None)
        return false;
    const void* field = static_cast<const u8*>(style.groups[static_cast<u32>(storage.group)]) + storage.offset;
    switch (storage.kind) {
    case StorageKind::Keyword:
        appendText(output, css::keywordName(*static_cast<const Keyword*>(field)));
        return true;
    case StorageKind::Length:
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
        appendColor(output, color.resolve(style.color()));
        return true;
    }
    case StorageKind::Number:
    case StorageKind::Float:
        appendCssNumber(output, *static_cast<const float*>(field));
        if (property == css::PropertyId::FontSize)
            appendText(output, "px");
        return true;
    case StorageKind::Integer: {
        char buffer[16];
        int length = snprintf(buffer, sizeof(buffer), "%d", *static_cast<const i32*>(field));
        output.append(buffer, static_cast<usize>(length));
        return true;
    }
    case StorageKind::Tree: {
        const TreeRef& tree = *static_cast<const TreeRef*>(field);
        if (const css::Value* root = tree.get())
            serializeCssValue(*root, output);
        else
            appendText(output, StringView::fromCString(css::propertyInfo(property).initial));
        return true;
    }
    }
    return false;
}

}
