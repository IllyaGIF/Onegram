#import "TGApplicationPackageMenu.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressSpinnerView.h"
#import "../OnegramRuntime/OGPackageInstaller.h"
#import "../OnegramRuntime/OGUpdateArchive.h"

#import "TGActionSheet.h"
#import "TGCustomAlertView.h"
#import "TGPresentation.h"

#include <sys/stat.h>

static NSString *const TGApplicationPackageExtension = @"ipa";
static NSString *const TGApplicationPackageOpenDirectoryName = @"og-ipa-openin";
static NSString *const TGApplicationPackageInstallDirectoryName = @"og-ipa-install";
static NSString *const TGApplicationPackageInstallAction = @"install";
static NSString *const TGApplicationPackageIFileAction = @"ifile://";
static NSString *const TGApplicationPackageFilzaAction = @"filza://view";
static NSString *const TGApplicationPackageOtherAction = @"other";
static NSString *const TGApplicationPackageCancelAction = @"cancel";
static const int TGApplicationPackageMinimumUnnamedSize = 1024 * 1024;

@interface TGApplicationPackageProgressView : UIView
{
    UIView *_trackView;
    UIView *_fillView;
    UILabel *_label;
    TGActivityIndicatorView *_activityView;
    float _fraction;
}

- (void)setFraction:(float)fraction;

@end

@implementation TGApplicationPackageProgressView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        TGPresentationPallete *pallete = TGPresentation.current.pallete;
        
        _trackView = [[UIView alloc] init];
        _trackView.backgroundColor = pallete.menuSeparatorColor;
        [self addSubview:_trackView];
        
        _fillView = [[UIView alloc] init];
        _fillView.backgroundColor = pallete.menuAccentColor;
        [self addSubview:_fillView];
        
        _label = [[UILabel alloc] init];
        _label.backgroundColor = [UIColor clearColor];
        _label.font = TGSystemFontOfSize(13.0f);
        _label.textAlignment = NSTextAlignmentCenter;
        _label.textColor = pallete.menuTextColor;
        [self addSubview:_label];
        
        _activityView = [[TGActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
        _activityView.color = pallete.menuTextColor;
        [_activityView startAnimating];
        [self addSubview:_activityView];
        
        [self setFraction:0.0f];
    }
    return self;
}

- (void)setFraction:(float)fraction
{
    _fraction = fraction;
    _label.text = [NSString stringWithFormat:@"%d%%", (int)(fraction * 100.0f + 0.5f)];
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width;
    _trackView.frame = CGRectMake(0.0f, 0.0f, width, 4.0f);
    _fillView.frame = CGRectMake(0.0f, 0.0f, CGFloor(width * _fraction), 4.0f);
    
    CGFloat labelWidth = CGCeil([_label sizeThatFits:CGSizeMake(width, 18.0f)].width);
    CGSize activitySize = _activityView.bounds.size;
    CGFloat contentX = CGFloor((width - activitySize.width - 8.0f - labelWidth) / 2.0f);
    _activityView.frame = CGRectMake(contentX, CGFloor(21.0f - activitySize.height / 2.0f), activitySize.width, activitySize.height);
    _label.frame = CGRectMake(contentX + activitySize.width + 8.0f, 12.0f, labelWidth, 18.0f);
}

@end

@implementation TGApplicationPackageMenu

+ (bool)isApplicationPackageAtPath:(NSString *)path document:(TGDocumentMediaAttachment *)document
{
    NSString *nameExtension = (document.fileName.length != 0 ? document.fileName : [path lastPathComponent]).pathExtension.lowercaseString;
    if (nameExtension.length != 0)
        return [nameExtension isEqualToString:TGApplicationPackageExtension];
    if (document == nil)
        return false;
    
    NSFileHandle *reader = [NSFileHandle fileHandleForReadingAtPath:path];
    NSData *header = [reader readDataOfLength:4];
    [reader closeFile];
    
    bool hasZipSignature = header.length == 4 && memcmp(header.bytes, "PK", 2) == 0;
    NSArray *genericMimeTypes = @[@"", @"application/zip", @"application/octet-stream"];
    bool hasGenericMime = [genericMimeTypes containsObject:document.mimeType ?: @""];
    return hasZipSignature && hasGenericMime && document.size > TGApplicationPackageMinimumUnnamedSize;
}

