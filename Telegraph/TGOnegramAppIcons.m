#import "TGOnegramAppIcons.h"

#import <objc/message.h>
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"
#import "../OnegramPlatform/OGPlatformVersion.h"
#import "../OnegramPlatform/OGResourcePack.h"
#import <dlfcn.h>
#import <mach/mach.h>
#import <spawn.h>
#import <sys/wait.h>
#import <errno.h>
#import <unistd.h>

static NSString *const TGOnegramAppIconsDirectory = @"AppIcons";
static NSString *const TGOnegramAppIconLiveDirectory = @"LiveIcon";
static NSString *const TGOnegramAppIconSelectionKey = @"TGOnegramAppIcon";
static NSString *const TGOnegramAppIconAlternatePrefix = @"AppIcon";
static const char *TGOnegramAppIconCachePath = "/usr/bin/uicache";
static const char *TGOnegramAppIconKillallPath = "/usr/bin/killall";
static const char *TGOnegramSpringBoardServicesPath = "/System/Library/PrivateFrameworks/SpringBoardServices.framework/SpringBoardServices";

typedef mach_port_t (*TGOnegramSpringBoardPortFunction)(void);
typedef kern_return_t (*TGOnegramSpringBoardReloadIconFunction)(mach_port_t port, const char *identifier);

static NSArray *TGOnegramAppIconFileNames(void)
{
    static NSArray *names = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        names = @[@"Icon.png", @"Icon@2x.png", @"Icon-57.png", @"Icon-72.png", @"Icon-72@2x.png", @"Icon-76.png", @"Icon-76@2x.png", @"Icon-40.png", @"Icon-40@2x.png", @"Icon-40@3x.png", @"Icon-60@2x.png", @"Icon-60@3x.png", @"Icon-87.png", @"Icon-Small@2x.png", @"Icon-167.png"];
    });
    return names;
}

static NSString *TGOnegramAppIconSetPath(NSString *identifier)
{
    return OGPlatformResourceFolder([TGOnegramAppIconsDirectory stringByAppendingPathComponent:identifier]);
}

static dispatch_queue_t TGOnegramAppIconQueue(void)
{
    static dispatch_queue_t queue = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        queue = dispatch_queue_create("org.onegram.appicons", NULL);
    });
    return queue;
}

static bool TGOnegramAppIconRun(const char *path, char *const arguments[])
{
    char *environment[] = {"PATH=/usr/bin:/bin:/usr/sbin:/sbin", "HOME=/var/mobile", NULL};
    pid_t pid = 0;
    if (posix_spawn(&pid, path, NULL, NULL, arguments, environment) != 0)
        return false;
    int status = 0;
    while (waitpid(pid, &status, 0) < 0)
    {
        if (errno != EINTR)
            return false;
    }
    return WIFEXITED(status) && WEXITSTATUS(status) == 0;
}

static void TGOnegramInvalidateSystemIconCache(NSString *bundleIdentifier)
{
    Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
    SEL defaultWorkspace = NSSelectorFromString(@"defaultWorkspace");
    SEL invalidate = NSSelectorFromString(@"invalidateIconCache:");
    if (![workspaceClass respondsToSelector:defaultWorkspace])
        return;
    id workspace = ((id (*)(id, SEL))objc_msgSend)(workspaceClass, defaultWorkspace);
    if ([workspace respondsToSelector:invalidate])
        ((void (*)(id, SEL, id))objc_msgSend)(workspace, invalidate, bundleIdentifier);
}

static bool TGOnegramReloadHomeScreenIcon(void)
{
    static TGOnegramSpringBoardPortFunction springBoardPort = NULL;
    static TGOnegramSpringBoardReloadIconFunction reloadIcon = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        void *services = dlopen(TGOnegramSpringBoardServicesPath, RTLD_LAZY);
        if (services == NULL)
            return;
        springBoardPort = (TGOnegramSpringBoardPortFunction)dlsym(services, "SBSSpringBoardServerPort");
        reloadIcon = (TGOnegramSpringBoardReloadIconFunction)dlsym(services, "SBReloadIconForIdentifier");
        if (reloadIcon == NULL)
            reloadIcon = (TGOnegramSpringBoardReloadIconFunction)dlsym(services, "SBReloadIconForDisplayIdentifier");
    });
    NSString *bundleIdentifier = [[NSBundle mainBundle] bundleIdentifier];
    TGOnegramInvalidateSystemIconCache(bundleIdentifier);
    return springBoardPort != NULL && reloadIcon != NULL && reloadIcon(springBoardPort(), [bundleIdentifier UTF8String]) == KERN_SUCCESS;
}

