#pragma once

#include "base/compiler.h"

#include <quickjs.h>

namespace mh::script {

JSValue encodeUtf8Buffer(JSContext* context, JSValueConst text);
JSValue decodeUtf8String(JSContext* context, const u8* data, usize size, bool fatal);

}
