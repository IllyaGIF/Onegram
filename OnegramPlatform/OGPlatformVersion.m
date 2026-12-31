#import "OGPlatformVersion.h"
#include <pthread.h>
#import <mach/mach_time.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <dlfcn.h>

static const uint32_t OGPlatformLoadCommandVersionMinIPhoneOS = 0x25;
static const uint32_t OGPlatformLoadCommandBuildVersion = 0x32;

typedef struct
{
    uint32_t cmd;
    uint32_t cmdsize;
    uint32_t version;
    uint32_t sdk;
} OGPlatformVersionMinCommand;

typedef struct
{
    uint32_t cmd;
    uint32_t cmdsize;
    uint32_t platform;
    uint32_t minos;
    uint32_t sdk;
    uint32_t ntools;
} OGPlatformBuildVersionCommand;

const struct mach_header *OGPlatformExecutableImage(intptr_t *slide)
{
    uint32_t count = _dyld_image_count();
    for (uint32_t index = 0; index < count; index++)
    {
        const struct mach_header *header = _dyld_get_image_header(index);
        if (header == NULL || header->filetype != MH_EXECUTE)
            continue;
        if (slide != NULL)
            *slide = _dyld_get_image_vmaddr_slide(index);
        return header;
    }
    return NULL;
}

NSInteger OGPlatformMajorVersion(void)
{
    static NSInteger value = -1;
    if (value >= 0)
        return value;
    @synchronized([UIDevice class])
    {
        if (value < 0)
        {
            NSString *version = [[UIDevice currentDevice] systemVersion];
            NSRange range = [version rangeOfString:@"."];
            NSString *major = range.location == NSNotFound ? version : [version substringToIndex:range.location];
            value = [major integerValue];
            if (value < 0)
                value = 0;
        }
    }
    return value;
}

BOOL OGPlatformSupportsBackgroundVoipTransport(void)
{
    static NSInteger value = -1;
    if (value >= 0)
        return value != 0;
    @synchronized([UIApplication class])
    {
        if (value < 0)
            value = OGPlatformMajorVersion() <= 9 && [UIApplication instancesRespondToSelector:NSSelectorFromString(@"setKeepAliveTimeout:handler:")] ? 1 : 0;
    }
    return value != 0;
}

BOOL OGPlatformSystemVersionAtLeast(CGFloat version)
{
    static double value = -1.0;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        value = [[[UIDevice currentDevice] systemVersion] doubleValue];
    });
    return value + 0.0001 >= version;
}

static NSInteger OGPlatformLinkedSDKMajorVersion(void)
{
    static NSInteger value = -1;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        value = 0;
        const struct mach_header *header = OGPlatformExecutableImage(NULL);
        if (header == NULL)
            return;

        const uint8_t *cursor = NULL;
        if (header->magic == MH_MAGIC_64)
            cursor = (const uint8_t *)header + sizeof(struct mach_header_64);
        else if (header->magic == MH_MAGIC)
            cursor = (const uint8_t *)header + sizeof(struct mach_header);
        else
            return;

        for (uint32_t index = 0; index < header->ncmds; index++)
        {
            const struct load_command *command = (const struct load_command *)cursor;
            if (command->cmd == OGPlatformLoadCommandVersionMinIPhoneOS)
            {
                value = ((const OGPlatformVersionMinCommand *)cursor)->sdk >> 16;
                return;
            }
            if (command->cmd == OGPlatformLoadCommandBuildVersion)
            {
                value = ((const OGPlatformBuildVersionCommand *)cursor)->sdk >> 16;
                return;
            }
            cursor += command->cmdsize;
        }
    });
    return value;
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
static uint32_t OGPlatformReadBigEndian32(const uint8_t *bytes)
{
    return ((uint32_t)bytes[0] << 24) | ((uint32_t)bytes[1] << 16) | ((uint32_t)bytes[2] << 8) | (uint32_t)bytes[3];
}

