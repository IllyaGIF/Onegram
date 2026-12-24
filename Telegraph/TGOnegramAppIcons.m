#import "TGOnegramAppIcons.h"

#import <objc/message.h>
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"
#import <spawn.h>
#import <sys/wait.h>
#import <errno.h>
#import <unistd.h>

static NSString *const TGOnegramAppIconsDirectory = @"AppIcons";
static NSString *const TGOnegramAppIconSelectionKey = @"TGOnegramAppIcon";
static NSString *const TGOnegramAppIconAlternatePrefix = @"AppIcon";
static const char *TGOnegramAppIconCachePath = "/usr/bin/uicache";
static const char *TGOnegramAppIconKillallPath = "/usr/bin/killall";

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
    return [[[[NSBundle mainBundle] bundlePath] stringByAppendingPathComponent:TGOnegramAppIconsDirectory] stringByAppendingPathComponent:identifier];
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
        NSString *path = [[[[NSBundle mainBundle] bundlePath] stringByAppendingPathComponent:TGOnegramAppIconsDirectory] stringByAppendingPathComponent:@"AppIcons.plist"];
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
    NSString *iconPath = [bundlePath stringByAppendingPathComponent:[TGOnegramAppIconFileNames() objectAtIndex:0]];
    return access([bundlePath fileSystemRepresentation], W_OK) == 0 && access([iconPath fileSystemRepresentation], W_OK) == 0 && access(TGOnegramAppIconCachePath, X_OK) == 0;
}

+ (TGOnegramAppIconSwitching)switching
{
    if ([self icons].count < 2)
        return TGOnegramAppIconSwitchingUnavailable;
    if ([self nativeSwitchingAvailable])
        return TGOnegramAppIconSwitchingNative;
    if ([self rewriteSwitchingAvailable])
        return TGOnegramAppIconSwitchingRewrite;
    return TGOnegramAppIconSwitchingUnavailable;
}

+ (TGOnegramAppIcon *)currentIcon
{
    NSString *identifier = nil;
    if ([self nativeSwitchingAvailable])
    {
        NSString *alternate = ((id (*)(id, SEL))objc_msgSend)([UIApplication sharedApplication], NSSelectorFromString(@"alternateIconName"));
        if ([alternate hasPrefix:TGOnegramAppIconAlternatePrefix])
            identifier = [alternate substringFromIndex:TGOnegramAppIconAlternatePrefix.length];
    }
    else
        identifier = [[NSUserDefaults standardUserDefaults] objectForKey:TGOnegramAppIconSelectionKey];
    TGOnegramAppIcon *icon = identifier == nil ? nil : [self iconWithIdentifier:identifier];
    return icon != nil ? icon : [self iconWithIdentifier:[self defaultIdentifier]];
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

+ (bool)bundleShowsIcon:(TGOnegramAppIcon *)icon
{
    NSString *name = @"Icon-60@2x.png";
    NSData *installed = [NSData dataWithContentsOfFile:[[[NSBundle mainBundle] bundlePath] stringByAppendingPathComponent:name]];
    NSData *expected = [NSData dataWithContentsOfFile:[TGOnegramAppIconSetPath(icon.identifier) stringByAppendingPathComponent:name]];
    return installed != nil && expected != nil && [installed isEqualToData:expected];
}

+ (bool)writeIconFilesFromIdentifier:(NSString *)identifier
{
    NSString *bundlePath = [[NSBundle mainBundle] bundlePath];
    NSString *setPath = TGOnegramAppIconSetPath(identifier);
    for (NSString *name in TGOnegramAppIconFileNames())
    {
        NSData *data = [NSData dataWithContentsOfFile:[setPath stringByAppendingPathComponent:name]];
        if (data == nil || ![data writeToFile:[bundlePath stringByAppendingPathComponent:name] atomically:true])
            return false;
    }
    return true;
}

+ (bool)rewriteBundleWithIcon:(TGOnegramAppIcon *)icon previous:(TGOnegramAppIcon *)previous
{
    if (![self writeIconFilesFromIdentifier:icon.identifier])
    {
        if (previous != nil)
            [self writeIconFilesFromIdentifier:previous.identifier];
        return false;
    }
    char *arguments[] = {"uicache", NULL};
    TGOnegramAppIconRun(TGOnegramAppIconCachePath, arguments);
    return true;
}

+ (void)selectIcon:(TGOnegramAppIcon *)icon completion:(void (^)(bool succeeded))completion
{
    void (^finish)(bool) = ^(bool succeeded)
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            if (completion != nil)
                completion(succeeded);
        });
    };

    switch ([self switching])
    {
        case TGOnegramAppIconSwitchingNative:
        {
            NSString *name = icon.isDefault ? nil : [TGOnegramAppIconAlternatePrefix stringByAppendingString:icon.identifier];
            void (^handler)(NSError *) = ^(NSError *error)
            {
                if (error == nil)
                    [self storeSelection:icon];
                finish(error == nil);
            };
            ((void (*)(id, SEL, id, id))objc_msgSend)([UIApplication sharedApplication], NSSelectorFromString(@"setAlternateIconName:completionHandler:"), name, handler);
            break;
        }
        case TGOnegramAppIconSwitchingRewrite:
        {
            TGOnegramAppIcon *previous = [self currentIcon];
            dispatch_async(TGOnegramAppIconQueue(), ^
            {
                bool succeeded = [self rewriteBundleWithIcon:icon previous:previous];
                if (succeeded)
                    [self storeSelection:icon];
                finish(succeeded);
            });
            break;
        }
        default:
            finish(false);
            break;
    }
}

+ (void)restoreSelectedIconIfNeeded
{
    if ([self nativeSwitchingAvailable])
        return;
    NSString *identifier = [[NSUserDefaults standardUserDefaults] objectForKey:TGOnegramAppIconSelectionKey];
    TGOnegramAppIcon *icon = identifier == nil ? nil : [self iconWithIdentifier:identifier];
    if (icon == nil || icon.isDefault)
        return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10.0 * NSEC_PER_SEC)), TGOnegramAppIconQueue(), ^
    {
        if (![self rewriteSwitchingAvailable] || [self bundleShowsIcon:icon])
            return;
        [self rewriteBundleWithIcon:icon previous:[self iconWithIdentifier:[self defaultIdentifier]]];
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