static bool TGOnegramHomeScreenMayKeepRenderedIcon(void)
{
    NSInteger version = OGPlatformMajorVersion();
    return version == 3 || version == 4;
}

@interface TGOnegramAppIcon ()

- (instancetype)initWithDictionary:(NSDictionary *)dictionary defaultIdentifier:(NSString *)defaultIdentifier;

@end

@implementation TGOnegramAppIcon

- (instancetype)initWithDictionary:(NSDictionary *)dictionary defaultIdentifier:(NSString *)defaultIdentifier
{
    self = [super init];
    if (self != nil)
    {
        _identifier = [dictionary objectForKey:@"Id"];
        NSString *titleKey = [dictionary objectForKey:@"TitleKey"];
        NSString *sourceKey = [dictionary objectForKey:@"SourceKey"];
        _year = [titleKey isKindOfClass:[NSString class]] && titleKey.length != 0 ? TGLocalized(titleKey) : [dictionary objectForKey:@"Year"];
        _source = [sourceKey isKindOfClass:[NSString class]] && sourceKey.length != 0 ? TGLocalized(sourceKey) : [dictionary objectForKey:@"Source"];
        _group = [dictionary objectForKey:@"Group"];
        _isDefault = [_identifier isEqualToString:defaultIdentifier];
    }
    return self;
}

- (UIImage *)previewImage
{
    NSInteger density = OGPlatformArtworkDensity();
    NSString *directory = TGOnegramAppIconSetPath(_identifier);
    return OGPlatformArtworkFromFile([directory stringByAppendingPathComponent:density == 2 ? @"Icon@2x.png" : @"Icon.png"], density);
}

@end

@implementation TGOnegramAppIcons

+ (NSDictionary *)manifest
{
    static NSDictionary *manifest = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        NSString *path = OGPlatformResourcePath(@"AppIcons", @"plist", TGOnegramAppIconsDirectory);
        manifest = [NSDictionary dictionaryWithContentsOfFile:path];
    });
    return manifest;
}

+ (NSString *)defaultIdentifier
{
    return [[self manifest] objectForKey:@"Default"];
}

+ (NSArray *)icons
{
    static NSArray *icons = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        NSMutableArray *result = [[NSMutableArray alloc] init];
        NSString *defaultIdentifier = [self defaultIdentifier];
        for (NSDictionary *dictionary in [[self manifest] objectForKey:@"Icons"])
            [result addObject:[[TGOnegramAppIcon alloc] initWithDictionary:dictionary defaultIdentifier:defaultIdentifier]];
        icons = result;
    });
    return icons;
}

+ (NSArray *)iconGroups
{
    NSMutableArray *groups = [[NSMutableArray alloc] init];
    NSString *currentGroup = nil;
    for (TGOnegramAppIcon *icon in [self icons])
    {
        if (groups.count == 0 || ![icon.group isEqualToString:currentGroup])
            [groups addObject:[[NSMutableArray alloc] init]];
        currentGroup = icon.group;
        [[groups lastObject] addObject:icon];
    }
    return groups;
}

+ (TGOnegramAppIcon *)iconWithIdentifier:(NSString *)identifier
{
    for (TGOnegramAppIcon *icon in [self icons])
    {
        if ([icon.identifier isEqualToString:identifier])
            return icon;
    }
    return nil;
}

+ (bool)nativeSwitchingAvailable
{
    UIApplication *application = [UIApplication sharedApplication];
    SEL setter = NSSelectorFromString(@"setAlternateIconName:completionHandler:");
    SEL supported = NSSelectorFromString(@"supportsAlternateIcons");
    if (![application respondsToSelector:setter] || ![application respondsToSelector:supported])
        return false;
    return ((BOOL (*)(id, SEL))objc_msgSend)(application, supported);
}

+ (bool)rewriteSwitchingAvailable
{
    NSString *bundlePath = [[NSBundle mainBundle] bundlePath];
    for (NSString *name in TGOnegramAppIconFileNames())
    {
        if (access([[bundlePath stringByAppendingPathComponent:name] fileSystemRepresentation], W_OK) != 0)
            return false;
    }
    return access(TGOnegramAppIconCachePath, X_OK) == 0;
}

