#pragma once

#include "js/js.h"

namespace mh::crypto {

bool installWebCrypto(js::Context* context, js::Value platform, bool secure);

}
