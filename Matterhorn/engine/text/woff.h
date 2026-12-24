#pragma once

#include "base/vector.h"

namespace mh::text {

inline constexpr usize kMaxDecodedFontSize = 48u << 20;

bool decodeWoff(const u8* data, usize size, Vector<u8, Pool::Font>& output);
bool decodeWoff2(const u8* data, usize size, Vector<u8, Pool::Font>& output);

}
