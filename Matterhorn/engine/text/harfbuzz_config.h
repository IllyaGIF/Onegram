#ifndef MATTERHORN_HARFBUZZ_CONFIG_H
#define MATTERHORN_HARFBUZZ_CONFIG_H

#define HB_NO_MT
#define HB_DISABLE_DEPRECATED
#define HB_NDEBUG
#define HB_NO_ATEXIT
#define HB_NO_BUFFER_MESSAGE
#define HB_NO_BUFFER_SERIALIZE
#define HB_NO_BUFFER_VERIFY
#define HB_NO_DRAW
#define HB_NO_PAINT
#define HB_NO_ERRNO
#define HB_NO_FACE_COLLECT_UNICODES
#define HB_NO_GETENV
#define HB_NO_LAYOUT_FEATURE_PARAMS
#define HB_NO_LAYOUT_UNUSED
#define HB_NO_MATH
#define HB_NO_META
#define HB_NO_MMAP
#define HB_NO_OPEN
#define HB_NO_OT_FONT_GLYPH_NAMES
#define HB_NO_SETLOCALE
#define HB_NO_STYLE
#define HB_NO_SUBSET_LAYOUT

#define hb_malloc_impl matterhorn_hb_malloc
#define hb_calloc_impl matterhorn_hb_calloc
#define hb_realloc_impl matterhorn_hb_realloc
#define hb_free_impl matterhorn_hb_free

#endif
