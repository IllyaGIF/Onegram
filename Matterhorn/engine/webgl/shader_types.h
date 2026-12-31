#pragma once

#include "base/string_view.h"
#include "base/vector.h"

namespace mh::webgl {

enum class Basic : u8 {
    Void,
    Float,
    Int,
    Uint,
    Bool,
    Structure,
    Sampler2D,
    SamplerCube,
    Sampler3D,
    Sampler2DArray,
    Sampler2DShadow,
    SamplerCubeShadow,
    Sampler2DArrayShadow,
    IntSampler2D,
    IntSamplerCube,
    IntSampler3D,
    IntSampler2DArray,
    UintSampler2D,
    UintSamplerCube,
    UintSampler3D,
    UintSampler2DArray,
};

enum class Precision : u8 { None, Low, Medium, High };

struct Structure;

struct Type {
    Basic basic { Basic::Void };
    u8 columns { 1 };
    u8 rows { 1 };
    Precision precision { Precision::None };
    u32 elements { 0 };
    const Structure* structure { nullptr };

    static constexpr Type scalar(Basic basic) { return { basic, 1, 1, Precision::None, 0, nullptr }; }
    static constexpr Type vector(Basic basic, u8 size) { return { basic, 1, size, Precision::None, 0, nullptr }; }
    static constexpr Type matrix(u8 columns, u8 rows) { return { Basic::Float, columns, rows, Precision::None, 0, nullptr }; }

    bool isArray() const { return elements != 0; }
    bool isSampler() const { return basic >= Basic::Sampler2D; }
    bool isMatrix() const { return columns > 1; }
    bool isScalar() const { return !elements && columns == 1 && rows == 1 && isValue(); }
    bool isVector() const { return !elements && columns == 1 && rows > 1; }
    bool isValue() const { return basic >= Basic::Float && basic <= Basic::Bool; }
    bool isInteger() const { return basic == Basic::Int || basic == Basic::Uint; }
    bool isNumeric() const { return basic == Basic::Float || isInteger(); }
    bool isBoolean() const { return isScalar() && basic == Basic::Bool; }
    u32 components() const { return static_cast<u32>(columns) * rows; }

    Type element() const
    {
        Type result = *this;
        result.elements = 0;
        return result;
    }

    bool operator==(const Type& other) const
    {
        return basic == other.basic && columns == other.columns && rows == other.rows && elements == other.elements && structure == other.structure;
    }
};

struct Field {
    StringView name;
    Type type;
};

struct Structure {
    StringView name;
    const Field* fields { nullptr };
    u32 count { 0 };
    u32 depth { 1 };
    bool hasSampler { false };
    bool hasArray { false };
};

struct BuiltinFunction {
    const char* name;
    const char* signature;
    u8 availability;
};

enum BuiltinAvailability : u8 {
    kInVersion100 = 1,
    kInVersion300 = 2,
    kInEveryVersion = 3,
    kOnlyVertex = 4,
    kOnlyFragment = 8,
    kNeedsDerivatives = 16,
    kNeedsTextureLod = 32,
};

struct BuiltinRange {
    const BuiltinFunction* first;
    const BuiltinFunction* last;
};

BuiltinRange builtinFunctions(StringView name);
bool matchesBuiltin(const BuiltinFunction& function, const Type* arguments, u32 count, Type& result);
bool isReservedWord(StringView word, u32 version);
inline constexpr StringView kDriverWordPrefix = "webgl_";
inline constexpr usize kLongestDriverName = 64;
bool needsDriverName(StringView name);
void appendDriverName(StringView name, Vector<char, Pool::Script>& output);

}
