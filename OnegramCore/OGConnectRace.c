#include "OGConnectRace.h"

#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <stdint.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>

enum {
    OGConnectRaceWidth = 64,
    OGConnectRacePoll = 100
};

typedef struct {
    size_t entry;
    int64_t started;
} OGConnectRaceSlot;

static int64_t OGConnectRaceClock(void)
{
    struct timeval now;
    gettimeofday(&now, NULL);
    return (int64_t)now.tv_sec * 1000 + now.tv_usec / 1000;
}

static int OGConnectRaceOpen(const OGCoreSocketAddress *address, int *connected)
{
    int descriptor = socket(address->storage.ss_family, SOCK_STREAM, 0);
    int flags = descriptor < 0 ? -1 : fcntl(descriptor, F_GETFL, 0);
    *connected = 0;
    if (flags >= 0 && fcntl(descriptor, F_SETFL, flags | O_NONBLOCK) == 0) {
        *connected = connect(descriptor, (const struct sockaddr *)&address->storage, address->length) == 0;
        if (*connected || errno == EINPROGRESS) return descriptor;
    }
    if (descriptor >= 0) close(descriptor);
    return -1;
}

static int OGConnectRaceSucceeded(int descriptor)
{
    int failure = 0;
    socklen_t length = sizeof(failure);
    return getsockopt(descriptor, SOL_SOCKET, SO_ERROR, &failure, &length) == 0 && failure == 0;
}

void OGConnectRace(OGConnectRaceEntry *entries, size_t count, int timeoutMilliseconds, int (*cancelled)(void *context), void *context)
{
    struct pollfd items[OGConnectRaceWidth];
    OGConnectRaceSlot slots[OGConnectRaceWidth];
    size_t next = 0;
    nfds_t active = 0;
    for (size_t index = 0; index < count; index++) entries[index].milliseconds = OGConnectRaceNoAnswer;
    while ((next < count || active) && !(cancelled && cancelled(context))) {
        while (next < count && active < OGConnectRaceWidth) {
            size_t entry = next++;
            int connected = 0;
            int64_t started = OGConnectRaceClock();
            int descriptor = entries[entry].address.length ? OGConnectRaceOpen(&entries[entry].address, &connected) : -1;
            if (descriptor < 0) continue;
            if (connected) {
                entries[entry].milliseconds = (int)(OGConnectRaceClock() - started);
                close(descriptor);
                continue;
            }
            items[active] = (struct pollfd){descriptor, POLLOUT, 0};
            slots[active++] = (OGConnectRaceSlot){entry, started};
        }
        if (!active) continue;
        if (poll(items, active, OGConnectRacePoll) < 0 && errno != EINTR) break;
        int64_t now = OGConnectRaceClock();
        for (nfds_t index = active; index-- > 0;) {
            int64_t elapsed = now - slots[index].started;
            if (!items[index].revents && elapsed >= 0 && elapsed < timeoutMilliseconds) continue;
            if (items[index].revents && OGConnectRaceSucceeded(items[index].fd))
                entries[slots[index].entry].milliseconds = elapsed < 0 ? 0 : (int)elapsed;
            close(items[index].fd);
            active--;
            items[index] = items[active];
            slots[index] = slots[active];
        }
    }
    for (nfds_t index = 0; index < active; index++) close(items[index].fd);
}
