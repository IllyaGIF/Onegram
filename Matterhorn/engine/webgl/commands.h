#pragma once

#include "base/compiler.h"

namespace mh::webgl {

#define MH_WEBGL_COMMANDS(X) \
    X(Error, 2) \
    X(ActiveTexture, 2) \
    X(AttachShader, 3) \
    X(BindAttributeLocation, 4) \
    X(BindBuffer, 3) \
    X(BindFramebuffer, 3) \
    X(BindRenderbuffer, 2) \
    X(BindTexture, 3) \
    X(BindVertexArray, 2) \
    X(BlendColor, 5) \
    X(BlendEquation, 3) \
    X(BlendFunction, 5) \
    X(BufferData, 5) \
    X(BufferSubData, 4) \
    X(Clear, 2) \
    X(ClearColor, 5) \
    X(ClearDepth, 2) \
    X(ClearStencil, 2) \
    X(ColorMask, 5) \
    X(CompileShader, 2) \
    X(CompressedTexImage, 8) \
    X(CompressedTexSubImage, 9) \
    X(CopyTexImage, 9) \
    X(CopyTexSubImage, 9) \
    X(CreateBuffer, 2) \
    X(CreateFramebuffer, 2) \
    X(CreateProgram, 2) \
    X(CreateRenderbuffer, 2) \
    X(CreateShader, 3) \
    X(CreateTexture, 2) \
    X(CreateVertexArray, 2) \
    X(CullFace, 2) \
    X(DeleteBuffer, 2) \
    X(DeleteFramebuffer, 2) \
    X(DeleteProgram, 2) \
    X(DeleteRenderbuffer, 2) \
    X(DeleteShader, 2) \
    X(DeleteTexture, 2) \
    X(DeleteVertexArray, 2) \
    X(DepthFunction, 2) \
    X(DepthMask, 2) \
    X(DepthRange, 3) \
    X(DetachShader, 3) \
    X(Disable, 2) \
    X(DisableAttribute, 2) \
    X(DrawArrays, 4) \
    X(DrawArraysInstanced, 5) \
    X(DrawElements, 5) \
    X(DrawElementsInstanced, 6) \
    X(Enable, 2) \
    X(EnableAttribute, 2) \
    X(EnableExtension, 2) \
    X(Flush, 1) \
    X(FramebufferRenderbuffer, 5) \
    X(FramebufferTexture, 6) \
    X(FrontFace, 2) \
    X(GenerateMipmap, 2) \
    X(Hint, 3) \
    X(LineWidth, 2) \
    X(LinkProgram, 2) \
    X(PixelStore, 3) \
    X(PolygonOffset, 3) \
    X(RenderbufferStorage, 5) \
    X(SampleCoverage, 3) \
    X(Scissor, 5) \
    X(ShaderSource, 3) \
    X(StencilFunction, 5) \
    X(StencilMask, 3) \
    X(StencilOperation, 5) \
    X(TexImage, 10) \
    X(TexParameter, 4) \
    X(TexSubImage, 10) \
    X(UniformFloats, 5) \
    X(UniformIntegers, 5) \
    X(UniformMatrices, 5) \
    X(UseProgram, 2) \
    X(ValidateProgram, 2) \
    X(VertexAttribute, 6) \
    X(AttributeDivisor, 3) \
    X(AttributePointer, 7) \
    X(Viewport, 5) \
    X(Resize, 3) \
    X(LoseContext, 1) \
    X(Finish, 1) \
    X(GetError, 1) \
    X(GetParameter, 2) \
    X(GetBufferParameter, 3) \
    X(GetFramebufferParameter, 4) \
    X(CheckFramebuffer, 2) \
    X(GetRenderbufferParameter, 2) \
    X(GetTexParameter, 3) \
    X(GetVertexAttribute, 3) \
    X(GetUniform, 4) \
    X(GetProgramParameter, 3) \
    X(GetProgramInterface, 2) \
    X(GetProgramLog, 2) \
    X(GetShaderParameter, 3) \
    X(GetShaderLog, 2) \
    X(GetTranslatedSource, 2) \
    X(GetPrecision, 3) \
    X(ReadPixels, 7)

enum class Command : u32 {
#define X(name, words) name,
    MH_WEBGL_COMMANDS(X)
#undef X
    Count,
};

#define MH_WEBGL_EXTENSIONS(X) \
    X(InstancedArrays, "ANGLE_instanced_arrays") \
    X(BlendMinMax, "EXT_blend_minmax") \
    X(ColorBufferHalfFloat, "EXT_color_buffer_half_float") \
    X(FragmentDepth, "EXT_frag_depth") \
    X(ShaderTextureLod, "EXT_shader_texture_lod") \
    X(Srgb, "EXT_sRGB") \
    X(Anisotropy, "EXT_texture_filter_anisotropic") \
    X(ElementIndexUint, "OES_element_index_uint") \
    X(RenderMipmap, "OES_fbo_render_mipmap") \
    X(StandardDerivatives, "OES_standard_derivatives") \
    X(TextureFloat, "OES_texture_float") \
    X(TextureFloatLinear, "OES_texture_float_linear") \
    X(TextureHalfFloat, "OES_texture_half_float") \
    X(TextureHalfFloatLinear, "OES_texture_half_float_linear") \
    X(VertexArrayObject, "OES_vertex_array_object") \
    X(ColorBufferFloat, "WEBGL_color_buffer_float") \
    X(CompressedPvrtc, "WEBGL_compressed_texture_pvrtc") \
    X(CompressedS3tc, "WEBGL_compressed_texture_s3tc") \
    X(DebugRendererInfo, "WEBGL_debug_renderer_info") \
    X(DebugShaders, "WEBGL_debug_shaders") \
    X(DepthTexture, "WEBGL_depth_texture") \
    X(LoseContext, "WEBGL_lose_context")

enum class Extension : u32 {
#define X(name, text) name,
    MH_WEBGL_EXTENSIONS(X)
#undef X
    Count,
};

constexpr u32 bit(Extension extension) { return 1u << static_cast<u32>(extension); }

}
