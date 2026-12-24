#include "platform/entropy.h"

#include <errno.h>
#include <fcntl.h>
#include <unistd.h>

namespace mh::platform {

bool fillRandom(void* buffer, usize length)
{
    int descriptor;
    do {
        descriptor = open("/dev/urandom", O_RDONLY);
    } while (descriptor < 0 && errno == EINTR);
    if (descriptor < 0)
        return false;
    u8* cursor = static_cast<u8*>(buffer);
    usize remaining = length;
    while (remaining) {
        ssize_t got = read(descriptor, cursor, remaining);
        if (got < 0 && errno == EINTR)
            continue;
        if (got <= 0) {
            close(descriptor);
            return false;
        }
        cursor += got;
        remaining -= static_cast<usize>(got);
    }
    close(descriptor);
    return true;
}

}
