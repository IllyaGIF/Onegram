#include "quickjs/quickjs.h"
#include "script/prelude.h"

#include <stdio.h>
#include <string.h>

struct Source {
    const char* name;
    const char* text;
};

static const char kWindowProxy[] =
#include "script/window_proxy.inc"
    ;
static const char kTrackLibrary[] =
#include "script/track_prelude.inc"
    ;
static const char kCacheLibrary[] =
#include "script/cache_prelude.inc"
    ;
static const char kAudioLibrary[] =
#include "audio/web_audio_prelude.inc"
    ;
static const char kCryptoLibrary[] =
#include "crypto/web_crypto_prelude.inc"
    ;
static const char kRealtimeLibrary[] =
#include "net/realtime_prelude.inc"
    ;
static const char kWasmLibrary[] =
#include "wasm/wasm_prelude.inc"
    ;
static const char kDeviceLibrary[] =
#include "device/device_prelude.inc"
#include "device/motion_prelude.inc"
#include "device/sensor_prelude.inc"
#include "device/notification_prelude.inc"
#include "device/library_prelude.inc"
    ;
static const char kGraphicsLibrary[] =
#include "webgl/webgl_library.inc"
    ;

static bool compile(JSContext* context, const Source& source)
{
    JSValue function = JS_Eval(context, source.text, strlen(source.text), source.name, JS_EVAL_TYPE_GLOBAL | JS_EVAL_FLAG_COMPILE_ONLY | JS_EVAL_FLAG_NATIVE_CODE);
    size_t size = 0;
    uint8_t* bytes = JS_IsException(function) ? nullptr : JS_WriteObject(context, &size, function, JS_WRITE_OBJ_BYTECODE);
    JS_FreeValue(context, function);
    if (!bytes) {
        JSValue error = JS_GetException(context);
        const char* message = JS_ToCString(context, error);
        fprintf(stderr, "%s: %s\n", source.name, message ? message : "Cannot serialize built-in script");
        JS_FreeCString(context, message);
        JS_FreeValue(context, error);
        return false;
    }
    printf("{ \"%s\", %zu,\n", source.name, size);
    for (size_t index = 0; index < size; ++index) {
        if (index % 64 == 0)
            putchar('"');
        printf("\\x%02x", bytes[index]);
        if (index % 64 == 63 || index + 1 == size)
            puts("\"");
    }
    puts("},");
    js_free(context, bytes);
    return true;
}

int main()
{
    const Source sources[] = {
        { "matterhorn:prelude", mh::script::kPrelude },
        { "matterhorn:streams", mh::script::kStreamLibrary },
        { "matterhorn:window-proxy", kWindowProxy },
        { "matterhorn:track", kTrackLibrary },
        { "<cache-storage>", kCacheLibrary },
        { "<webaudio-mse>", kAudioLibrary },
        { "<web-crypto>", kCryptoLibrary },
        { "<realtime-apis>", kRealtimeLibrary },
        { "<wasm-init>", kWasmLibrary },
        { "matterhorn:device", kDeviceLibrary },
        { "matterhorn:webgl", kGraphicsLibrary },
#include "intl/intl.inc"
    };
    JSRuntime* runtime = JS_NewRuntime();
    if (!runtime)
        return 1;
    JSContext* context = JS_NewContext(runtime);
    bool success = context != nullptr;
    if (context) {
        for (const auto& source : sources) {
            if (!compile(context, source)) {
                success = false;
                break;
            }
        }
        JS_FreeContext(context);
    }
    JS_FreeRuntime(runtime);
    return success && fflush(stdout) == 0 && !ferror(stdout) ? 0 : 1;
}