+ (NSString *)linkPackageAtPath:(NSString *)path name:(NSString *)name directoryName:(NSString *)directoryName
{
    NSFileManager *fileManager = [[NSFileManager alloc] init];
    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:directoryName];
    [fileManager createDirectoryAtPath:directory withIntermediateDirectories:true attributes:nil error:nil];
    
    NSString *baseName = [TGDocumentMediaAttachment safeFileNameForFileName:name];
    if ([baseName.pathExtension.lowercaseString isEqualToString:TGApplicationPackageExtension])
        baseName = baseName.stringByDeletingPathExtension;
    
    NSString *targetPath = [directory stringByAppendingPathComponent:[baseName stringByAppendingPathExtension:TGApplicationPackageExtension]];
    [fileManager removeItemAtPath:targetPath error:nil];
    
    NSError *error = nil;
    if ([fileManager linkItemAtPath:path toPath:targetPath error:&error] || [fileManager copyItemAtPath:path toPath:targetPath error:&error])
        return targetPath;
    TGLog(@"PACKAGE link.failed error=%@", error);
    return nil;
}

+ (NSString *)stringForKey:(NSString *)key inInfo:(NSDictionary *)info
{
    id value = info[key];
    return [value isKindOfClass:[NSString class]] && [value length] != 0 ? value : nil;
}

+ (NSString *)titleForInfo:(NSDictionary *)info fileName:(NSString *)fileName
{
    NSString *name = [self stringForKey:@"CFBundleDisplayName" inInfo:info] ?: ([self stringForKey:@"CFBundleName" inInfo:info] ?: fileName);
    NSString *version = [self stringForKey:@"CFBundleShortVersionString" inInfo:info] ?: [self stringForKey:@"CFBundleVersion" inInfo:info];
    return version == nil ? name : [NSString stringWithFormat:@"%@ %@", name, version];
}

+ (NSString *)noteForInfo:(NSDictionary *)info
{
    NSString *minimumVersion = [self stringForKey:@"MinimumOSVersion" inInfo:info];
    if (minimumVersion != nil && [[[UIDevice currentDevice] systemVersion] compare:minimumVersion options:NSNumericSearch] == NSOrderedAscending)
        return [NSString stringWithFormat:TGLocalized(@"OnegramPackage.RequiresVersion"), minimumVersion];
    if ([OGPackageInstaller isAvailable] && [[self stringForKey:@"CFBundleIdentifier" inInfo:info] isEqualToString:[[NSBundle mainBundle] bundleIdentifier]])
        return TGLocalized(@"OnegramUpdate.SystemInstallInfo");
    return nil;
}

+ (NSURL *)URLForPath:(NSString *)path action:(NSString *)action
{
    NSString *escapedPath = (__bridge_transfer NSString *)CFURLCreateStringByAddingPercentEscapes(NULL, (__bridge CFStringRef)path, NULL, CFSTR("?#%;"), kCFStringEncodingUTF8);
    return [NSURL URLWithString:[action stringByAppendingString:escapedPath]];
}

+ (bool)presentForFileAtPath:(NSString *)path document:(TGDocumentMediaAttachment *)document inView:(UIView *)view sourceRect:(CGRect)sourceRect openInOtherApplication:(void (^)(NSURL *packageURL))openInOtherApplication
{
    if (path.length == 0 || ![self isApplicationPackageAtPath:path document:document])
        return false;
    
    NSString *fileName = document.fileName.length != 0 ? document.fileName : [path lastPathComponent];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^
    {
        NSDictionary *info = [OGUpdateArchive applicationInfoFromArchiveAtPath:path];
        NSString *packagePath = [path.pathExtension.lowercaseString isEqualToString:TGApplicationPackageExtension] ? path : ([self linkPackageAtPath:path name:fileName directoryName:TGApplicationPackageOpenDirectoryName] ?: path);
        TGDispatchOnMainThread(^
        {
            if (view.window != nil)
                [self presentForPackageAtPath:packagePath info:info fileName:fileName inView:view sourceRect:sourceRect openInOtherApplication:openInOtherApplication];
        });
    });
    return true;
}

