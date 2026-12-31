#include "webgl/shader_types.h"

#include "base/hash.h"
#include "base/utility.h"

#include <stdio.h>

namespace mh::webgl {

namespace {

constexpr u8 kAll = kInEveryVersion;
constexpr u8 kOld = kInVersion100;
constexpr u8 kNew = kInVersion300;
constexpr u8 kOldVertex = kInVersion100 | kOnlyVertex;
constexpr u8 kOldFragment = kInVersion100 | kOnlyFragment;
constexpr u8 kNewFragment = kInVersion300 | kOnlyFragment;
constexpr u8 kLodFragment = kInVersion100 | kOnlyFragment | kNeedsTextureLod;
constexpr u8 kDerivative = kInVersion100 | kOnlyFragment | kNeedsDerivatives;

constexpr BuiltinFunction kFunctions[] = {
    { "abs", "gg", kAll },
    { "abs", "ii", kNew },
    { "acos", "gg", kAll },
    { "acosh", "gg", kNew },
    { "all", "xb", kAll },
    { "any", "xb", kAll },
    { "asin", "gg", kAll },
    { "asinh", "gg", kNew },
    { "atan", "gg", kAll },
    { "atan", "ggg", kAll },
    { "atanh", "gg", kNew },
    { "ceil", "gg", kAll },
    { "clamp", "gggg", kAll },
    { "clamp", "ggff", kAll },
    { "clamp", "iiii", kNew },
    { "clamp", "iinn", kNew },
    { "clamp", "uuuu", kNew },
    { "clamp", "uumm", kNew },
    { "cos", "gg", kAll },
    { "cosh", "gg", kNew },
    { "cross", "333", kAll },
    { "dFdx", "gg", kDerivative },
    { "dFdx", "gg", kNewFragment },
    { "dFdy", "gg", kDerivative },
    { "dFdy", "gg", kNewFragment },
    { "degrees", "gg", kAll },
    { "determinant", "fA", kNew },
    { "determinant", "fB", kNew },
    { "determinant", "fC", kNew },
    { "distance", "fgg", kAll },
    { "dot", "fgg", kAll },
    { "equal", "bvv", kAll },
    { "equal", "bjj", kAll },
    { "equal", "bkk", kNew },
    { "equal", "bbb", kAll },
    { "exp", "gg", kAll },
    { "exp2", "gg", kAll },
    { "faceforward", "gggg", kAll },
    { "floatBitsToInt", "ig", kNew },
    { "floatBitsToUint", "ug", kNew },
    { "floor", "gg", kAll },
    { "fract", "gg", kAll },
    { "fwidth", "gg", kDerivative },
    { "fwidth", "gg", kNewFragment },
    { "greaterThan", "bvv", kAll },
    { "greaterThan", "bjj", kAll },
    { "greaterThan", "bkk", kNew },
    { "greaterThanEqual", "bvv", kAll },
    { "greaterThanEqual", "bjj", kAll },
    { "greaterThanEqual", "bkk", kNew },
    { "intBitsToFloat", "gi", kNew },
    { "inverse", "MM", kNew },
    { "inversesqrt", "gg", kAll },
    { "isinf", "eg", kNew },
    { "isnan", "eg", kNew },
    { "length", "fg", kAll },
    { "lessThan", "bvv", kAll },
    { "lessThan", "bjj", kAll },
    { "lessThan", "bkk", kNew },
    { "lessThanEqual", "bvv", kAll },
    { "lessThanEqual", "bjj", kAll },
    { "lessThanEqual", "bkk", kNew },
    { "log", "gg", kAll },
    { "log2", "gg", kAll },
    { "matrixCompMult", "NNN", kAll },
    { "max", "ggg", kAll },
    { "max", "ggf", kAll },
    { "max", "iii", kNew },
    { "max", "iin", kNew },
    { "max", "uuu", kNew },
    { "max", "uum", kNew },
    { "min", "ggg", kAll },
    { "min", "ggf", kAll },
    { "min", "iii", kNew },
    { "min", "iin", kNew },
    { "min", "uuu", kNew },
    { "min", "uum", kNew },
    { "mix", "gggg", kAll },
    { "mix", "gggf", kAll },
    { "mix", "ggge", kNew },
    { "mod", "ggg", kAll },
    { "mod", "ggf", kAll },
    { "modf", "ggG", kNew },
    { "normalize", "gg", kAll },
    { "not", "bb", kAll },
    { "notEqual", "bvv", kAll },
    { "notEqual", "bjj", kAll },
    { "notEqual", "bkk", kNew },
    { "notEqual", "bbb", kAll },
    { "outerProduct", "Ovv", kNew },
    { "packHalf2x16", "m2", kNew },
    { "packSnorm2x16", "m2", kNew },
    { "packUnorm2x16", "m2", kNew },
    { "pow", "ggg", kAll },
    { "radians", "gg", kAll },
    { "reflect", "ggg", kAll },
    { "refract", "gggf", kAll },
    { "round", "gg", kNew },
    { "roundEven", "gg", kNew },
    { "sign", "gg", kAll },
    { "sign", "ii", kNew },
    { "sin", "gg", kAll },
    { "sinh", "gg", kNew },
    { "smoothstep", "gggg", kAll },
    { "smoothstep", "gffg", kAll },
    { "sqrt", "gg", kAll },
    { "step", "ggg", kAll },
    { "step", "gfg", kAll },
    { "tan", "gg", kAll },
    { "tanh", "gg", kNew },
    { "texelFetch", "Ttpn", kNew },
    { "texelFetch", "Tyqn", kNew },
    { "texelFetch", "Taqn", kNew },
    { "texelFetchOffset", "TtpnP", kNew },
    { "texelFetchOffset", "TyqnQ", kNew },
    { "texelFetchOffset", "TaqnP", kNew },
    { "texture", "Tt2", kNew },
    { "texture", "Tt2f", kNewFragment },
    { "texture", "Ty3", kNew },
    { "texture", "Ty3f", kNewFragment },
    { "texture", "Tz3", kNew },
    { "texture", "Tz3f", kNewFragment },
    { "texture", "Ta3", kNew },
    { "texture", "Ta3f", kNewFragment },
    { "texture", "fS3", kNew },
    { "texture", "fS3f", kNewFragment },
    { "texture", "fZ4", kNew },
    { "texture", "fZ4f", kNewFragment },
    { "texture", "fY4", kNew },
    { "texture2D", "4s2", kOld },
    { "texture2D", "4s2f", kOldFragment },
    { "texture2DGradEXT", "4s222", kLodFragment },
    { "texture2DLod", "4s2f", kOldVertex },
    { "texture2DLodEXT", "4s2f", kLodFragment },
    { "texture2DProj", "4s3", kOld },
    { "texture2DProj", "4s3f", kOldFragment },
    { "texture2DProj", "4s4", kOld },
    { "texture2DProj", "4s4f", kOldFragment },
    { "texture2DProjGradEXT", "4s322", kLodFragment },
    { "texture2DProjGradEXT", "4s422", kLodFragment },
    { "texture2DProjLod", "4s3f", kOldVertex },
    { "texture2DProjLod", "4s4f", kOldVertex },
    { "texture2DProjLodEXT", "4s3f", kLodFragment },
    { "texture2DProjLodEXT", "4s4f", kLodFragment },
    { "textureCube", "4c3", kOld },
    { "textureCube", "4c3f", kOldFragment },
    { "textureCubeGradEXT", "4c333", kLodFragment },
    { "textureCubeLod", "4c3f", kOldVertex },
    { "textureCubeLodEXT", "4c3f", kLodFragment },
    { "textureGrad", "Tt222", kNew },
    { "textureGrad", "Ty333", kNew },
    { "textureGrad", "Tz333", kNew },
    { "textureGrad", "Ta322", kNew },
    { "textureGrad", "fS322", kNew },
    { "textureGrad", "fZ433", kNew },
    { "textureGrad", "fY422", kNew },
    { "textureGradOffset", "Tt222P", kNew },
    { "textureGradOffset", "Ty333Q", kNew },
    { "textureGradOffset", "Ta322P", kNew },
    { "textureGradOffset", "fS322P", kNew },
    { "textureGradOffset", "fY422P", kNew },
    { "textureLod", "Tt2f", kNew },
    { "textureLod", "Ty3f", kNew },
    { "textureLod", "Tz3f", kNew },
    { "textureLod", "Ta3f", kNew },
    { "textureLod", "fS3f", kNew },
    { "textureLodOffset", "Tt2fP", kNew },
    { "textureLodOffset", "Ty3fQ", kNew },
    { "textureLodOffset", "Ta3fP", kNew },
    { "textureLodOffset", "fS3fP", kNew },
    { "textureOffset", "Tt2P", kNew },
    { "textureOffset", "Tt2Pf", kNewFragment },
    { "textureOffset", "Ty3Q", kNew },
    { "textureOffset", "Ty3Qf", kNewFragment },
    { "textureOffset", "Ta3P", kNew },
    { "textureOffset", "Ta3Pf", kNewFragment },
    { "textureOffset", "fS3P", kNew },
    { "textureOffset", "fS3Pf", kNewFragment },
    { "textureProj", "Tt3", kNew },
    { "textureProj", "Tt3f", kNewFragment },
    { "textureProj", "Tt4", kNew },
    { "textureProj", "Tt4f", kNewFragment },
    { "textureProj", "Ty4", kNew },
    { "textureProj", "Ty4f", kNewFragment },
    { "textureProj", "fS4", kNew },
    { "textureProj", "fS4f", kNewFragment },
    { "textureProjGrad", "Tt322", kNew },
    { "textureProjGrad", "Tt422", kNew },
    { "textureProjGrad", "Ty433", kNew },
    { "textureProjGrad", "fS422", kNew },
    { "textureProjGradOffset", "Tt322P", kNew },
    { "textureProjGradOffset", "Tt422P", kNew },
    { "textureProjGradOffset", "Ty433Q", kNew },
    { "textureProjGradOffset", "fS422P", kNew },
    { "textureProjLod", "Tt3f", kNew },
    { "textureProjLod", "Tt4f", kNew },
    { "textureProjLod", "Ty4f", kNew },
    { "textureProjLod", "fS4f", kNew },
    { "textureProjLodOffset", "Tt3fP", kNew },
    { "textureProjLodOffset", "Tt4fP", kNew },
    { "textureProjLodOffset", "Ty4fQ", kNew },
    { "textureProjLodOffset", "fS4fP", kNew },
    { "textureProjOffset", "Tt3P", kNew },
    { "textureProjOffset", "Tt3Pf", kNewFragment },
    { "textureProjOffset", "Tt4P", kNew },
    { "textureProjOffset", "Tt4Pf", kNewFragment },
    { "textureProjOffset", "Ty4Q", kNew },
    { "textureProjOffset", "Ty4Qf", kNewFragment },
    { "textureProjOffset", "fS4P", kNew },
    { "textureProjOffset", "fS4Pf", kNewFragment },
    { "textureSize", "ptn", kNew },
    { "textureSize", "qyn", kNew },
    { "textureSize", "pzn", kNew },
    { "textureSize", "qan", kNew },
    { "textureSize", "pSn", kNew },
    { "textureSize", "pZn", kNew },
    { "textureSize", "qYn", kNew },
    { "transpose", "RM", kNew },
    { "trunc", "gg", kNew },
    { "uintBitsToFloat", "gu", kNew },
    { "unpackHalf2x16", "2m", kNew },
    { "unpackSnorm2x16", "2m", kNew },
    { "unpackUnorm2x16", "2m", kNew },
};

constexpr u32 kFunctionCount = sizeof(kFunctions) / sizeof(kFunctions[0]);

int compareName(StringView name, const char* other)
{
    const usize length = strlen(other);
    const int order = memcmp(name.data(), other, min(name.length(), length));
    return order ? order : name.length() < length ? -1 : name.length() > length ? 1 : 0;
}

struct GenericMatch {
    u8 size { 0 };
    u8 secondSize { 0 };
    u8 columns { 0 };
    u8 rows { 0 };
    Basic sampled { Basic::Float };