static NSDictionary *OGPlatformCopyMainExecutableEntitlements(void)
{
    intptr_t slide = 0;
    const struct mach_header *header = OGPlatformExecutableImage(&slide);
    if (header == NULL)
        return nil;

    const uint8_t *cursor = NULL;
    if (header->magic == MH_MAGIC_64)
        cursor = (const uint8_t *)header + sizeof(struct mach_header_64);
    else if (header->magic == MH_MAGIC)
        cursor = (const uint8_t *)header + sizeof(struct mach_header);
    else
        return nil;

    uint64_t linkeditAddress = 0;
    uint64_t linkeditFileOffset = 0;
    uint64_t linkeditSize = 0;
    bool hasLinkedit = false;
    uint32_t signatureOffset = 0;
    uint32_t signatureSize = 0;
    for (uint32_t index = 0; index < header->ncmds; index++)
    {
        const struct load_command *command = (const struct load_command *)cursor;
        if (command->cmd == LC_SEGMENT_64)
        {
            const struct segment_command_64 *segment = (const struct segment_command_64 *)cursor;
            if (strncmp(segment->segname, SEG_LINKEDIT, sizeof(segment->segname)) == 0)
            {
                linkeditAddress = segment->vmaddr;
                linkeditFileOffset = segment->fileoff;
                linkeditSize = segment->filesize;
                hasLinkedit = true;
            }
        }
        else if (command->cmd == LC_SEGMENT)
        {
            const struct segment_command *segment = (const struct segment_command *)cursor;
            if (strncmp(segment->segname, SEG_LINKEDIT, sizeof(segment->segname)) == 0)
            {
                linkeditAddress = segment->vmaddr;
                linkeditFileOffset = segment->fileoff;
                linkeditSize = segment->filesize;
                hasLinkedit = true;
            }
        }
        else if (command->cmd == LC_CODE_SIGNATURE)
        {
            const struct linkedit_data_command *signature = (const struct linkedit_data_command *)cursor;
            signatureOffset = signature->dataoff;
            signatureSize = signature->datasize;
        }
        cursor += command->cmdsize;
    }
    if (!hasLinkedit || signatureSize < 12 || signatureOffset < linkeditFileOffset || (uint64_t)signatureOffset + signatureSize > linkeditFileOffset + linkeditSize)
        return nil;

    const uint8_t *blob = (const uint8_t *)(uintptr_t)(linkeditAddress + (uint64_t)slide + (signatureOffset - linkeditFileOffset));
    if (OGPlatformReadBigEndian32(blob) != 0xfade0cc0)
        return nil;
    uint32_t count = OGPlatformReadBigEndian32(blob + 8);
    if ((uint64_t)count * 8 + 12 > signatureSize)
        return nil;
    for (uint32_t index = 0; index < count; index++)
    {
        uint32_t type = OGPlatformReadBigEndian32(blob + 12 + index * 8);
        uint32_t offset = OGPlatformReadBigEndian32(blob + 16 + index * 8);
        if (type != 5 || (uint64_t)offset + 8 > signatureSize)
            continue;
        const uint8_t *entitlements = blob + offset;
        uint32_t length = OGPlatformReadBigEndian32(entitlements + 4);
        if (OGPlatformReadBigEndian32(entitlements) != 0xfade7171 || length < 8 || (uint64_t)offset + length > signatureSize)
            return nil;
        NSData *data = [[NSData alloc] initWithBytes:entitlements + 8 length:length - 8];
        id list = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:NULL];
        return [list isKindOfClass:[NSDictionary class]] ? list : nil;
    }
    return nil;
}
#endif

BOOL OGPlatformSupportsDocumentPicker(void)
{
    static NSInteger value = -1;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        value = 0;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
        if (OGPlatformMajorVersion() >= 8 && NSClassFromString(@"UIDocumentPickerViewController") != Nil)
        {
            if (OGPlatformMajorVersion() >= 11)
                value = 1;
            else
            {
                id containers = [OGPlatformCopyMainExecutableEntitlements() objectForKey:@"com.apple.developer.icloud-container-identifiers"];
                value = [containers isKindOfClass:[NSArray class]] && [(NSArray *)containers count] != 0 ? 1 : 0;
            }
        }
#endif
    });
    return value != 0;
}