+ (NSString *)liveIconDirectory
{
    if (OGPlatformMajorVersion() < 5)
        return nil;
    NSString *bundlePath = [[NSBundle mainBundle] bundlePath];
    NSString *packagedDirectory = [bundlePath stringByAppendingPathComponent:TGOnegramAppIconLiveDirectory];
    if (access([packagedDirectory fileSystemRepresentation], W_OK) == 0)
        return packagedDirectory;
    NSString *container = [[bundlePath stringByDeletingLastPathComponent] stringByResolvingSymlinksInPath];
    if (![container isEqualToString:[NSHomeDirectory() stringByResolvingSymlinksInPath]])
        return nil;
    return [[container stringByAppendingPathComponent:@"Library"] stringByAppendingPathComponent:TGOnegramAppIconLiveDirectory];
}

+ (TGOnegramAppIconSwitching)fileSwitching
{
    if ([self liveIconDirectory] != nil)
        return TGOnegramAppIconSwitchingLive;
    return [self rewriteSwitchingAvailable] ? TGOnegramAppIconSwitchingRewrite : TGOnegramAppIconSwitchingUnavailable;
}

+ (TGOnegramAppIconSwitching)switching
{
    if ([self icons].count < 2)
        return TGOnegramAppIconSwitchingUnavailable;
    if ([self nativeSwitchingAvailable])
        return TGOnegramAppIconSwitchingNative;
    return [self fileSwitching];
}

+ (TGOnegramAppIcon *)iconWithIdentifierOrDefault:(NSString *)identifier
{
    TGOnegramAppIcon *icon = identifier == nil ? nil : [self iconWithIdentifier:identifier];
    return icon != nil ? icon : [self iconWithIdentifier:[self defaultIdentifier]];
}

+ (TGOnegramAppIcon *)storedIcon
{
    return [self iconWithIdentifierOrDefault:[[NSUserDefaults standardUserDefaults] objectForKey:TGOnegramAppIconSelectionKey]];
}

+ (TGOnegramAppIcon *)currentIcon
{
    if (![self nativeSwitchingAvailable])
        return [self storedIcon];
    NSString *alternate = ((id (*)(id, SEL))objc_msgSend)([UIApplication sharedApplication], NSSelectorFromString(@"alternateIconName"));
    NSString *identifier = [alternate hasPrefix:TGOnegramAppIconAlternatePrefix] ? [alternate substringFromIndex:TGOnegramAppIconAlternatePrefix.length] : nil;
    return [self iconWithIdentifierOrDefault:identifier];
}

+ (void)storeSelection:(TGOnegramAppIcon *)icon
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if (icon.isDefault)
        [defaults removeObjectForKey:TGOnegramAppIconSelectionKey];
    else
        [defaults setObject:icon.identifier forKey:TGOnegramAppIconSelectionKey];
    [defaults synchronize];
}

+ (bool)directory:(NSString *)directory containsFilesOfIcon:(TGOnegramAppIcon *)icon
{
    NSFileManager *fileManager = [[NSFileManager alloc] init];
    NSString *setPath = TGOnegramAppIconSetPath(icon.identifier);
    for (NSString *name in TGOnegramAppIconFileNames())
    {
        if (![fileManager contentsEqualAtPath:[directory stringByAppendingPathComponent:name] andPath:[setPath stringByAppendingPathComponent:name]])
            return false;
    }
    return true;
}

+ (bool)directoryHasNoIconFiles:(NSString *)directory
{
    for (NSString *name in TGOnegramAppIconFileNames())
    {
        if (access([[directory stringByAppendingPathComponent:name] fileSystemRepresentation], F_OK) == 0)
            return false;
    }
    return true;
}

+ (bool)writeFilesOfIcon:(TGOnegramAppIcon *)icon toDirectory:(NSString *)directory
{
    NSString *setPath = TGOnegramAppIconSetPath(icon.identifier);
    bool atomically = access([directory fileSystemRepresentation], W_OK) == 0;
    for (NSString *name in TGOnegramAppIconFileNames())
    {
        NSData *data = [NSData dataWithContentsOfFile:[setPath stringByAppendingPathComponent:name]];
        if (data == nil || ![data writeToFile:[directory stringByAppendingPathComponent:name] atomically:atomically])
            return false;
    }
    return true;
}

+ (bool)removeIconFilesFromDirectory:(NSString *)directory
{
    for (NSString *name in TGOnegramAppIconFileNames())
        unlink([[directory stringByAppendingPathComponent:name] fileSystemRepresentation]);
    return [self directoryHasNoIconFiles:directory];
}

