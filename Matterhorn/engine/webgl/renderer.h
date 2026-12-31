#pragma once

#include "image/image.h"
#include "webgl/commands.h"
#include "webgl/display.h"
#include "webgl/drawing_buffer.h"
#include "webgl/live_output.h"
#include "webgl/pixels.h"
#include "webgl/resources.h"

namespace mh::webgl {

enum class BitmapAlpha : u8 { Unpacked, Straight, Premultiplied };

struct Payload {
    Payload() = default;
    Payload(Payload&&);
    Payload& operator=(Payload&&);
    ~Payload();

    StringView text() const { return { reinterpret_cast<const char*>(bytes), size }; }

    u8* bytes { nullptr };
    usize size { 0 };
    Ref<image::Image> image;
    u32 width { 0 };
    u32 height { 0 };
    BitmapAlpha bitmapAlpha { BitmapAlpha::Unpacked };
};

struct Result {
    enum class Kind : u8 { Null, Boolean, Number, Booleans, Numbers, Text, Interface };

    void clear();
    void set(bool value);
    void set(double value);
    void setText(StringView value);

    Kind kind { Kind::Null };
    Vector<double, Pool::Script> numbers;
    Vector<char, Pool::Script> text;
};

struct Limits {
    ShaderLimits shader;
    i32 textureSize { 2048 };
    i32 cubeSize { 2048 };
    i32 renderbufferSize { 2048 };
    i32 viewport[2] {};
    float pointSizes[2] {};
    float lineWidths[2] {};
    float anisotropy { 1 };
    u32 extensions { 0 };
    u32 levels { 0 };
    u32 cubeLevels { 0 };
};

inline constexpr double kMaximumDrawingArea = 4 << 20;

void fitDrawingBuffer(const Limits& limits, u32& width, u32& height);

class MemoryMeter {
public:
    MemoryMeter() = default;
    ~MemoryMeter() { set(0); }
    MemoryMeter(const MemoryMeter&) = delete;
    MemoryMeter& operator=(const MemoryMeter&) = delete;

    void set(usize bytes)
    {
        s_total = s_total - m_bytes + bytes;
        m_bytes = bytes;
    }
    void add(usize bytes) { set(m_bytes + bytes); }
    void remove(usize bytes) { set(m_bytes - min(bytes, m_bytes)); }
    static usize total() { return s_total; }

private:
    static inline usize s_total = 0;
    usize m_bytes { 0 };
};

class Renderer {
public:
    Renderer(const DrawingBufferOptions& options, const Ref<FrameStore>& frames);
    ~Renderer();

    bool initialize(u32 width, u32 height);
    bool execute(const u32* words, usize count, Vector<Payload, Pool::Script>& payloads);
    void setDestination(u8* bytes, usize size);
    bool isLost() const { return !m_display; }
    u32 samples() const { return m_drawing.samples(); }
    void lose();
    void capture();
    void present(u32 serial, const Ref<image::LiveSurface>& surface);
    void deliverFrame();
    void refreshOutput();
    LiveOutput& output() { return m_output; }
    bool makeCurrent() { return m_display && m_display->makeCurrent(); }

    const Limits& limits() const { return m_limits; }
    Result& result() { return m_result; }

private:
    struct Unit {
        Ref<Texture> flat;
        Ref<Texture> cube;
    };

    struct StencilSide {
        GLenum function { GL_ALWAYS };
        i32 reference { 0 };
        u32 compareMask { ~0u };
        u32 writeMask { ~0u };
        GLenum fail { GL_KEEP };
        GLenum depthFail { GL_KEEP };
        GLenum pass { GL_KEEP };
    };

    struct State {
        float blendColor[4] {};
        GLenum blendEquations[2] { GL_FUNC_ADD, GL_FUNC_ADD };
        GLenum blendFactors[4] { GL_ONE, GL_ZERO, GL_ONE, GL_ZERO };
        float clearColor[4] {};
        float clearDepth { 1 };
        i32 clearStencil { 0 };
        bool colorMask[4] { true, true, true, true };
        bool depthMask { true };
        GLenum depthFunction { GL_LESS };
        float depthRange[2] { 0, 1 };
        GLenum cullFace { GL_BACK };
        GLenum frontFace { GL_CCW };
        GLenum mipmapHint { GL_DONT_CARE };
        GLenum derivativeHint { GL_DONT_CARE };
        float lineWidth { 1 };
        float polygonOffset[2] {};
        float sampleCoverage { 1 };
        bool sampleInvert { false };
        i32 scissor[4] {};
        i32 viewport[4] {};
        StencilSide stencil[2];
        float attributes[kMaximumAttributes][4];
        u32 capabilities { 0 };
        u32 packAlignment { 4 };
        PixelRules unpack;
        GLenum colorSpaceConversion { kBrowserDefault };
    };