BOOL OGPlatformSupportsAdaptivePresentation(void)
{
    return OGPlatformMajorVersion() >= 8 && OGPlatformLinkedSDKMajorVersion() >= 8;
}

NSTimeInterval OGPlatformSystemUptime(void)
{
    mach_timebase_info_data_t timebase;
    if (mach_timebase_info(&timebase) != 0 || timebase.denom == 0)
        return 0.0;
    return ((double)mach_absolute_time() * (double)timebase.numer / (double)timebase.denom) / 1000000000.0;
}

CGFloat OGPlatformScreenScale(void)
{
    UIScreen *screen = [UIScreen mainScreen];
    SEL selector = NSSelectorFromString(@"scale");
    if ([screen respondsToSelector:selector])
    {
        CGFloat (*function)(id, SEL) = (CGFloat (*)(id, SEL))[screen methodForSelector:selector];
        if (function != NULL)
        {
            CGFloat scale = function(screen, selector);
            if (scale >= 1.0f)
                return scale;
        }
    }
    return 1.0f;
}

NSString *OGPlatformBuildIdentifier(void)
{
    static NSString *identifier = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        NSBundle *bundle = [NSBundle mainBundle];
        identifier = [bundle objectForInfoDictionaryKey:@"OGOnegramBuildIdentifier"] ?: [bundle objectForInfoDictionaryKey:@"CFBundleVersion"] ?: @"0";
    });
    return identifier;
}

NSString *OGPlatformBuildCachePath(NSString *name)
{
    NSString *directory = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES) objectAtIndex:0];
    NSString *system = [[[UIDevice currentDevice] systemVersion] stringByReplacingOccurrencesOfString:@"." withString:@"_"];
    NSString *current = [NSString stringWithFormat:@"%@-%@-%@.plist", name, system, OGPlatformBuildIdentifier()];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^
    {
        NSString *prefix = [name stringByAppendingString:@"-"];
        for (NSString *file in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:directory error:NULL])
        {
            if ([file hasPrefix:prefix] && ![file hasPrefix:current])
                [[NSFileManager defaultManager] removeItemAtPath:[directory stringByAppendingPathComponent:file] error:NULL];
        }
    });
    return [directory stringByAppendingPathComponent:current];
}

NSString *OGPlatformScreenBrightnessDidChangeNotification(void)
{
    return @"UIScreenBrightnessDidChangeNotification";
}

CGFloat OGPlatformScreenBrightness(void)
{
    UIScreen *screen = [UIScreen mainScreen];
    SEL selector = NSSelectorFromString(@"brightness");
    if ([screen respondsToSelector:selector])
    {
        CGFloat (*function)(id, SEL) = (CGFloat (*)(id, SEL))[screen methodForSelector:selector];
        if (function != NULL)
            return MIN(1.0f, MAX(0.0f, function(screen, selector)));
    }
    CFPropertyListRef value = CFPreferencesCopyAppValue(CFSTR("SBBacklightLevel2"), CFSTR("com.apple.springboard"));
    CGFloat brightness = 0.5f;
    if (value != NULL)
    {
        if (CFGetTypeID(value) == CFNumberGetTypeID())
        {
            float storedBrightness = (float)brightness;
            CFNumberGetValue((CFNumberRef)value, kCFNumberFloatType, &storedBrightness);
            brightness = storedBrightness;
        }
        CFRelease(value);
    }
    return MIN(1.0f, MAX(0.0f, brightness));
}

