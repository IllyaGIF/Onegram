#pragma once

#include "style/computed_style.h"

namespace mh::paint {

constexpr float kPi = 3.14159265358979f;

inline float lengthOf(const style::Value& value, float basis)
{
    if (value.kind == css::ValueKind::Dimension)
        return value.unit == css::Unit::Percent ? basis * value.number / 100 : value.number;
    if (value.kind == css::ValueKind::Calc)
        return style::evaluateCalcNode(static_cast<const css::CalcValue*>(value.pointer)->root, basis);
    return value.kind == css::ValueKind::Number ? value.number : 0;
}

inline float degreesOf(const style::Value& value)
{
    if (value.kind == css::ValueKind::Dimension) {
        switch (value.unit) {
        case css::Unit::Rad:
            return value.number * 180 / kPi;
        case css::Unit::Grad:
            return value.number * 0.9f;
        case css::Unit::Turn:
            return value.number * 360;
        case css::Unit::Percent:
            return value.number * 3.6f;
        default:
            return value.number;
        }
    }
    return lengthOf(value, 360);
}

inline const style::Value* layerValue(const style::TreeRef& tree, u32 layer)
{
    const style::Value* root = tree.get();
    if (!root || root->kind != css::ValueKind::List || root->separator() != css::ListSeparator::Comma)
        return root;
    return root->count ? &root->items()[layer % root->count] : nullptr;
}

inline u32 layerCount(const style::TreeRef& tree)
{
    const style::Value* root = tree.get();
    if (!root)
        return 0;
    return root->kind == css::ValueKind::List && root->separator() == css::ListSeparator::Comma ? root->count : 1;
}

inline style::Keyword layerKeyword(const style::TreeRef& tree, u32 layer, style::Keyword fallback)
{
    const style::Value* value = layerValue(tree, layer);
    return value && value->isKeyword() ? value->keywordValue() : fallback;
}

}