    struct DriverAttribute {
        Ref<Buffer> buffer;
        GLint size { 0 };
        GLenum type { 0 };
        bool normalized { false };
        bool enabled { false };
        u32 stride { 0 };
        u32 offset { 0 };
        u32 divisor { 0 };
    };

    struct ReadTarget {
        u32 width;
        u32 height;
        GLenum format;
        GLenum type;
    };

    class InternalState;

    void readLimits();
    void readExtensions();
    void resetState();
    void releaseObjects();

    void fail(GLenum error);
    bool hasExtension(Extension extension) const { return m_enabledExtensions & bit(extension); }
    bool allocationFailed();
    bool allocateDrawingBuffer(u32 width, u32 height);
    bool reserveMemory(usize bytes, usize replaced);
    void runQuery(Command command, const u32* words);
    void runCommand(Command command, const u32* words, Vector<Payload, Pool::Script>& payloads);

    void setCapability(GLenum capability, bool enabled);
    u32 capabilityBit(GLenum capability) const;
    void blendEquation(GLenum color, GLenum alpha);
    void blendFunction(GLenum sourceColor, GLenum targetColor, GLenum sourceAlpha, GLenum targetAlpha);
    void applyColorMask();
    void applyDepthStencil();
    void stencilFunction(GLenum face, GLenum function, i32 reference, u32 mask);
    void stencilMask(GLenum face, u32 mask);
    void stencilOperation(GLenum face, GLenum fail, GLenum depthFail, GLenum pass);
    void pixelStore(GLenum name, i32 value);
    void hint(GLenum target, GLenum mode);
    void setViewport(i32 x, i32 y, i32 width, i32 height);
    void setScissor(i32 x, i32 y, i32 width, i32 height);

    void bufferData(GLenum target, i32 size, GLenum usage, const Payload* data);
    void bufferSubData(GLenum target, i32 offset, const Payload& data);
    Buffer* boundBuffer(GLenum target) const;
    void bindDriverBuffer(GLenum target, GLuint name);
    void deleteBuffer(u32 id);

    void activateUnit(u32 unit);
    void bindDriverTexture(u32 unit, bool cube, GLuint name);
    Texture* boundTexture(GLenum target);
    Texture* textureForUpload(GLenum target, u32& face);
    bool checkLevel(GLenum target, i32 level, i32 width, i32 height);
    bool checkFormat(GLenum format, GLenum type);
    void texImage(const u32* words, Payload* payload);
    void texSubImage(const u32* words, Payload* payload);
    void compressedTexImage(const u32* words, const Payload& payload);
    void compressedTexSubImage(const u32* words, const Payload& payload);
    void copyTexImage(const u32* words);
    void copyTexSubImage(const u32* words);
    void generateMipmap(GLenum target);
    void texParameter(GLenum target, GLenum name, float value);
    void deleteTexture(u32 id);
    const u8* prepareUpload(Payload& payload, u32 width, u32 height, GLenum format, GLenum type, bool& valid);
    bool payloadDimensions(Payload& payload, i32& width, i32& height);
    void uploadZeros(GLenum target, u32 level, u32 width, u32 height, GLenum format, GLenum type);
    void levelChanged(Texture& texture);
    usize compressedBytes(GLenum format, u32 width, u32 height) const;
    bool compressedFormatAllowed(GLenum format) const;
    GLuint blackTexture(bool cube);

    void renderbufferStorage(GLenum format, i32 width, i32 height);
    void deleteRenderbuffer(u32 id);
    void bindFramebuffer(u32 id);
    void deleteFramebuffer(u32 id);
    void framebufferRenderbuffer(GLenum attachment, GLenum target, u32 id);
    void framebufferTexture(GLenum attachment, GLenum target, u32 id, i32 level);
    void applyAttachment(GLenum point, const Attachment& attachment);
    GLenum framebufferStatus();
    GLenum computeFramebufferStatus(Framebuffer& framebuffer);
    GLenum attachmentStatus(const Attachment& attachment, GLenum point) const;
    bool prepareTarget();
    bool readTarget(ReadTarget& target);
    void bindForReading();
    void bindForDrawing();
    void clearDrawingBufferIfNeeded(GLbitfield coveredByClear);
    void clear(GLbitfield mask);
    void readPixels(const u32* words);
    void resize(u32 width, u32 height);
    void readFrame(u8* output);
    void readColor(u8* output);
    bool updateOutput(const Ref<image::LiveSurface>& surface);
    void releaseOutput();
    bool showFrame(u32 backdrop);

