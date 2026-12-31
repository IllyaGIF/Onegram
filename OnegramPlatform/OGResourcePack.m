#import "OGResourcePack.h"

#include <fcntl.h>
#include <pthread.h>
#include <stdbool.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

static NSString *const OGResourcePackName = @"Resources";
static NSString *const OGResourcePackType = @"ogpack";
static NSString *const OGResourcePackFolder = @"OnegramPackedResources";
static const uint32_t OGResourcePackMark = 0x5052474f;

typedef struct {
    uint32_t mark;
    uint32_t count;
    uint32_t identity;
} OGResourcePackHeader;

typedef struct {
    uint32_t nameOffset;
    uint32_t nameLength;
    uint32_t dataOffset;
    uint32_t dataLength;
} OGResourcePackEntry;

static const uint8_t *OGResourcePackBytes = NULL;
static size_t OGResourcePackLength = 0;
static NSString *OGResourcePackRoot = nil;
static pthread_mutex_t OGResourcePackLock = PTHREAD_MUTEX_INITIALIZER;

static const OGResourcePackHeader *OGResourcePackHead(void)
{
    return (const OGResourcePackHeader *)OGResourcePackBytes;
}

static const OGResourcePackEntry *OGResourcePackEntries(void)
{
    return (const OGResourcePackEntry *)(OGResourcePackBytes + sizeof(OGResourcePackHeader));
}

static bool OGResourcePackIsValid(void)
{
    if (OGResourcePackLength < sizeof(OGResourcePackHeader) || OGResourcePackHead()->mark != OGResourcePackMark)
        return false;
    uint64_t count = OGResourcePackHead()->count;
    if (sizeof(OGResourcePackHeader) + count * sizeof(OGResourcePackEntry) > OGResourcePackLength)
        return false;
    for (uint32_t index = 0; index < count; index++)
    {
        const OGResourcePackEntry *entry = OGResourcePackEntries() + index;
        if ((uint64_t)entry->nameOffset + entry->nameLength > OGResourcePackLength || (uint64_t)entry->dataOffset + entry->dataLength > OGResourcePackLength)
            return false;
    }
    return true;
}

static void OGResourcePackRemoveOtherVersions(NSString *parent, NSString *current)
{
    NSFileManager *manager = [[NSFileManager alloc] init];
    for (NSString *name in [manager contentsOfDirectoryAtPath:parent error:NULL])
    {
        if (![name isEqualToString:current])
            [manager removeItemAtPath:[parent stringByAppendingPathComponent:name] error:NULL];
    }
}

static void OGResourcePackOpen(void)
{
    NSString *path = [[NSBundle mainBundle] pathForResource:OGResourcePackName ofType:OGResourcePackType];
    int file = path.length == 0 ? -1 : open([path fileSystemRepresentation], O_RDONLY);
    if (file < 0)
        return;
    struct stat info;
    void *bytes = fstat(file, &info) == 0 && info.st_size > 0 ? mmap(NULL, (size_t)info.st_size, PROT_READ, MAP_PRIVATE, file, 0) : MAP_FAILED;
    close(file);
    if (bytes == MAP_FAILED)
        return;
    OGResourcePackBytes = bytes;
    OGResourcePackLength = (size_t)info.st_size;
    if (!OGResourcePackIsValid())
    {
        munmap(bytes, (size_t)info.st_size);
        OGResourcePackBytes = NULL;
        OGResourcePackLength = 0;
        return;
    }
    NSString *library = [NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES) lastObject];
    NSString *parent = [library stringByAppendingPathComponent:OGResourcePackFolder];
    NSString *version = [NSString stringWithFormat:@"%08x", OGResourcePackHead()->identity];
    OGResourcePackRoot = [parent stringByAppendingPathComponent:version];
    OGResourcePackRemoveOtherVersions(parent, version);
}

static bool OGResourcePackIsAvailable(void)
{
    static dispatch_once_t once;
    dispatch_once(&once, ^
    {
        OGResourcePackOpen();
    });
    return OGResourcePackBytes != NULL;
}