+ (bool)installFilesOfIcon:(TGOnegramAppIcon *)icon switching:(TGOnegramAppIconSwitching)switching
{
    if (switching == TGOnegramAppIconSwitchingRewrite)
        return [self writeFilesOfIcon:icon toDirectory:[[NSBundle mainBundle] bundlePath]];
    if (switching != TGOnegramAppIconSwitchingLive)
        return false;
    NSString *directory = [self liveIconDirectory];
    if (icon.isDefault)
        return [self removeIconFilesFromDirectory:directory];
    NSFileManager *fileManager = [[NSFileManager alloc] init];
    return [fileManager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:NULL] && [self writeFilesOfIcon:icon toDirectory:directory];
}

+ (bool)filesOfIconInstalled:(TGOnegramAppIcon *)icon switching:(TGOnegramAppIconSwitching)switching
{
    if (switching == TGOnegramAppIconSwitchingRewrite)
        return icon.isDefault || [self directory:[[NSBundle mainBundle] bundlePath] containsFilesOfIcon:icon];
    NSString *directory = [self liveIconDirectory];
    return icon.isDefault ? [self directoryHasNoIconFiles:directory] : [self directory:directory containsFilesOfIcon:icon];
}

+ (bool)replaceIcon:(TGOnegramAppIcon *)previous withIcon:(TGOnegramAppIcon *)icon switching:(TGOnegramAppIconSwitching)switching
{
    if ([self installFilesOfIcon:icon switching:switching])
        return true;
    [self installFilesOfIcon:previous switching:switching];
    return false;
}

+ (bool)updateHomeScreenWithSwitching:(TGOnegramAppIconSwitching)switching
{
    if (switching == TGOnegramAppIconSwitchingRewrite)
    {
        char *arguments[] = {"uicache", NULL};
        TGOnegramAppIconRun(TGOnegramAppIconCachePath, arguments);
    }
    return TGOnegramReloadHomeScreenIcon() && !TGOnegramHomeScreenMayKeepRenderedIcon();
}

+ (void)selectIcon:(TGOnegramAppIcon *)icon completion:(void (^)(bool succeeded, bool homeScreenUpdated))completion
{
    void (^finish)(bool, bool) = ^(bool succeeded, bool homeScreenUpdated)
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            if (completion != nil)
                completion(succeeded, homeScreenUpdated);
        });
    };

    TGOnegramAppIconSwitching switching = [self switching];
    switch (switching)
    {
        case TGOnegramAppIconSwitchingNative:
        {
            NSString *name = icon.isDefault ? nil : [TGOnegramAppIconAlternatePrefix stringByAppendingString:icon.identifier];
            void (^handler)(NSError *) = ^(NSError *error)
            {
                if (error == nil)
                    [self storeSelection:icon];
                finish(error == nil, error == nil);
            };
            ((void (*)(id, SEL, id, id))objc_msgSend)([UIApplication sharedApplication], NSSelectorFromString(@"setAlternateIconName:completionHandler:"), name, handler);
            break;
        }
        case TGOnegramAppIconSwitchingRewrite:
        case TGOnegramAppIconSwitchingLive:
        {
            dispatch_async(TGOnegramAppIconQueue(), ^
            {
                bool succeeded = [self replaceIcon:[self storedIcon] withIcon:icon switching:switching];
                if (succeeded)
                    [self storeSelection:icon];
                finish(succeeded, succeeded && [self updateHomeScreenWithSwitching:switching]);
            });
            break;
        }
        default:
            finish(false, false);
            break;
    }
}

+ (void)restoreSelectedIconIfNeeded
{
    if ([self nativeSwitchingAvailable])
        return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10.0 * NSEC_PER_SEC)), TGOnegramAppIconQueue(), ^
    {
        TGOnegramAppIconSwitching switching = [self fileSwitching];
        TGOnegramAppIcon *icon = [self storedIcon];
        if (icon == nil || switching == TGOnegramAppIconSwitchingUnavailable || [self filesOfIconInstalled:icon switching:switching])
            return;
        if ([self replaceIcon:[self iconWithIdentifier:[self defaultIdentifier]] withIcon:icon switching:switching])
            [self updateHomeScreenWithSwitching:switching];
    });
}

+ (bool)canRestartHomeScreen
{
    return access(TGOnegramAppIconKillallPath, X_OK) == 0;
}

+ (void)restartHomeScreen
{
    dispatch_async(TGOnegramAppIconQueue(), ^
    {
        char *arguments[] = {"killall", "SpringBoard", NULL};
        TGOnegramAppIconRun(TGOnegramAppIconKillallPath, arguments);
    });
}

@end
