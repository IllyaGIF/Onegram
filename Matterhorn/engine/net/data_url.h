#pragma once

#include "base/vector.h"
#include "net/url.h"

namespace mh::net {

struct DataUrlResult {
    Vector<char> mimeType;
    Vector<u8> body;
};

bool processDataUrl(const Url& url, DataUrlResult& result);

}
