#include "style/style_types.h"

#include "base/memory.h"

#include <math.h>
#include <string.h>

namespace mh::style {

namespace {

usize alignSize(usize size)
{
    return (size + 7) & ~static_cast<usize>(7);
}

class TreeLayout {
public:
    usize calcNode(const css::CalcNode* node)
    {
        usize size = alignSize(sizeof(css::CalcNode));
        if (node->op == css::CalcOp::Leaf)
            return size + value(node->leaf);
        size += alignSize(sizeof(css::CalcNode*) * node->childCount);
        for (u16 index = 0; index < node->childCount; ++index)
            size += calcNode(node->children[index]);
        return size;
    }

    usize value(const Value& value)
    {
        switch (value.kind) {
        case css::ValueKind::String:
        case css::ValueKind::Url:
        case css::ValueKind::CustomIdent:
        case css::ValueKind::Unparsed:
            return alignSize(value.count + 1);
        case css::ValueKind::Color:
            if (value.colorForm() == css::ColorForm::Extended)
                return alignSize(sizeof(css::ColorData));
            if (value.colorForm() == css::ColorForm::Deferred)
                return alignSize(value.count + 1);
            return 0;
        case css::ValueKind::List:
        case css::ValueKind::Function: {
            usize size = alignSize(sizeof(Value) * value.count);
            for (u32 index = 0; index < value.count; ++index)
                size += this->value(value.items()[index]);
            return size;
        }
        case css::ValueKind::Calc: {
            const css::CalcValue* calc = static_cast<const css::CalcValue*>(value.pointer);
            return alignSize(sizeof(css::CalcValue)) + calcNode(calc->root);
        }
        case css::ValueKind::Gradient: {
            const css::Gradient* gradient = static_cast<const css::Gradient*>(value.pointer);
            usize size = alignSize(sizeof(css::Gradient)) + alignSize(sizeof(css::GradientStop) * gradient->stopCount);
            for (u32 index = 0; index < gradient->stopCount; ++index)
                size += this->value(gradient->stops[index].color) + this->value(gradient->stops[index].position);
            size += this->value(gradient->angle) + this->value(gradient->centerX) + this->value(gradient->centerY) + this->value(gradient->size[0]) + this->value(gradient->size[1]);
            return size;
        }
        case css::ValueKind::ImageSet: {
            const css::ImageSet* set = static_cast<const css::ImageSet*>(value.pointer);
            usize size = alignSize(sizeof(css::ImageSet)) + alignSize(sizeof(css::ImageSetOption) * set->count);
            for (u32 index = 0; index < set->count; ++index)
                size += this->value(set->options[index].image) + alignSize(set->options[index].type.length() + 1);
            return size;
        }
        default:
            return 0;
        }
    }
};

class TreeWriter {
public:
    explicit TreeWriter(u8* cursor)
        : m_cursor(cursor)
    {
    }

    void* take(usize size)
    {
        void* result = m_cursor;
        m_cursor += alignSize(size);
        return result;
    }

    const char* text(const char* data, usize length)
    {
        char* storage = static_cast<char*>(take(length + 1));
        if (length)
            memcpy(storage, data, length);
        storage[length] = 0;
        return storage;
    }

    const css::CalcNode* calcNode(const css::CalcNode* node)
    {
        css::CalcNode* copy = static_cast<css::CalcNode*>(take(sizeof(css::CalcNode)));
        *copy = *node;
        if (node->op == css::CalcOp::Leaf) {
            copy->children = nullptr;
            copy->leaf = value(node->leaf);
            return copy;
        }
        const css::CalcNode** children = static_cast<const css::CalcNode**>(take(sizeof(css::CalcNode*) * node->childCount));
        for (u16 index = 0; index < node->childCount; ++index)
            children[index] = calcNode(node->children[index]);
        copy->children = children;
        return copy;
    }