+ (void)presentForPackageAtPath:(NSString *)packagePath info:(NSDictionary *)info fileName:(NSString *)fileName inView:(UIView *)view sourceRect:(CGRect)sourceRect openInOtherApplication:(void (^)(NSURL *packageURL))openInOtherApplication
{
    UIApplication *application = [UIApplication sharedApplication];
    NSString *bundleIdentifier = [self stringForKey:@"CFBundleIdentifier" inInfo:info];
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    if (bundleIdentifier != nil && [OGPackageInstaller isAvailable])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramPackage.Install") action:TGApplicationPackageInstallAction]];
    if ([application canOpenURL:[self URLForPath:packagePath action:TGApplicationPackageIFileAction]])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:[NSString stringWithFormat:TGLocalized(@"OnegramPackage.ContinueIn"), @"iFile"] action:TGApplicationPackageIFileAction]];
    if ([application canOpenURL:[self URLForPath:packagePath action:TGApplicationPackageFilzaAction]])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:[NSString stringWithFormat:TGLocalized(@"OnegramPackage.ContinueIn"), @"Filza"] action:TGApplicationPackageFilzaAction]];
    
    NSURL *packageURL = [NSURL fileURLWithPath:packagePath];
    if (actions.count == 0)
    {
        openInOtherApplication(packageURL);
        return;
    }
    
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 32000
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.FileOpenIn") action:TGApplicationPackageOtherAction]];
#endif
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:TGApplicationPackageCancelAction type:TGActionSheetActionTypeCancel]];
    
    NSString *title = [self titleForInfo:info fileName:fileName];
    NSString *note = [self noteForInfo:info];
    TGActionSheet *sheet = [[TGActionSheet alloc] initWithTitle:note == nil ? title : [NSString stringWithFormat:@"%@\n%@", title, note] actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if ([action isEqualToString:TGApplicationPackageInstallAction])
            [self installPackageAtPath:packagePath bundleIdentifier:bundleIdentifier title:title];
        else if ([action isEqualToString:TGApplicationPackageOtherAction])
            openInOtherApplication(packageURL);
        else if (![action isEqualToString:TGApplicationPackageCancelAction])
            [application openURL:[self URLForPath:packagePath action:action]];
    } target:view];
    
    if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad)
        [sheet showFromRect:sourceRect inView:view animated:true];
    else
        [sheet showInView:view];
}

+ (dispatch_queue_t)installQueue
{
    static dispatch_queue_t queue = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        queue = dispatch_queue_create("org.onegram.package-installer", NULL);
    });
    return queue;
}

+ (void)installPackageAtPath:(NSString *)packagePath bundleIdentifier:(NSString *)bundleIdentifier title:(NSString *)title
{
    TGApplicationPackageProgressView *progressView = [[TGApplicationPackageProgressView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 230.0f, 30.0f)];
    [TGCustomAlertView presentAlertWithTitle:[NSString stringWithFormat:TGLocalized(@"OnegramPackage.Installing"), title] customView:progressView cancelButtonTitle:TGLocalized(@"OnegramPackage.Hide") okButtonTitle:nil completionBlock:nil disableKeyboardWorkaround:false];
    
    dispatch_async([self installQueue], ^
    {
        NSError *error = nil;
        NSString *installPath = [self linkPackageAtPath:packagePath name:bundleIdentifier directoryName:TGApplicationPackageInstallDirectoryName];
        bool installed = installPath != nil && chmod([installPath fileSystemRepresentation], 0644) == 0 && [OGPackageInstaller installPackageAtPath:installPath bundleIdentifier:bundleIdentifier progress:^(float fraction)
        {
            TGDispatchOnMainThread(^
            {
                [progressView setFraction:fraction];
            });
        } error:&error];
        if (installPath != nil)
            [[[NSFileManager alloc] init] removeItemAtPath:installPath error:nil];
        TGLog(@"PACKAGE install identifier=%@ installed=%d error=%@", bundleIdentifier, (int)installed, error);
        
        TGDispatchOnMainThread(^
        {
            NSString *resultTitle = installed ? TGLocalized(@"OnegramPackage.Installed") : [NSString stringWithFormat:TGLocalized(@"OnegramPackage.Failed"), title];
            NSString *resultMessage = installed ? [NSString stringWithFormat:TGLocalized(@"OnegramPackage.InstalledInfo"), title] : [self messageForError:error];
            [TGCustomAlertView presentAlertWithTitle:resultTitle message:resultMessage cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
        });
    });
}

+ (NSString *)messageForError:(NSError *)error
{
    NSString *reason = [self stringForKey:OGPackageInstallerErrorReasonKey inInfo:error.userInfo];
    NSString *messageKey = reason == nil ? nil : @{
        @"ApplicationVerificationFailed": @"OnegramPackage.Error.Verification",
        @"DeviceOSVersionTooLow": @"OnegramPackage.Error.Version",
        @"IncorrectArchitecture": @"OnegramPackage.Error.Architecture",
        @"DeviceFamilyNotSupported": @"OnegramPackage.Error.Device"
    }[reason];
    NSString *description = [self stringForKey:OGPackageInstallerErrorDescriptionKey inInfo:error.userInfo];
    NSString *details = description == nil ? reason : [NSString stringWithFormat:@"%@: %@", reason, description];
    if (messageKey != nil)
        return [NSString stringWithFormat:@"%@\n\n%@", TGLocalized(messageKey), details];
    if (reason != nil)
        return details;
    if (error == nil || [error.domain isEqualToString:OGPackageInstallerErrorDomain])
        return TGLocalized(@"OnegramPackage.Error.Generic");
    return error.localizedDescription;
}

@end
