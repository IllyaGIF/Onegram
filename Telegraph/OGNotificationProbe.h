#import <Foundation/Foundation.h>
#import <stdarg.h>
#import <sys/time.h>
#import <sys/stat.h>
#import <fcntl.h>
#import <limits.h>
#import <stdio.h>
#import <time.h>
#import <unistd.h>
#import "../OnegramPlatform/OGPlatformVersion.h"

#define OG_COMPAT_PROBE_ENABLED 0


#if OG_COMPAT_PROBE_ENABLED
static inline NSString *OGCompatProbeLogPath()
{
    NSArray *roots = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, true);
    NSString *root = roots.count == 0 ? NSTemporaryDirectory() : [roots objectAtIndex:0];
    return [root stringByAppendingPathComponent:@"ios6-notification-probe.log"];
}

static inline NSString *OGCompatProbeFlatten(NSString *text)
{
    text = [text stringByReplacingOccurrencesOfString:@"\n" withString:@"\\n"];
    return [text stringByReplacingOccurrencesOfString:@"\r" withString:@"\\r"];
}

static inline NSString *OGCompatProbeTimestamp()
{
    struct timeval now;
    gettimeofday(&now, NULL);
    struct tm broken;
    localtime_r(&now.tv_sec, &broken);
    char clock[32] = {0};
    strftime(clock, sizeof(clock), "%Y-%m-%d %H:%M:%S", &broken);
    return [NSString stringWithFormat:@"%s.%03d", clock, (int)(now.tv_usec / 1000)];
}

static inline void OGCompatProbeAppend(NSData *data)
{
    @synchronized([NSFileManager class])
    {
        const char *path = [OGCompatProbeLogPath() fileSystemRepresentation];
        struct stat status;
        if (stat(path, &status) == 0 && status.st_size > 256 * 1024)
        {
            char rotatedPath[PATH_MAX];
            if (snprintf(rotatedPath, sizeof(rotatedPath), "%s.previous", path) < (int)sizeof(rotatedPath))
                rename(path, rotatedPath);
        }

        int descriptor = open(path, O_WRONLY | O_CREAT | O_APPEND, 0644);
        if (descriptor < 0)
            return;

        const uint8_t *bytes = (const uint8_t *)[data bytes];
        size_t remaining = [data length];
        while (remaining != 0)
        {
            ssize_t written = write(descriptor, bytes, remaining);
            if (written <= 0)
                break;
            bytes += written;
            remaining -= (size_t)written;
        }
        fsync(descriptor);
        close(descriptor);
    }
}

static inline void OGCompatProbeWrite(NSString *stage, NSString *format, ...) __attribute__((format(__NSString__, 2, 3)));

static inline void OGCompatProbeWrite(NSString *stage, NSString *format, ...)
{
    if (stage.length == 0)
        return;

    @autoreleasepool
    {
        @try
        {
            NSString *details = @"";
            if (format != nil)
            {
                va_list arguments;
                va_start(arguments, format);
                NSString *rendered = [[NSString alloc] initWithFormat:format arguments:arguments];
                va_end(arguments);
                details = rendered ?: @"";
#if !__has_feature(objc_arc)
                [rendered autorelease];
#endif
            }

            NSString *line = [NSString stringWithFormat:@"%@ pid=%d up=%.1f %@ %@\n", OGCompatProbeTimestamp(), getpid(), OGPlatformSystemUptime(), stage, OGCompatProbeFlatten(details)];
            NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
            if (data.length == 0)
                return;

            OGCompatProbeAppend(data);
        }
        @catch (__unused NSException *exception)
        {
        }
    }
}

#define OGCompatProbe(...) OGCompatProbeWrite(__VA_ARGS__)
#else
#define OGCompatProbe(...) do { } while (0)
#endif

#define OGNotificationProbe(...) OGCompatProbe(__VA_ARGS__)
