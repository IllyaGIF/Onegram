#pragma once

#ifdef __APPLE__
#include <OpenGLES/ES2/gl.h>
#include <OpenGLES/ES2/glext.h>
#else
#include <GLES2/gl2.h>
#include <GLES2/gl2ext.h>
#endif

namespace mh::webgl {

inline constexpr GLenum kContextLost = 0x9242;
inline constexpr GLenum kUnpackFlipY = 0x9240;
inline constexpr GLenum kUnpackPremultiplyAlpha = 0x9241;
inline constexpr GLenum kUnpackColorSpaceConversion = 0x9243;
inline constexpr GLenum kBrowserDefault = 0x9244;
inline constexpr GLenum kDepthStencil = 0x84f9;
inline constexpr GLenum kDepthStencilAttachment = 0x821a;
inline constexpr GLenum kDepth24Stencil8 = 0x88f0;
inline constexpr GLenum kUnsignedInt248 = 0x84fa;
inline constexpr GLenum kHalfFloat = 0x8d61;
inline constexpr GLenum kRgba8 = 0x8058;
inline constexpr GLenum kRgb8 = 0x8051;
inline constexpr GLenum kRgba16f = 0x881a;
inline constexpr GLenum kRgb16f = 0x881b;
inline constexpr GLenum kRgba32f = 0x8814;
inline constexpr GLenum kSrgb = 0x8c40;
inline constexpr GLenum kSrgbAlpha = 0x8c42;
inline constexpr GLenum kSrgb8Alpha8 = 0x8c43;
inline constexpr GLenum kReadFramebuffer = 0x8ca8;
inline constexpr GLenum kDrawFramebuffer = 0x8ca9;
inline constexpr GLenum kMinimum = 0x8007;
inline constexpr GLenum kMaximum = 0x8008;
inline constexpr GLenum kMaximumAnisotropy = 0x84ff;
inline constexpr GLenum kTextureAnisotropy = 0x84fe;
inline constexpr GLenum kDerivativeHint = 0x8b8b;
inline constexpr GLenum kVertexArrayBinding = 0x85b5;
inline constexpr GLenum kAttributeDivisor = 0x88fe;
inline constexpr GLenum kUnmaskedVendor = 0x9245;
inline constexpr GLenum kUnmaskedRenderer = 0x9246;

}
