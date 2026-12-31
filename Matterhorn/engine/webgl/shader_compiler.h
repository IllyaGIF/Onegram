#pragma once

#include "webgl/shader_tokens.h"
#include "webgl/shader_types.h"

namespace mh::webgl {

struct ShaderLimits {
    i32 vertexAttributes { 16 };
    i32 vertexUniformVectors { 128 };
    i32 fragmentUniformVectors { 64 };
    i32 varyingVectors { 8 };
    i32 vertexTextureUnits { 0 };
    i32 textureUnits { 8 };
    i32 combinedTextureUnits { 8 };
    i32 drawBuffers { 1 };
    i32 vertexOutputVectors { 16 };
    i32 fragmentInputVectors { 15 };
    i32 minimumTexelOffset { -8 };
    i32 maximumTexelOffset { 7 };
};

enum class Interpolation : u8 { Smooth, Flat };

struct ShaderVariable {
    StringView name;
    Type type;
    i32 location { -1 };
    u32 line { 0 };
    bool used { false };
    bool invariant { false };
    bool centroid { false };
    Interpolation interpolation { Interpolation::Smooth };
};

struct ShaderBlock {
    StringView name;
    StringView instance;
    const Field* fields { nullptr };
    u32 count { 0 };
    u32 elements { 0 };
    bool used { false };
    bool rowMajor { false };
    u8 layout { 0 };
};

class CompiledShader {
public:
    CompiledShader();

    ShaderStage stage { ShaderStage::Vertex };
    u32 version { 100 };
    bool valid { false };
    bool hasMain { false };
    bool positionInvariant { false };
    bool fragmentCoordinateInvariant { false };
    bool pointCoordinateInvariant { false };
    bool usesFragmentCoordinate { false };
    bool usesPointCoordinate { false };
    bool usesFrontFacing { false };
    Arena arena;
    Vector<char, Pool::Script> code;
    Vector<char, Pool::Script> log;
    Vector<StringView, Pool::Script> longNames;
    Vector<ShaderVariable, Pool::Script> attributes;
    Vector<ShaderVariable, Pool::Script> uniforms;
    Vector<ShaderVariable, Pool::Script> varyings;
    Vector<ShaderVariable, Pool::Script> outputs;
    Vector<ShaderBlock, Pool::Script> blocks;
};

struct ShaderOptions {
    ShaderStage stage { ShaderStage::Vertex };
    bool allowsVersion300 { false };
    bool highPrecisionFragments { true };
    u32 extensions { 0 };
    ShaderLimits limits;
};

void compileShader(StringView source, const ShaderOptions& options, CompiledShader& output);

struct AttributeBinding {
    StringView name;
    u32 location;
};

bool linkShaders(const CompiledShader& vertex, const CompiledShader& fragment, const ShaderLimits& limits,
    Span<const AttributeBinding> bindings, Vector<AttributeBinding, Pool::Script>& locations, Vector<char, Pool::Script>& log);

}