void OGPlatformSetScreenBrightness(CGFloat brightness)
{
    brightness = MIN(1.0f, MAX(0.0f, brightness));
    UIScreen *screen = [UIScreen mainScreen];
    SEL selector = NSSelectorFromString(@"setBrightness:");
    if ([screen respondsToSelector:selector])
    {
        void (*function)(id, SEL, CGFloat) = (void (*)(id, SEL, CGFloat))[screen methodForSelector:selector];
        if (function != NULL)
            function(screen, selector, brightness);
        return;
    }
    void *graphicsServices = dlopen("/System/Library/PrivateFrameworks/GraphicsServices.framework/GraphicsServices", RTLD_LAZY | RTLD_LOCAL);
    void (*setBacklightLevel)(float) = graphicsServices == NULL ? NULL : (void (*)(float))dlsym(graphicsServices, "GSEventSetBacklightLevel");
    if (setBacklightLevel != NULL)
        setBacklightLevel((float)brightness);
    float storedBrightness = (float)brightness;
    CFNumberRef value = CFNumberCreate(kCFAllocatorDefault, kCFNumberFloatType, &storedBrightness);
    if (value != NULL)
    {
        CFPreferencesSetAppValue(CFSTR("SBBacklightLevel2"), value, CFSTR("com.apple.springboard"));
        CFPreferencesAppSynchronize(CFSTR("com.apple.springboard"));
        CFRelease(value);
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:OGPlatformScreenBrightnessDidChangeNotification() object:screen];
}

BOOL OGPlatformClassAvailable(NSString *className)
{
    if ([className length] == 0)
        return NO;
    return NSClassFromString(className) != Nil;
}

BOOL OGPlatformObjectResponds(id object, NSString *selectorName)
{
    if (object == nil || [selectorName length] == 0)
        return NO;
    return [object respondsToSelector:NSSelectorFromString(selectorName)];
}

BOOL OGPlatformSupportsRegionalIndicatorEmoji(void)
{
    return OGPlatformMajorVersion() >= 5;
}

static pthread_mutex_t OGPlatformDefaultsCacheLock = PTHREAD_MUTEX_INITIALIZER;
static NSMutableDictionary *OGPlatformDefaultsCache = nil;

void OGPlatformInvalidateCachedDefaults(void)
{
    pthread_mutex_lock(&OGPlatformDefaultsCacheLock);
    [OGPlatformDefaultsCache removeAllObjects];
    pthread_mutex_unlock(&OGPlatformDefaultsCacheLock);
}

static NSNumber *OGPlatformCachedDefault(NSString *key)
{
    if (key == nil)
        return nil;
    pthread_mutex_lock(&OGPlatformDefaultsCacheLock);
    if (OGPlatformDefaultsCache == nil)
    {
        OGPlatformDefaultsCache = [[NSMutableDictionary alloc] init];
        [[NSNotificationCenter defaultCenter] addObserverForName:NSUserDefaultsDidChangeNotification object:nil queue:nil usingBlock:^(__unused NSNotification *notification)
        {
            OGPlatformInvalidateCachedDefaults();
        }];
    }
    id value = OGPlatformDefaultsCache[key];
    pthread_mutex_unlock(&OGPlatformDefaultsCacheLock);
    if (value == nil)
    {
        id stored = [[NSUserDefaults standardUserDefaults] objectForKey:key];
        value = [stored isKindOfClass:[NSNumber class]] ? stored : (stored != nil && [stored respondsToSelector:@selector(integerValue)] ? @([stored integerValue]) : [NSNull null]);
        pthread_mutex_lock(&OGPlatformDefaultsCacheLock);
        OGPlatformDefaultsCache[key] = value;
        pthread_mutex_unlock(&OGPlatformDefaultsCacheLock);
    }
    return value == [NSNull null] ? nil : value;
}

BOOL OGPlatformCachedBoolDefault(NSString *key)
{
    return [OGPlatformCachedDefault(key) boolValue];
}

NSInteger OGPlatformCachedIntegerDefault(NSString *key, NSInteger missingValue)
{
    NSNumber *value = OGPlatformCachedDefault(key);
    return value != nil ? [value integerValue] : missingValue;
}
