#pragma once

#include "base/hash.h"
#include "base/ref.h"
#include "css/value.h"

namespace mh::style {

using css::Keyword;
using css::Value;

struct CalcExpression {
    u32 refCount;
    u32 hash;
    const css::CalcNode* root;

    static void destroy(CalcExpression* expression);
    float evaluate(float basis) const;
    bool equals(const CalcExpression& other) const;
};

Ref<CalcExpression> makeCalcExpression(const css::CalcNode* root);
float evaluateCalcNode(const css::CalcNode* root, float basis);

enum class LengthType : u8 {
    Fixed,
    Percent,
    Calc,
    Expression,
    Number,
    Keyword,
};

class Length {
public:
    Length()
        : m_type(LengthType::Fixed)
        , m_keyword(Keyword::Invalid)
    {
        m_linear.value = 0;
        m_linear.percent = 0;
    }

    static Length fixed(float value)
    {
        Length length;
        length.m_linear.value = value;
        return length;
    }

    static Length percent(float value)
    {
        Length length;
        length.m_type = LengthType::Percent;
        length.m_linear.percent = value;
        return length;
    }

    static Length calc(float value, float percent)
    {
        Length length;
        length.m_type = LengthType::Calc;
        length.m_linear.value = value;
        length.m_linear.percent = percent;
        return length;
    }

    static Length number(float value)
    {
        Length length;
        length.m_type = LengthType::Number;
        length.m_linear.value = value;
        return length;
    }

    static Length keyword(Keyword keyword, float value = 0)
    {
        Length length;
        length.m_type = LengthType::Keyword;
        length.m_keyword = keyword;
        length.m_linear.value = value;
        return length;
    }

    static Length expression(Ref<CalcExpression> expression)
    {
        Length length;
        length.m_type = LengthType::Expression;
        length.m_expression = expression.leak();
        return length;
    }

    Length(const Length& other)
        : m_type(other.m_type)
        , m_keyword(other.m_keyword)
    {
        copyFrom(other);
    }

    Length& operator=(const Length& other)
    {
        if (this == &other)
            return *this;
        release();
        m_type = other.m_type;
        m_keyword = other.m_keyword;
        copyFrom(other);
        return *this;
    }

    ~Length() { release(); }

    LengthType type() const { return m_type; }
    bool isFixed() const { return m_type == LengthType::Fixed; }
    bool isPercent() const { return m_type == LengthType::Percent; }
    bool isKeyword() const { return m_type == LengthType::Keyword; }
    bool isKeyword(Keyword keyword) const { return m_type == LengthType::Keyword && m_keyword == keyword; }
    bool isAuto() const { return isKeyword(Keyword::Auto); }
    bool isNumber() const { return m_type == LengthType::Number; }
    bool hasPercent() const { return m_type == LengthType::Percent || m_type == LengthType::Calc || m_type == LengthType::Expression; }
    bool isZero() const { return m_type == LengthType::Fixed ? m_linear.value == 0 : m_type == LengthType::Percent ? m_linear.percent == 0 : false; }
    float value() const { return m_type == LengthType::Expression ? 0 : m_linear.value; }
    float percentValue() const { return m_type == LengthType::Expression ? 0 : m_linear.percent; }
    Keyword keywordValue() const { return m_keyword; }
    const CalcExpression* expressionValue() const { return m_type == LengthType::Expression ? m_expression : nullptr; }

    float resolve(float basis) const
    {
        switch (m_type) {
        case LengthType::Fixed:
            return m_linear.value;
        case LengthType::Percent:
            return basis * m_linear.percent / 100;
        case LengthType::Calc:
            return m_linear.value + basis * m_linear.percent / 100;
        case LengthType::Expression:
            return m_expression->evaluate(basis);
        default:
            return 0;
        }
    }

    bool operator==(const Length& other) const;
    bool operator!=(const Length& other) const { return !(*this == other); }
    u32 hash() const;

private:
    void copyFrom(const Length& other)
    {
        if (other.m_type == LengthType::Expression) {
            m_expression = other.m_expression;
            ++m_expression->refCount;
        } else {
            m_linear = other.m_linear;
        }
    }

    void release()
    {
        if (m_type == LengthType::Expression && --m_expression->refCount == 0)
            CalcExpression::destroy(m_expression);
        m_type = LengthType::Fixed;
        m_linear.value = 0;
        m_linear.percent = 0;
    }

    struct Linear {
        float value;
        float percent;
    };

    union {
        Linear m_linear;
        CalcExpression* m_expression;
    };
    LengthType m_type;
    Keyword m_keyword;
};

struct LengthPair {
    Length first;
    Length second;

    bool operator==(const LengthPair& other) const { return first == other.first && second == other.second; }
    bool operator!=(const LengthPair& other) const { return !(*this == other); }
    u32 hash() const { return combineHash(first.hash(), second.hash()); }
};

enum class ColorKind : u8 {
    Absolute,
    CurrentColor,
    Auto,
};

struct StyleColor {
    u32 rgba { 0 };
    ColorKind kind { ColorKind::Absolute };

    static StyleColor absolute(u32 rgba) { return StyleColor { rgba, ColorKind::Absolute }; }
    static StyleColor currentColor() { return StyleColor { 0, ColorKind::CurrentColor }; }
    static StyleColor automatic() { return StyleColor { 0, ColorKind::Auto }; }

    u32 resolve(u32 current) const { return kind == ColorKind::Absolute ? rgba : current; }
    bool operator==(const StyleColor& other) const { return rgba == other.rgba && kind == other.kind; }
    bool operator!=(const StyleColor& other) const { return !(*this == other); }
    u32 hash() const { return combineHash(rgba, static_cast<u32>(kind)); }
};

struct StyleTree {
    u32 refCount;
    u32 size;
    u32 hash;
    Value root;

    static void destroy(StyleTree* tree);
    bool equals(const StyleTree& other) const;
};

class TreeRef {
public:
    TreeRef() = default;
    explicit TreeRef(Ref<StyleTree> tree)
        : m_tree(static_cast<Ref<StyleTree>&&>(tree))
    {
    }

    const Value* get() const { return m_tree ? &m_tree->root : nullptr; }
    const Value& value() const;
    bool isNull() const { return !m_tree; }
    bool operator==(const TreeRef& other) const;
    bool operator!=(const TreeRef& other) const { return !(*this == other); }
    u32 hash() const { return m_tree ? m_tree->hash : 0; }

private:
    Ref<StyleTree> m_tree;
};

TreeRef makeTree(const Value& value);

inline u32 hashValue(Keyword keyword)
{
    return mixHash(static_cast<u32>(keyword));
}

inline u32 hashValue(float value)
{
    u32 bits;
    __builtin_memcpy(&bits, &value, sizeof(bits));
    return mixHash(bits);
}

inline u32 hashValue(i32 value)
{
    return mixHash(static_cast<u32>(value));
}

inline u32 hashValue(const Length& value)
{
    return value.hash();
}

inline u32 hashValue(const LengthPair& value)
{
    return value.hash();
}

inline u32 hashValue(const StyleColor& value)
{
    return value.hash();
}

inline u32 hashValue(const TreeRef& value)
{
    return value.hash();
}

bool valuesEqual(const Value& first, const Value& second);
u32 hashTree(const Value& value);

constexpr i32 kIntegerAuto = -2147483647 - 1;

}