static int OGResourcePackCompare(const OGResourcePackEntry *entry, const char *name, size_t length)
{
    int order = memcmp(OGResourcePackBytes + entry->nameOffset, name, MIN((size_t)entry->nameLength, length));
    if (order != 0 || entry->nameLength == length)
        return order;
    return entry->nameLength < length ? -1 : 1;
}

static uint32_t OGResourcePackLowerBound(const char *name, size_t length)
{
    uint32_t low = 0, high = OGResourcePackHead()->count;
    while (low < high)
    {
        uint32_t middle = low + (high - low) / 2;
        if (OGResourcePackCompare(OGResourcePackEntries() + middle, name, length) < 0)
            low = middle + 1;
        else
            high = middle;
    }
    return low;
}

static NSString *OGResourcePackExtractEntry(const OGResourcePackEntry *entry)
{
    NSString *name = [[NSString alloc] initWithBytes:OGResourcePackBytes + entry->nameOffset length:entry->nameLength encoding:NSUTF8StringEncoding];
    NSString *path = [OGResourcePackRoot stringByAppendingPathComponent:name];
    struct stat info;
    pthread_mutex_lock(&OGResourcePackLock);
    bool ready = stat([path fileSystemRepresentation], &info) == 0 && info.st_size == (off_t)entry->dataLength;
    if (!ready)
    {
        NSFileManager *manager = [[NSFileManager alloc] init];
        [manager createDirectoryAtPath:[path stringByDeletingLastPathComponent] withIntermediateDirectories:YES attributes:nil error:NULL];
        NSData *data = [[NSData alloc] initWithBytesNoCopy:(void *)(OGResourcePackBytes + entry->dataOffset) length:entry->dataLength freeWhenDone:NO];
        ready = [data writeToFile:path atomically:YES];
    }
    pthread_mutex_unlock(&OGResourcePackLock);
    return ready ? path : nil;
}

static NSString *OGResourcePackExtract(NSString *name)
{
    const char *bytes = [name UTF8String];
    size_t length = bytes == NULL ? 0 : strlen(bytes);
    uint32_t index = OGResourcePackLowerBound(bytes, length);
    if (length == 0 || index == OGResourcePackHead()->count || OGResourcePackCompare(OGResourcePackEntries() + index, bytes, length) != 0)
        return nil;
    return OGResourcePackExtractEntry(OGResourcePackEntries() + index);
}

NSString *OGPlatformResourcePath(NSString *name, NSString *type, NSString *directory)
{
    NSString *path = [[NSBundle mainBundle] pathForResource:name ofType:type inDirectory:directory];
    if (path.length != 0 || name.length == 0 || directory.length == 0 || !OGResourcePackIsAvailable())
        return path;
    NSString *base = [directory stringByAppendingPathComponent:name];
    NSString *extension = type.length == 0 ? @"" : [@"." stringByAppendingString:type];
    path = OGResourcePackExtract([base stringByAppendingString:extension]);
    if (path.length != 0)
    {
        for (NSString *density in @[@"@2x", @"@3x"])
            OGResourcePackExtract([[base stringByAppendingString:density] stringByAppendingString:extension]);
    }
    return path;
}

NSString *OGPlatformResourceFolder(NSString *directory)
{
    NSString *bundled = [[[NSBundle mainBundle] bundlePath] stringByAppendingPathComponent:directory];
    if (access([bundled fileSystemRepresentation], F_OK) == 0 || !OGResourcePackIsAvailable())
        return bundled;
    const char *prefix = [[directory stringByAppendingString:@"/"] UTF8String];
    size_t length = strlen(prefix);
    uint32_t count = OGResourcePackHead()->count;
    uint32_t first = OGResourcePackLowerBound(prefix, length);
    for (uint32_t index = first; index < count; index++)
    {
        const OGResourcePackEntry *entry = OGResourcePackEntries() + index;
        if (entry->nameLength <= length || memcmp(OGResourcePackBytes + entry->nameOffset, prefix, length) != 0)
            break;
        @autoreleasepool
        {
            OGResourcePackExtractEntry(entry);
        }
    }
    return [OGResourcePackRoot stringByAppendingPathComponent:directory];
}
