#pragma once

#include "base/compiler.h"

struct hb_face_t;

namespace mh::text {

enum class SpaceEffect : u8 { None, Kerning, Shaping };

SpaceEffect spaceEffectOf(hb_face_t* face, u32 spaceGlyph);

}
