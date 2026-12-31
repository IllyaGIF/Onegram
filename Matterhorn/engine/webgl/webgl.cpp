#include "webgl/webgl.h"

#include "base/memory.h"
#include "webgl/device.h"

#include <string.h>

namespace mh::webgl {

namespace {

constexpr char kLibrary[] =
#include "webgl/webgl_library.inc"
    ;

constexpr usize kChunkWords = 32u << 10;
constexpr i32 kPayloadFailed = -1;
constexpr i32 kSourceUnusable = -2;
constexpr i32 kSourceUnsafe = -3;
constexpr i32 kSourceScalable = -4;

enum Operation : int {
    kCreate,
    kRestore,
    kFit,
    kSubmit,
    kSync,
    kPresent,
    kPace,
    kCapture,
    kStore,
    kStoreText,
    kStoreImage,
    kStorePixels,
    kOperationCount,
};

constexpr const char* kOperationNames[kOperationCount] = {
    "create", "restore", "fit", "submit", "sync", "present", "pace", "capture", "store", "text", "image", "pixels",
};

constexpr const char* kCommandNames[] = {
#define X(name, words) #name,
    MH_WEBGL_COMMANDS(X)
#undef X
};

constexpr const char* kExtensionNames[] = {
#define X(name, text) text,
    MH_WEBGL_EXTENSIONS(X)
#undef X
};

class Chunk {
public:
    static Ref<Chunk> create()
    {
        void* const storage = memory::tryAllocate(Pool::Script, sizeof(Chunk));
        return storage ? Ref<Chunk>::adopt(constructAt<Chunk>(storage)) : Ref<Chunk>();
    }
    static void destroy(Chunk* chunk) { memory::deallocate(Pool::Script, chunk, sizeof(Chunk)); }

    AtomicRefCount refCount { 1 };
    u32 words[kChunkWords];
};

struct Handle {
    explicit Handle(const js::Context* context);
    ~Handle();
    Handle(const Handle&) = delete;
    Handle& operator=(const Handle&) = delete;