    void shaderSource(u32 id, const Payload& payload);
    void compile(u32 id);
    void link(u32 id);
    bool linkDriver(Program& program);
    void collectInterface(Program& program);
    void useProgram(u32 id);
    void validate(u32 id);
    void deleteProgram(u32 id);
    void uniformNumbers(const u32* words, bool integers);
    void uniformMatrices(const u32* words);
    ActiveUniform* uniformForWrite(u32 index, u32 element, u32& count);

    void attributePointer(const u32* words);
    void setAttributeEnabled(u32 index, bool enabled);
    bool supplyVertices(u32 count);
    bool cullsEverything(GLenum mode) const;
    bool prepareDraw(GLenum mode);
    bool prepareTextures();
    bool prepareAttributes();
    bool stencilSidesMatch() const;
    bool checkVertices(u32 end, i32 instances);
    void drawArrays(GLenum mode, i32 first, i32 count, i32 instances);
    void drawElements(GLenum mode, i32 count, GLenum type, i32 offset, i32 instances);

    void getParameter(GLenum name);
    void getUniform(u32 programId, u32 index, u32 element);
    void getInterface(u32 programId);
    void getPrecision(GLenum shader, GLenum precision);
    void getVertexAttribute(u32 index, GLenum name);
    void getTexParameter(GLenum target, GLenum name);
    void getRenderbufferParameter(GLenum name);
    void getFramebufferParameter(GLenum attachment, GLenum name);
    void setNumbers(const float* values, u32 count);
    void setNumbers(const i32* values, u32 count);

    const DrawingBufferOptions m_options;
    Display* m_display { nullptr };
    DrawingBuffer m_drawing;
    LiveOutput m_output;
    Ref<FrameStore> m_frames;
    Limits m_limits;
    Result m_result;
    State m_state;
    u32 m_errors { 0 };
    u32 m_enabledExtensions { 0 };
    MemoryMeter m_usedMemory;
    usize m_budget { 0 };
    u8* m_destination { nullptr };
    usize m_destinationSize { 0 };

    Table<Buffer> m_buffers;
    Table<Texture> m_textures;
    Table<Renderbuffer> m_renderbuffers;
    Table<Framebuffer> m_framebuffers;
    Table<Shader> m_shaders;
    Table<Program> m_programs;
    Table<VertexArray> m_vertexArrays;

    Ref<Buffer> m_arrayBuffer;
    Ref<Renderbuffer> m_renderbuffer;
    Ref<Framebuffer> m_framebuffer;
    Ref<Program> m_program;
    Ref<VertexArray> m_defaultVertexArray;
    Ref<VertexArray> m_vertexArray;
    Unit m_units[kMaximumTextureUnits];
    u32 m_unit { 0 };

    GLuint m_driverArrayBuffer { 0 };
    GLuint m_driverElementBuffer { 0 };
    u32 m_driverUnit { 0 };
    GLuint m_driverTextures[kMaximumTextureUnits][2] {};
    DriverAttribute m_driverAttributes[kMaximumAttributes];
    GLuint m_driverProgram { 0 };
    GLuint m_blackTextures[2] {};
    GLuint m_placeholderBuffer { 0 };
    u32 m_placeholderVertices { 0 };
    Vector<u8, Pool::Script> m_scratch;

    void (*m_vertexDivisor)(GLuint, GLuint) { nullptr };
    void (*m_drawArraysInstanced)(GLenum, GLint, GLsizei, GLsizei) { nullptr };
    void (*m_drawElementsInstanced)(GLenum, GLsizei, GLenum, const void*, GLsizei) { nullptr };

    u32 m_storageVersion { 1 };
    u32 m_vertexLimit { 0 };
    u32 m_instanceLimit { 0 };
    bool m_attributesDirty { true };
    bool m_texturesDirty { true };
    bool m_texturesValid { true };
    bool m_attributesValid { true };
    bool m_needsClear { true };
    bool m_frameDirty { false };
};

}
