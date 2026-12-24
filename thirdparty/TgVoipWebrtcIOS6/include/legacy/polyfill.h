#ifndef OG_LEGACY_POLYFILL_H
#define OG_LEGACY_POLYFILL_H

#include <utility>

#ifdef _LIBCPP_VERSION
#include <functional>
#include <memory>
#include <sstream>
#include <string>
#include <type_traits>
#else
#include "polyfill/traits.h"
#include "polyfill/pointers.h"
#include "polyfill/callable.h"
#endif

#endif