    const js::Context* const owner;
    Ref<Channel> channel;
    Ref<Chunk> chunk;
    Vector<Payload, Pool::Script> payloads;
};

const Host* s_host { nullptr };

struct HandleRegistry {
    platform::Mutex mutex;
    Vector<Handle*, Pool::Script> handles;
};

HandleRegistry& registry()
{
    static HandleRegistry* const shared = constructAt<HandleRegistry>(memory::allocate(Pool::Script, sizeof(HandleRegistry)));
    return *shared;
}

Handle::Handle(const js::Context* context)
    : owner(context)
{
    HandleRegistry& shared = registry();
    platform::MutexLocker locker(shared.mutex);
    shared.handles.push(this);
}

Handle::~Handle()
{
    {
        HandleRegistry& shared = registry();
        platform::MutexLocker locker(shared.mutex);
        for (usize index = 0; index < shared.handles.size(); ++index) {
            if (shared.handles[index] == this) {
                shared.handles[index] = shared.handles.last();
                shared.handles.resize(shared.handles.size() - 1);
                break;
            }
        }
    }
    if (channel)
        channel->close();
}

struct FrameRecipe {
    Ref<Channel> channel;
    u32 serial;
};

js::Value resultValue(js::Context* context, const Result& result)
{
    const auto numbers = [&](bool booleans) {
        js::Value array = js::newArray(context);
        for (usize index = 0; index < result.numbers.size(); ++index)
            js::setElement(context, array, static_cast<u32>(index), booleans ? js::newBool(context, result.numbers[index] != 0) : js::newFloat64(context, result.numbers[index]));
        return array;
    };
    switch (result.kind) {
    case Result::Kind::Null: return js::kNull;
    case Result::Kind::Boolean: return js::newBool(context, result.numbers[0] != 0);
    case Result::Kind::Number: return js::newFloat64(context, result.numbers[0]);
    case Result::Kind::Booleans: return result.numbers.size() == 1 ? js::newBool(context, result.numbers[0] != 0) : numbers(true);
    case Result::Kind::Numbers: return numbers(false);
    case Result::Kind::Text: return js::newStringLen(context, result.text.data(), result.text.size());
    case Result::Kind::Interface: {
        js::Value response = js::newArray(context);
        js::setElement(context, response, 0, numbers(false));
        js::setElement(context, response, 1, js::newStringLen(context, result.text.data(), result.text.size()));
        return response;
    }
    }
    return js::kNull;
}

bool takeCommands(js::Context* context, Handle& handle, js::Value count, Task& task)
{
    u32 words = 0;
    if (js::toUint32(context, &words, count) < 0)
        return false;
    if (words > kChunkWords) {
        js::throwRangeError(context, "Invalid graphics command length");
        return false;
    }
    task.words.append(handle.chunk->words, words);
    task.payloads = move(handle.payloads);
    handle.payloads = {};
    return true;
}

bool readDimensions(js::Context* context, js::Value* arguments, u32& width, u32& height)
{
    return js::toUint32(context, &width, arguments[0]) >= 0 && js::toUint32(context, &height, arguments[1]) >= 0;
}

js::Value createContext(js::Context* context, js::Value* arguments)
{
    u32 width = 0, height = 0;
    if (!readDimensions(context, arguments, width, height))
        return js::kException;
    const auto flag = [&](const char* name) { return js::toBool(context, js::property(context, arguments[2], name)) > 0; };
    const DrawingBufferOptions options { flag("alpha"), flag("depth"), flag("stencil"), flag("antialias"), flag("premultipliedAlpha"), flag("preserveDrawingBuffer") };
    Ref<Chunk> chunk = Chunk::create();
    if (!chunk)
        return js::kNull;
    js::Value object = js::newObjectOfClass(context, js::kNull, s_host->classId(context));
    if (js::isException(object))
        return object;
    auto* const handle = constructAt<Handle>(memory::allocate(Pool::Script, sizeof(Handle)), context);
    handle->channel = Channel::create(options);
    handle->chunk = chunk;
    js::setOpaque(object, handle);
    if (!handle->channel->open(width, height))
        return js::kNull;
    const Limits& limits = handle->channel->limits();
    js::Value created = js::newObject(context), values = js::newObject(context);
    const auto number = [&](js::Value target, const char* name, i32 value) { js::setProperty(context, target, name, js::newInt32(context, value)); };
    number(values, "attributes", limits.shader.vertexAttributes);
    number(values, "units", limits.shader.combinedTextureUnits);
    number(values, "samples", static_cast<i32>(handle->channel->samples()));
    number(created, "extensions", static_cast<i32>(limits.extensions));
    js::setProperty(context, created, "handle", object);
    js::setProperty(context, created, "limits", values);
    const auto release = [](void* opaque, void*) { Ref<Chunk>::adopt(static_cast<Chunk*>(opaque)).reset(); };
    auto* const bytes = reinterpret_cast<u8*>(chunk->words);
    js::setProperty(context, created, "chunk", js::newArrayBuffer(context, bytes, sizeof(chunk->words), release, chunk.leak()));
    return created;
}

Ref<image::Image> frameImage(Channel& channel, const Ref<image::LiveSurface>& surface, u32 width, u32 height)
{
    auto* const recipe = constructAt<FrameRecipe>(memory::allocate(Pool::Raster, sizeof(FrameRecipe)));
    recipe->channel = Ref<Channel>::retain(&channel);
    recipe->serial = channel.lastFrame();
    const auto paint = [](void* opaque, image::Bitmap& bitmap) {
        const auto& source = *static_cast<FrameRecipe*>(opaque);
        return source.channel->copyFrame(source.serial, bitmap.width, bitmap.height, bitmap.pixels);
    };
    const auto release = [](void* opaque) {
        destroyAt(static_cast<FrameRecipe*>(opaque));
        memory::deallocate(Pool::Raster, opaque, sizeof(FrameRecipe));
    };
    Ref<image::Image> image = image::Image::createFromRecipe(width, height, { paint, release, recipe });
    image->setOriginClean(true);
    image->setLiveSurface(surface);
    return image;
}

i32 storeBytes(Handle& handle, const u8* bytes, usize size, u32 width = 0, u32 height = 0)
{
    Payload payload;
    if (size) {
        payload.bytes = static_cast<u8*>(memory::tryAllocateSized(Pool::Script, size));
        if (!payload.bytes)
            return kPayloadFailed;
        memcpy(payload.bytes, bytes, size);
    }
    payload.size = size;
    payload.width = width;
    payload.height = height;
    handle.payloads.push(move(payload));
    return static_cast<i32>(handle.payloads.size() - 1);
}

js::Value storeView(js::Context* context, Handle& handle, js::Value* arguments)
{
    usize length = 0;
    const u8* const bytes = js::bufferSource(context, &length, arguments[1], false);
    double offset = 0, size = 0;
    if (js::hasException(context) || js::toFloat64(context, &offset, arguments[2]) < 0 || js::toFloat64(context, &size, arguments[3]) < 0)
        return js::kException;
    if (!(offset >= 0) || !(size >= 0) || offset + size > static_cast<double>(length))
        return js::throwRangeError(context, "Invalid graphics data range");
    return js::newInt32(context, storeBytes(handle, bytes + static_cast<usize>(offset), static_cast<usize>(size)));
}

js::Value storePixels(js::Context* context, Handle& handle, js::Value* arguments)
{
    u32 width = 0, height = 0;
    usize length = 0;
    const u8* const bytes = js::bufferSource(context, &length, arguments[1], false);
    if (js::hasException(context) || !readDimensions(context, arguments + 2, width, height))
        return js::kException;
    if (!width || !height || static_cast<u64>(width) * height * 4 != length)
        return js::newInt32(context, kSourceUnusable);
    const i32 payload = storeBytes(handle, bytes, length, width, height);
    u32 alpha = 0;
    if (js::toUint32(context, &alpha, arguments[4]) < 0)
        return js::kException;
    if (payload >= 0)
        handle.payloads[static_cast<usize>(payload)].bitmapAlpha = alpha == 2 ? BitmapAlpha::Premultiplied : alpha ? BitmapAlpha::Straight : BitmapAlpha::Unpacked;
    return js::newInt32(context, payload);
}

js::Value storeImage(js::Context* context, Handle& handle, js::Value* arguments)
{
    image::Image* const image = s_host->source(context, arguments[1]);
    if (!image || !image->isDecodable() || !image->info().width || !image->info().height)
        return js::newInt32(context, kSourceUnusable);
    if (!image->originClean())
        return js::newInt32(context, kSourceUnsafe);
    Payload payload;
    payload.image = Ref<image::Image>::retain(image);
    if (image->info().format == image::ImageFormat::Svg) {
        u32 width = 0, height = 0;
        if (js::isUndefined(arguments[2]))
            return js::newInt32(context, kSourceScalable);
        if (!readDimensions(context, arguments + 2, width, height))
            return js::kException;
        payload.image = s_host->pixels(context, *image, width, height);
        if (!payload.image)
            return js::newInt32(context, kSourceUnusable);
    }
    handle.payloads.push(move(payload));
    return js::newInt32(context, static_cast<i32>(handle.payloads.size() - 1));
}

js::Value execute(js::Context* context, Handle& handle, js::Value* arguments, int operation)
{
    Channel& channel = *handle.channel;
    Task task;
    if (!takeCommands(context, handle, arguments[1], task))
        return js::kException;
    if (operation == kSubmit) {
        if (!task.words.isEmpty())
            channel.submit(move(task));
        return js::newBool(context, channel.isLost());
    }
    if (operation == kPresent) {
        u32 width = 0, height = 0;
        if (!readDimensions(context, arguments + 3, width, height))
            return js::kException;
        const Ref<image::LiveSurface> surface = channel.present(move(task), width, height);
        s_host->present(context, arguments[2], frameImage(channel, surface, width, height));
        return js::newBool(context, channel.isLost());
    }
    if (operation == kCapture)
        task.kind = Task::Kind::Capture;
    if (!js::isUndefined(arguments[2])) {
        task.destination = js::bufferSource(context, &task.destinationSize, arguments[2], true);
        if (js::hasException(context))
            return js::kException;
    }
    if (!channel.complete(move(task)))
        return js::kNull;
    return resultValue(context, channel.result());
}

js::Value callNative(js::Context* context, js::Value, int count, js::Value* arguments, int operation)
{
    constexpr int kMinimumArguments[kOperationCount] = { 3, 3, 3, 2, 3, 5, 1, 3, 4, 2, 4, 5 };
    if (count < kMinimumArguments[operation])
        return js::throwTypeError(context, "Invalid graphics call");
    if (operation == kCreate)
        return createContext(context, arguments);
    auto* const handle = static_cast<Handle*>(js::opaque(arguments[0], s_host->classId(context)));
    if (!handle)
        return js::throwTypeError(context, "Invalid graphics context");
    u32 width = 0, height = 0;
    switch (operation) {
    case kRestore:
        if (!readDimensions(context, arguments + 1, width, height))
            return js::kException;
        handle->payloads.clear();
        return js::newBool(context, handle->channel->restore(width, height));
    case kFit: {
        if (!readDimensions(context, arguments + 1, width, height))
            return js::kException;
        fitDrawingBuffer(handle->channel->limits(), width, height);
        const js::Value dimensions[] { js::newUint32(context, width), js::newUint32(context, height) };
        return js::newArrayFrom(context, 2, dimensions);
    }
    case kPace:
        paceFrames();
        return js::kUndefined;
    case kStore:
        return storeView(context, *handle, arguments);
    case kStoreText: {
        usize length = 0;
        const char* const text = js::toCStringLen(context, &length, arguments[1]);
        if (!text)
            return js::kException;
        const i32 payload = storeBytes(*handle, reinterpret_cast<const u8*>(text), length);
        js::freeCString(context, text);
        return js::newInt32(context, payload);
    }
    case kStoreImage:
        return storeImage(context, *handle, arguments);
    case kStorePixels:
        return storePixels(context, *handle, arguments);
    default:
        return execute(context, *handle, arguments, operation);
    }
}

}

js::ClassId registerClass(js::Runtime* runtime)
{
    return js::newClass(runtime, { "GraphicsContext", [](js::Runtime*, void* opaque) {
        auto* const handle = static_cast<Handle*>(opaque);
        if (!handle)
            return;
        destroyAt(handle);
        memory::deallocate(Pool::Script, handle, sizeof(Handle));
    } });
}

js::Value createLibrary(js::Context* context, const Host& host, js::Value platform)
{
    s_host = &host;
    js::Value native = js::newObject(context), commands = js::newObject(context), extensions = js::newArray(context);
    for (int operation = 0; operation < kOperationCount; ++operation)
        js::setProperty(context, native, kOperationNames[operation], js::newFunctionMagic(context, &callNative, kOperationNames[operation], 0, operation));
    for (u32 command = 0; command < static_cast<u32>(Command::Count); ++command)
        js::setProperty(context, commands, kCommandNames[command], js::newUint32(context, command));
    for (u32 extension = 0; extension < static_cast<u32>(Extension::Count); ++extension)
        js::setElement(context, extensions, extension, js::newString(context, kExtensionNames[extension]));
    js::setProperty(context, native, "commands", commands);
    js::setProperty(context, native, "extensions", extensions);
    js::Value install = js::evaluate(context, kLibrary, sizeof(kLibrary) - 1, "matterhorn:webgl", true);
    if (js::isException(install))
        return install;
    js::Value arguments[] { native, platform };
    return js::call(context, install, js::kUndefined, 2, arguments);
}

void destroyContexts(const js::Context* owner)
{
    HandleRegistry& shared = registry();
    platform::MutexLocker locker(shared.mutex);
    for (Handle* handle : shared.handles) {
        if (handle->owner == owner)
            handle->channel->close();
    }
}

bool isAvailable() { return displayAvailable(); }

}