    bool sized(const Type& type, Basic basic, u8 minimum)
    {
        if (type.basic != basic || type.columns != 1 || type.rows < minimum || (size && size != type.rows))
            return false;
        size = type.rows;
        return true;
    }

    bool matrix(const Type& type)
    {
        if (type.basic != Basic::Float || type.columns < 2 || (columns && (columns != type.columns || rows != type.rows)))
            return false;
        columns = type.columns;
        rows = type.rows;
        return true;
    }

    bool sampler(const Type& type, Basic floating, Basic integer, Basic unsignedInteger)
    {
        sampled = type.basic == integer ? Basic::Int : type.basic == unsignedInteger ? Basic::Uint : Basic::Float;
        return type.basic == floating || type.basic == integer || type.basic == unsignedInteger;
    }

    bool accepts(char code, const Type& type)
    {
        if (type.isArray())
            return false;
        switch (code) {
        case 'g':
        case 'G': return sized(type, Basic::Float, 1);
        case 'v': return sized(type, Basic::Float, 2);
        case 'i': return sized(type, Basic::Int, 1);
        case 'j': return sized(type, Basic::Int, 2);
        case 'u': return sized(type, Basic::Uint, 1);
        case 'k': return sized(type, Basic::Uint, 2);
        case 'b': return sized(type, Basic::Bool, 2);
        case 'e': return sized(type, Basic::Bool, 1);
        case 'f': return type == Type::scalar(Basic::Float);
        case 'n': return type == Type::scalar(Basic::Int);
        case 'm': return type == Type::scalar(Basic::Uint);
        case '2':
        case '3':
        case '4': return type == Type::vector(Basic::Float, static_cast<u8>(code - '0'));
        case 'p':
        case 'P': return type == Type::vector(Basic::Int, 2);
        case 'q':
        case 'Q': return type == Type::vector(Basic::Int, 3);
        case 'A': return type == Type::matrix(2, 2);
        case 'B': return type == Type::matrix(3, 3);
        case 'C': return type == Type::matrix(4, 4);
        case 'M':
        case 'N': return matrix(type);
        case 's': return type.basic == Basic::Sampler2D;
        case 'c': return type.basic == Basic::SamplerCube;
        case 't': return sampler(type, Basic::Sampler2D, Basic::IntSampler2D, Basic::UintSampler2D);
        case 'y': return sampler(type, Basic::Sampler3D, Basic::IntSampler3D, Basic::UintSampler3D);
        case 'z': return sampler(type, Basic::SamplerCube, Basic::IntSamplerCube, Basic::UintSamplerCube);
        case 'a': return sampler(type, Basic::Sampler2DArray, Basic::IntSampler2DArray, Basic::UintSampler2DArray);
        case 'S': return type.basic == Basic::Sampler2DShadow;
        case 'Z': return type.basic == Basic::SamplerCubeShadow;
        case 'Y': return type.basic == Basic::Sampler2DArrayShadow;
        default: return false;
        }
    }

