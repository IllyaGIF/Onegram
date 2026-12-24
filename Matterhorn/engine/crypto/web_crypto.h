#pragma once

struct JSContext;

namespace mh::crypto {

bool installWebCrypto(JSContext* context);

}
