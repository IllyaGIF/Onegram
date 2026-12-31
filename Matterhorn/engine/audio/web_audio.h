#pragma once

#include "js/js.h"

namespace mh::audio {

bool installWebAudioAndMse(js::Context* context, js::Value platform);

}
