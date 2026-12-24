#pragma once

#include <quickjs.h>

namespace mh::audio {

bool installWebAudioAndMse(JSContext* context, JSValueConst platform);

}