    Type produce(char code) const
    {
        switch (code) {
        case 'g': return Type::vector(Basic::Float, size);
        case 'i': return Type::vector(Basic::Int, size);
        case 'u': return Type::vector(Basic::Uint, size);
        case 'b':
        case 'e': return Type::vector(Basic::Bool, size);
        case 'x': return Type::scalar(Basic::Bool);
        case 'm': return Type::scalar(Basic::Uint);
        case '2':
        case '3':
        case '4': return Type::vector(Basic::Float, static_cast<u8>(code - '0'));
        case 'p': return Type::vector(Basic::Int, 2);
        case 'q': return Type::vector(Basic::Int, 3);
        case 'M':
        case 'N': return Type::matrix(columns, rows);
        case 'R': return Type::matrix(rows, columns);
        case 'O': return Type::matrix(secondSize, size);
        case 'T': return Type::vector(sampled, 4);
        default: return Type::scalar(Basic::Float);
        }
    }
};

constexpr const char* kReservedWords[] = {
    "asm", "cast", "class", "double", "dvec2", "dvec3", "dvec4", "enum", "extern", "external", "fixed", "fvec2", "fvec3", "fvec4", "goto", "half",
    "hvec2", "hvec3", "hvec4", "inline", "input", "interface", "long", "namespace", "noinline", "output", "packed", "public", "sampler1D",
    "sampler1DShadow", "sampler2DRect", "sampler2DRectShadow", "sampler3DRect", "short", "sizeof", "static", "superp", "template", "this",
    "typedef", "union", "unsigned", "using", "volatile",
};

constexpr const char* kReservedInVersion100[] = { "default", "flat", "sampler2DShadow", "sampler3D", "switch" };

constexpr const char* kReservedInVersion300[] = {
    "active", "atomic_uint", "attribute", "coherent", "common", "filter", "iimage1D", "iimage1DArray", "iimage2D", "iimage2DArray", "iimage3D",
    "iimageBuffer", "iimageCube", "image1D", "image1DArray", "image2D", "image2DArray", "image3D", "imageBuffer", "imageCube", "isampler1D",
    "isampler1DArray", "isampler2DMS", "isampler2DMSArray", "isampler2DRect", "isamplerBuffer", "noperspective", "partition", "patch", "readonly",
    "resource", "restrict", "sample", "sampler1DArray", "sampler1DArrayShadow", "sampler2DMS", "sampler2DMSArray", "samplerBuffer", "subroutine",
    "uimage1D", "uimage1DArray", "uimage2D", "uimage2DArray", "uimage3D", "uimageBuffer", "uimageCube", "usampler1D", "usampler1DArray",
    "usampler2DMS", "usampler2DMSArray", "usampler2DRect", "usamplerBuffer", "varying", "writeonly",
};

constexpr const char* kDriverWords[] = {
    "dmat2", "dmat2x2", "dmat2x3", "dmat2x4", "dmat3", "dmat3x2", "dmat3x3", "dmat3x4", "dmat4", "dmat4x2", "dmat4x3", "dmat4x4",
};

template <usize N> bool contains(const char* const (&words)[N], StringView word)
{
    for (const char* candidate : words) {
        if (!compareName(word, candidate))
            return true;
    }
    return false;
}

}

BuiltinRange builtinFunctions(StringView name)
{
    u32 low = 0, high = kFunctionCount;
    while (low < high) {
        const u32 middle = (low + high) / 2;
        if (compareName(name, kFunctions[middle].name) > 0)
            low = middle + 1;
        else
            high = middle;
    }
    u32 end = low;
    while (end < kFunctionCount && !compareName(name, kFunctions[end].name))
        ++end;
    return { kFunctions + low, kFunctions + end };
}

bool matchesBuiltin(const BuiltinFunction& function, const Type* arguments, u32 count, Type& result)
{
    if (strlen(function.signature) != count + 1)
        return false;
    GenericMatch match;
    if (function.signature[0] == 'O') {
        if (count != 2 || !arguments[0].isVector() || !arguments[1].isVector() || arguments[0].basic != Basic::Float || arguments[1].basic != Basic::Float)
            return false;
        match.size = arguments[0].rows;
        match.secondSize = arguments[1].rows;
    } else {
        for (u32 index = 0; index < count; ++index) {
            if (!match.accepts(function.signature[index + 1], arguments[index]))
                return false;
        }
    }
    if (function.signature[0] == 'M' && match.columns != match.rows)
        return false;
    result = match.produce(function.signature[0]);
    return true;
}

bool needsDriverName(StringView name) { return name.length() > kLongestDriverName || contains(kDriverWords, name); }

void appendDriverName(StringView name, Vector<char, Pool::Script>& output)
{
    if (name.length() <= kLongestDriverName) {
        if (contains(kDriverWords, name))
            output.append(kDriverWordPrefix.data(), kDriverWordPrefix.length());
        output.append(name.data(), name.length());
        return;
    }
    char text[40];
    const u32 low = hashBytes(name.data(), name.length()), high = hashBytes(name.data(), name.length(), low);
    output.append(text, static_cast<usize>(snprintf(text, sizeof(text), "webgl_%08x%08x", high, low)));
}

bool isReservedWord(StringView word, u32 version)
{
    return contains(kReservedWords, word) || (version == 100 ? contains(kReservedInVersion100, word) : contains(kReservedInVersion300, word));
}

}
