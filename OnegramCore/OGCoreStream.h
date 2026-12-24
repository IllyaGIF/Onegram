#ifndef OG_CORE_STREAM_H
#define OG_CORE_STREAM_H

#include <stddef.h>
#include <stdint.h>
#include <sys/types.h>

#ifdef __cplusplus
extern "C" {
#endif

enum {
    OGCoreStreamAgain = -2
};

typedef struct {
    void *context;
    ssize_t (*read)(void *context, uint8_t *bytes, size_t capacity);
    int (*write)(void *context, const uint8_t *bytes, size_t length);
    int (*pending)(void *context);
    int (*descriptor)(void *context);
    void (*close)(void *context);
} OGCoreStream;

#ifdef __cplusplus
}
#endif

#endif