    Value value(const Value& source)
    {
        Value result = source;
        switch (source.kind) {
        case css::ValueKind::String:
        case css::ValueKind::Url:
        case css::ValueKind::CustomIdent:
        case css::ValueKind::Unparsed:
            result.pointer = text(static_cast<const char*>(source.pointer), source.count);
            return result;
        case css::ValueKind::Color:
            if (source.colorForm() == css::ColorForm::Extended) {
                css::ColorData* data = static_cast<css::ColorData*>(take(sizeof(css::ColorData)));
                *data = *source.colorData();
                result.pointer = data;
            } else if (source.colorForm() == css::ColorForm::Deferred) {
                result.pointer = text(static_cast<const char*>(source.pointer), source.count);
            }
            return result;
        case css::ValueKind::List:
        case css::ValueKind::Function: {
            Value* items = static_cast<Value*>(take(sizeof(Value) * source.count));
            for (u32 index = 0; index < source.count; ++index)
                constructAt<Value>(items + index, value(source.items()[index]));
            result.pointer = source.count ? items : nullptr;
            return result;
        }
        case css::ValueKind::Calc: {
            const css::CalcValue* calc = static_cast<const css::CalcValue*>(source.pointer);
            css::CalcValue* copy = static_cast<css::CalcValue*>(take(sizeof(css::CalcValue)));
            *copy = *calc;
            copy->root = calcNode(calc->root);
            result.pointer = copy;
            return result;
        }
        case css::ValueKind::Gradient: {
            const css::Gradient* gradient = static_cast<const css::Gradient*>(source.pointer);
            css::Gradient* copy = static_cast<css::Gradient*>(take(sizeof(css::Gradient)));
            *copy = *gradient;
            css::GradientStop* stops = static_cast<css::GradientStop*>(take(sizeof(css::GradientStop) * gradient->stopCount));
            for (u32 index = 0; index < gradient->stopCount; ++index) {
                stops[index].color = value(gradient->stops[index].color);
                stops[index].position = value(gradient->stops[index].position);
            }
            copy->stops = stops;
            copy->angle = value(gradient->angle);
            copy->centerX = value(gradient->centerX);
            copy->centerY = value(gradient->centerY);
            copy->size[0] = value(gradient->size[0]);
            copy->size[1] = value(gradient->size[1]);
            result.pointer = copy;
            return result;
        }
        case css::ValueKind::ImageSet: {
            const css::ImageSet* set = static_cast<const css::ImageSet*>(source.pointer);
            css::ImageSet* copy = static_cast<css::ImageSet*>(take(sizeof(css::ImageSet)));
            css::ImageSetOption* options = static_cast<css::ImageSetOption*>(take(sizeof(css::ImageSetOption) * set->count));
            for (u32 index = 0; index < set->count; ++index) {
                options[index].image = value(set->options[index].image);
                options[index].resolution = set->options[index].resolution;
                StringView type = set->options[index].type;
                options[index].type = StringView(text(type.data(), type.length()), type.length());
            }
            copy->options = options;
            copy->count = set->count;
            result.pointer = copy;
            return result;
        }
        default:
            return result;
        }
    }

private:
    u8* m_cursor;
};

bool calcEqual(const css::CalcNode* first, const css::CalcNode* second)
{
    if (first->op != second->op || first->childCount != second->childCount || first->rounding != second->rounding)
        return false;
    if (first->op == css::CalcOp::Leaf)
        return valuesEqual(first->leaf, second->leaf);
    for (u16 index = 0; index < first->childCount; ++index) {
        if (!calcEqual(first->children[index], second->children[index]))
            return false;
    }
    return true;
}

u32 calcHash(const css::CalcNode* node)
{
    u32 hash = mixHash(static_cast<u32>(node->op) * 31 + node->rounding);
    if (node->op == css::CalcOp::Leaf)
        return combineHash(hash, hashTree(node->leaf));
    for (u16 index = 0; index < node->childCount; ++index)
        hash = combineHash(hash, calcHash(node->children[index]));
    return hash;
}

u32 floatBits(float value)
{
    u32 bits;
    memcpy(&bits, &value, sizeof(bits));
    return value == 0 ? 0 : bits;
}

double evaluateNode(const css::CalcNode* node, float basis)
{
    switch (node->op) {
    case css::CalcOp::Leaf: {
        const Value& leaf = node->leaf;
        if (leaf.kind == css::ValueKind::Dimension && leaf.unit == css::Unit::Percent)
            return basis * leaf.number / 100;
        return leaf.number;
    }
    case css::CalcOp::Sum: {
        double total = 0;
        for (u16 index = 0; index < node->childCount; ++index)
            total += evaluateNode(node->children[index], basis);
        return total;
    }
    case css::CalcOp::Product: {
        double total = 1;
        for (u16 index = 0; index < node->childCount; ++index)
            total *= evaluateNode(node->children[index], basis);
        return total;
    }
    case css::CalcOp::Negate:
        return -evaluateNode(node->children[0], basis);
    case css::CalcOp::Invert: {
        double value = evaluateNode(node->children[0], basis);
        return value == 0 ? 0 : 1 / value;
    }
    case css::CalcOp::Min: {
        double result = evaluateNode(node->children[0], basis);
        for (u16 index = 1; index < node->childCount; ++index) {
            double value = evaluateNode(node->children[index], basis);
            result = value < result ? value : result;
        }
        return result;
    }
    case css::CalcOp::Max: {
        double result = evaluateNode(node->children[0], basis);
        for (u16 index = 1; index < node->childCount; ++index) {
            double value = evaluateNode(node->children[index], basis);
            result = value > result ? value : result;
        }
        return result;
    }
    case css::CalcOp::Clamp: {
        double low = evaluateNode(node->children[0], basis);
        double middle = evaluateNode(node->children[1], basis);
        double high = evaluateNode(node->children[2], basis);
        double result = middle < high ? middle : high;
        return low > result ? low : result;
    }
    case css::CalcOp::Abs:
        return fabs(evaluateNode(node->children[0], basis));
    case css::CalcOp::Sign: {
        double value = evaluateNode(node->children[0], basis);
        return value > 0 ? 1 : value < 0 ? -1 : 0;
    }
    case css::CalcOp::Round: {
        double value = evaluateNode(node->children[0], basis);
        double step = node->childCount > 1 ? evaluateNode(node->children[1], basis) : 1;
        if (step == 0)
            return 0;
        double quotient = value / step;
        switch (node->rounding) {
        case 1:
            return ceil(quotient) * step;
        case 2:
            return floor(quotient) * step;
        case 3:
            return trunc(quotient) * step;
        default:
            return floor(quotient + 0.5) * step;
        }
    }
    case css::CalcOp::Mod: {
        double a = evaluateNode(node->children[0], basis);
        double b = evaluateNode(node->children[1], basis);
        return b == 0 ? 0 : a - b * floor(a / b);
    }
    case css::CalcOp::Rem: {
        double a = evaluateNode(node->children[0], basis);
        double b = evaluateNode(node->children[1], basis);
        return b == 0 ? 0 : fmod(a, b);
    }
    }
    return 0;
}

}

void CalcExpression::destroy(CalcExpression* expression)
{
    memory::deallocateSized(Pool::Style, expression);
}

float CalcExpression::evaluate(float basis) const
{
    return evaluateCalcNode(root, basis);
}

float evaluateCalcNode(const css::CalcNode* root, float basis)
{
    double result = evaluateNode(root, basis);
    if (result != result)
        return 0;
    if (result > 3.0e38)
        return 3.0e38f;
    if (result < -3.0e38)
        return -3.0e38f;
    return static_cast<float>(result);
}

bool CalcExpression::equals(const CalcExpression& other) const
{
    return hash == other.hash && calcEqual(root, other.root);
}

Ref<CalcExpression> makeCalcExpression(const css::CalcNode* root)
{
    TreeLayout layout;
    usize size = alignSize(sizeof(CalcExpression)) + layout.calcNode(root);
    u8* memory = static_cast<u8*>(memory::tryAllocateSized(Pool::Style, size));
    MH_CHECK(memory);
    CalcExpression* expression = reinterpret_cast<CalcExpression*>(memory);
    TreeWriter writer(memory + alignSize(sizeof(CalcExpression)));
    expression->refCount = 1;
    expression->root = writer.calcNode(root);
    expression->hash = calcHash(expression->root);
    return Ref<CalcExpression>::adopt(expression);
}

bool Length::operator==(const Length& other) const
{
    if (m_type != other.m_type)
        return false;
    switch (m_type) {
    case LengthType::Fixed:
    case LengthType::Number:
        return m_linear.value == other.m_linear.value;
    case LengthType::Percent:
        return m_linear.percent == other.m_linear.percent;
    case LengthType::Calc:
        return m_linear.value == other.m_linear.value && m_linear.percent == other.m_linear.percent;
    case LengthType::Keyword:
        return m_keyword == other.m_keyword && m_linear.value == other.m_linear.value;
    case LengthType::Expression:
        return m_expression == other.m_expression || m_expression->equals(*other.m_expression);
    }
    return false;
}

u32 Length::hash() const
{
    u32 hash = mixHash(static_cast<u32>(m_type));
    switch (m_type) {
    case LengthType::Expression:
        return combineHash(hash, m_expression->hash);
    case LengthType::Keyword:
        hash = combineHash(hash, static_cast<u32>(m_keyword));
        return combineHash(hash, floatBits(m_linear.value));
    default:
        hash = combineHash(hash, floatBits(m_linear.value));
        return combineHash(hash, floatBits(m_linear.percent));
    }
}

void StyleTree::destroy(StyleTree* tree)
{
    memory::deallocateSized(Pool::Style, tree);
}

bool StyleTree::equals(const StyleTree& other) const
{
    return hash == other.hash && valuesEqual(root, other.root);
}

const Value& TreeRef::value() const
{
    MH_DCHECK(m_tree);
    return m_tree->root;
}

bool TreeRef::operator==(const TreeRef& other) const
{
    if (m_tree.get() == other.m_tree.get())
        return true;
    if (!m_tree || !other.m_tree)
        return false;
    return m_tree->equals(*other.m_tree);
}

TreeRef makeTree(const Value& value)
{
    TreeLayout layout;
    usize payload = layout.value(value);
    usize header = alignSize(sizeof(StyleTree));
    u8* memory = static_cast<u8*>(memory::tryAllocateSized(Pool::Style, header + payload));
    MH_CHECK(memory);
    StyleTree* tree = reinterpret_cast<StyleTree*>(memory);
    tree->refCount = 1;
    tree->size = static_cast<u32>(header + payload);
    TreeWriter writer(memory + header);
    constructAt<Value>(&tree->root, writer.value(value));
    tree->hash = hashTree(tree->root);
    return TreeRef(Ref<StyleTree>::adopt(tree));
}

bool valuesEqual(const Value& first, const Value& second)
{
    if (first.kind != second.kind || first.unit != second.unit || first.detail != second.detail || first.count != second.count)
        return false;
    switch (first.kind) {
    case css::ValueKind::Empty:
    case css::ValueKind::Keyword:
        return true;
    case css::ValueKind::Number:
    case css::ValueKind::Dimension:
        return first.number == second.number;
    case css::ValueKind::Integer:
        return first.integer == second.integer;
    case css::ValueKind::Color:
        if (first.colorForm() == css::ColorForm::Inline)
            return first.color == second.color;
        if (first.colorForm() == css::ColorForm::Deferred)
            return memcmp(first.pointer, second.pointer, first.count) == 0;
        return memcmp(first.colorData(), second.colorData(), sizeof(css::ColorData)) == 0;
    case css::ValueKind::String:
    case css::ValueKind::Url:
    case css::ValueKind::CustomIdent:
    case css::ValueKind::Unparsed:
        return first.count == 0 || memcmp(first.pointer, second.pointer, first.count) == 0;
    case css::ValueKind::List:
    case css::ValueKind::Function:
        for (u32 index = 0; index < first.count; ++index) {
            if (!valuesEqual(first.items()[index], second.items()[index]))
                return false;
        }
        return true;
    case css::ValueKind::Calc: {
        const css::CalcValue* a = static_cast<const css::CalcValue*>(first.pointer);
        const css::CalcValue* b = static_cast<const css::CalcValue*>(second.pointer);
        return a->category == b->category && calcEqual(a->root, b->root);
    }
    case css::ValueKind::Gradient: {
        const css::Gradient* a = static_cast<const css::Gradient*>(first.pointer);
        const css::Gradient* b = static_cast<const css::Gradient*>(second.pointer);
        if (a->stopCount != b->stopCount || a->kind != b->kind || a->shape != b->shape || a->extent != b->extent || a->space != b->space || a->hueMethod != b->hueMethod || a->side != b->side || a->repeating != b->repeating)
            return false;
        if (!valuesEqual(a->angle, b->angle) || !valuesEqual(a->centerX, b->centerX) || !valuesEqual(a->centerY, b->centerY) || !valuesEqual(a->size[0], b->size[0]) || !valuesEqual(a->size[1], b->size[1]))
            return false;
        for (u32 index = 0; index < a->stopCount; ++index) {
            if (!valuesEqual(a->stops[index].color, b->stops[index].color) || !valuesEqual(a->stops[index].position, b->stops[index].position))
                return false;
        }
        return true;
    }
    case css::ValueKind::ImageSet: {
        const css::ImageSet* a = static_cast<const css::ImageSet*>(first.pointer);
        const css::ImageSet* b = static_cast<const css::ImageSet*>(second.pointer);
        if (a->count != b->count)
            return false;
        for (u32 index = 0; index < a->count; ++index) {
            if (a->options[index].resolution != b->options[index].resolution || a->options[index].type != b->options[index].type || !valuesEqual(a->options[index].image, b->options[index].image))
                return false;
        }
        return true;
    }
    }
    return false;
}

u32 hashTree(const Value& value)
{
    u32 hash = mixHash((static_cast<u32>(value.kind) << 24) ^ (static_cast<u32>(value.unit) << 16) ^ value.detail);
    switch (value.kind) {
    case css::ValueKind::Number:
    case css::ValueKind::Dimension:
        return combineHash(hash, floatBits(value.number));
    case css::ValueKind::Integer:
        return combineHash(hash, static_cast<u32>(value.integer));
    case css::ValueKind::Color:
        if (value.colorForm() == css::ColorForm::Inline)
            return combineHash(hash, value.color);
        return combineHash(hash, value.count);
    case css::ValueKind::String:
    case css::ValueKind::Url:
    case css::ValueKind::CustomIdent:
    case css::ValueKind::Unparsed:
        return combineHash(hash, hashBytes(value.pointer, value.count));
    case css::ValueKind::List:
    case css::ValueKind::Function:
        for (u32 index = 0; index < value.count; ++index)
            hash = combineHash(hash, hashTree(value.items()[index]));
        return hash;
    case css::ValueKind::Calc:
        return combineHash(hash, calcHash(static_cast<const css::CalcValue*>(value.pointer)->root));
    case css::ValueKind::Gradient: {
        const css::Gradient* gradient = static_cast<const css::Gradient*>(value.pointer);
        hash = combineHash(hash, gradient->stopCount);
        for (u32 index = 0; index < gradient->stopCount; ++index)
            hash = combineHash(hash, hashTree(gradient->stops[index].color));
        return hash;
    }
    case css::ValueKind::ImageSet:
        return combineHash(hash, static_cast<const css::ImageSet*>(value.pointer)->count);
    default:
        return hash;
    }
}

}
