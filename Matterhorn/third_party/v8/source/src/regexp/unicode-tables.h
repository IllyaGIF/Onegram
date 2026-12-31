#ifndef V8_REGEXP_UNICODE_TABLES_H_
#define V8_REGEXP_UNICODE_TABLES_H_

#include <cstdint>

namespace v8 {
namespace internal {

using UnicodeRangeCallback = void (*)(void* opaque, uint32_t from, uint32_t to);
using UnicodeStringCallback = void (*)(void* opaque, const uint32_t* text, int length);

struct UnicodeTables {
  bool (*property)(const char* name, const char* value, bool negate,
                   bool close_over_case, bool allow_strings, void* opaque,
                   UnicodeRangeCallback on_range,
                   UnicodeStringCallback on_string) = nullptr;
  void (*close_over_case)(const uint32_t* bounds, int length, void* opaque,
                          UnicodeRangeCallback on_range) = nullptr;
  uint32_t (*fold)(uint32_t character) = nullptr;
  uint32_t* (*normalize)(const uint32_t* text, int length, int form,
                         int* result_length) = nullptr;
  void (*release)(uint32_t* text) = nullptr;
};

inline UnicodeTables unicode_tables;

}  // namespace internal
}  // namespace v8

#endif  // V8_REGEXP_UNICODE_TABLES_H_
