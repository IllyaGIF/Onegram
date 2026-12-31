#import "TGStoryScheduler.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../OnegramPlatform/OGPlatformUIKit.h"

#import "TGAppDelegate.h"
#import "TGCustomAlertView.h"
#import "TGStoriesStore.h"
#import "TGTelegraph.h"
#import "TGUploadFileSignals.h"

NSString *const TGStorySchedulerDidChangeNotification = @"TGStorySchedulerDidChangeNotification";

static NSString *const TGStorySchedulerNotificationKey = @"scheduledStory";
static const CGFloat TGStorySchedulerPreviewSide = 120.0f;

@implementation TGScheduledStory

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        int64_t randomId = 0;
        arc4random_buf(&randomId, sizeof(randomId));
        _identifier = [[NSString alloc] initWithFormat:@"%llx", (unsigned long long)randomId];
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super init];
    if (self != nil)
    {
        _identifier = [coder decodeObjectForKey:@"identifier"];
        _video = [coder decodeBoolForKey:@"video"];
        _duration = [coder decodeDoubleForKey:@"duration"];
        _dimensions = [coder decodeCGSizeForKey:@"dimensions"];
        _caption = [coder decodeObjectForKey:@"caption"];
        _captionEntities = [coder decodeObjectForKey:@"captionEntities"];
        _stickers = [coder decodeObjectForKey:@"stickers"];
        _audience = [coder decodeObjectForKey:@"audience"] ?: [[TGStoryAudience alloc] initWithPrivacy:(TGStoryPrivacy)[coder decodeIntForKey:@"privacy"] peerIds:nil];
        _period = [coder decodeInt32ForKey:@"period"];
        _pinned = [coder decodeBoolForKey:@"pinned"];
        _date = [coder decodeDoubleForKey:@"date"];
        _failed = [coder decodeBoolForKey:@"failed"];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_identifier forKey:@"identifier"];
    [coder encodeBool:_video forKey:@"video"];
    [coder encodeDouble:_duration forKey:@"duration"];
    [coder encodeCGSize:_dimensions forKey:@"dimensions"];
    [coder encodeObject:_caption forKey:@"caption"];
    [coder encodeObject:_captionEntities forKey:@"captionEntities"];
    [coder encodeObject:_stickers forKey:@"stickers"];
    [coder encodeObject:_audience forKey:@"audience"];
    [coder encodeInt32:_period forKey:@"period"];
    [coder encodeBool:_pinned forKey:@"pinned"];
    [coder encodeDouble:_date forKey:@"date"];
    [coder encodeBool:_failed forKey:@"failed"];
}

@end

@interface TGStoryScheduler ()
{
    int64_t _accountUserId;
    NSMutableArray *_stories;
    TGScheduledStory *_publishingStory;
    SMetaDisposable *_publishDisposable;
    NSTimer *_timer;
    OGPlatformBackgroundTaskIdentifier _backgroundTask;
}

@end

@implementation TGStoryScheduler

+ (TGStoryScheduler *)instance
{
    static TGStoryScheduler *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        instance = [[TGStoryScheduler alloc] init];
    });
    return instance;
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _publishDisposable = [[SMetaDisposable alloc] init];
        _backgroundTask = OGPlatformBackgroundTaskInvalid;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updateReminders) name:@"UIApplicationDidEnterBackgroundNotification" object:nil];
    }
    return self;
}

- (NSString *)directory
{
    return [[[TGAppDelegate documentsPath] stringByAppendingPathComponent:@"scheduled-stories"] stringByAppendingPathComponent:[[NSString alloc] initWithFormat:@"%lld", _accountUserId]];
}

- (NSString *)indexPath
{
    return [[self directory] stringByAppendingPathComponent:@"index"];
}

- (NSString *)mediaPathForStory:(TGScheduledStory *)story
{
    return [[self directory] stringByAppendingPathComponent:[story.identifier stringByAppendingPathExtension:story.video ? @"mp4" : @"jpg"]];
}

- (NSString *)previewPathForStory:(TGScheduledStory *)story
{
    return [[self directory] stringByAppendingPathComponent:[story.identifier stringByAppendingString:@"-preview.jpg"]];
}

- (NSMutableArray *)storedStories
{
    NSMutableArray *stories = [[NSMutableArray alloc] init];
    id stored = nil;
    @try
    {
        stored = [NSKeyedUnarchiver unarchiveObjectWithFile:[self indexPath]];
    }
    @catch (NSException *exception)
    {
        TGLog(@"TGStoryScheduler couldn't read the scheduled stories: %@", exception);
    }
    if (![stored isKindOfClass:[NSArray class]])
        return stories;
    for (TGScheduledStory *story in stored)
    {
        if ([story isKindOfClass:[TGScheduledStory class]] && [story.identifier isKindOfClass:[NSString class]] && story.identifier.length != 0)
            [stories addObject:story];
    }
    return stories;
}

- (NSMutableArray *)loadedStories
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    if (_stories == nil || userId != _accountUserId)
    {
        _accountUserId = userId;
        _stories = userId != 0 ? [self storedStories] : [[NSMutableArray alloc] init];
    }
    return _stories;
}

- (NSArray *)stories
{
    return [[self loadedStories] sortedArrayUsingComparator:^NSComparisonResult(TGScheduledStory *first, TGScheduledStory *second)
    {
        return [@(first.date) compare:@(second.date)];
    }];
}

- (UIImage *)previewImageForStory:(TGScheduledStory *)story
{
    return [UIImage imageWithContentsOfFile:[self previewPathForStory:story]];
}

- (bool)isPublishingStory:(TGScheduledStory *)story
{
    return story != nil && _publishingStory == story;
}

- (bool)save
{
    return [NSKeyedArchiver archiveRootObject:[self loadedStories] toFile:[self indexPath]];
}

- (void)storiesChanged
{
    [self updateTimer];
    [[NSNotificationCenter defaultCenter] postNotificationName:TGStorySchedulerDidChangeNotification object:self];
}

- (bool)addStory:(TGScheduledStory *)story photoData:(NSData *)photoData videoPath:(NSString *)videoPath previewImage:(UIImage *)previewImage
{
    NSMutableArray *stories = [self loadedStories];
    NSFileManager *fileManager = [NSFileManager defaultManager];
    if (_accountUserId == 0 || ![fileManager createDirectoryAtPath:[self directory] withIntermediateDirectories:true attributes:nil error:NULL])
        return false;
    NSString *mediaPath = [self mediaPathForStory:story];
    bool stored = story.video ? [fileManager copyItemAtPath:videoPath toPath:mediaPath error:NULL] : [photoData writeToFile:mediaPath atomically:true];
    [stories addObject:story];
    if (!stored || ![self save])
    {
        [stories removeObjectIdenticalTo:story];
        [fileManager removeItemAtPath:mediaPath error:NULL];
        return false;
    }
    if (previewImage != nil)
    {
        UIImage *preview = TGScaleImageToPixelSize(previewImage, TGScaleToFill(previewImage.size, CGSizeMake(TGStorySchedulerPreviewSide, TGStorySchedulerPreviewSide)));
        [UIImageJPEGRepresentation(preview, 0.8f) writeToFile:[self previewPathForStory:story] atomically:true];
    }
    [self storiesChanged];
    return true;
}

- (void)rescheduleStory:(TGScheduledStory *)story date:(NSTimeInterval)date
{
    if ([self isPublishingStory:story] || [[self loadedStories] indexOfObjectIdenticalTo:story] == NSNotFound)
        return;
    story.date = date;
    story.failed = false;
    [self save];
    [self storiesChanged];
}

- (void)removeStory:(TGScheduledStory *)story
{
    NSMutableArray *stories = [self loadedStories];
    if ([stories indexOfObjectIdenticalTo:story] == NSNotFound)
        return;
    if ([self isPublishingStory:story])
        [self finishPublishing];
    [stories removeObjectIdenticalTo:story];
    [self save];
    [[NSFileManager defaultManager] removeItemAtPath:[self mediaPathForStory:story] error:NULL];
    [[NSFileManager defaultManager] removeItemAtPath:[self previewPathForStory:story] error:NULL];
    [self storiesChanged];
}

- (void)updateTimer
{
    [_timer invalidate];
    _timer = nil;
    if (_publishingStory != nil)
        return;
    for (TGScheduledStory *story in [self stories])
    {
        if (story.failed)
            continue;
        _timer = [NSTimer scheduledTimerWithTimeInterval:MAX(0.1, story.date - [[NSDate date] timeIntervalSince1970]) target:self selector:@selector(publishDueStories) userInfo:nil repeats:false];
        return;
    }
}

- (void)publishDueStories
{
    [self updateReminders];
    if (_publishingStory != nil || TGTelegraphInstance.clientUserId == 0)
        return;
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    for (TGScheduledStory *story in [self stories])
    {
        if (!story.failed && story.date <= now)
        {
            [self publishStory:story];
            return;
        }
    }
    [self updateTimer];
}

- (SSignal *)publishSignalForStory:(TGScheduledStory *)story peerId:(int64_t)peerId
{
    NSString *path = [self mediaPathForStory:story];
    SSignal *uploadSignal = nil;
    if (story.video)
        uploadSignal = [TGUploadFileSignals uploadedFileWithPath:path liveData:nil mediaTypeTag:TGNetworkMediaTypeTagVideo];
    else
    {
        NSData *data = [NSData dataWithContentsOfFile:path];
        uploadSignal = data.length != 0 ? [TGUploadFileSignals uploadedFileWithData:data mediaTypeTag:TGNetworkMediaTypeTagImage] : [SSignal fail:nil];
    }
    SSignal *sendSignal = [uploadSignal mapToSignal:^SSignal *(TLInputFile *file)
    {
        if (story.video)
            return [TGStoriesSignals sendVideoStoryWithFile:file thumbnail:nil stickers:story.stickers duration:story.duration dimensions:story.dimensions peerId:peerId caption:story.caption entities:story.captionEntities audience:story.audience period:story.period pinned:story.pinned];
        return [TGStoriesSignals sendPhotoStoryWithFile:file stickers:story.stickers peerId:peerId caption:story.caption entities:story.captionEntities audience:story.audience period:story.period pinned:story.pinned];
    }];
    return [[[TGStoriesSignals canSendStory:peerId] catch:^SSignal *(__unused id error)
    {
        return [SSignal single:@1];
    }] mapToSignal:^SSignal *(NSNumber *remains)
    {
        return [remains intValue] > 0 ? sendSignal : [SSignal fail:@"limit"];
    }];
}

- (void)publishStory:(TGScheduledStory *)story
{
    if (_publishingStory != nil || [[self loadedStories] indexOfObjectIdenticalTo:story] == NSNotFound)
        return;
    int64_t peerId = _accountUserId;
    _publishingStory = story;
    story.failed = false;
    [self beginBackgroundTask];
    [self storiesChanged];

    __weak TGStoryScheduler *weakSelf = self;
    [_publishDisposable setDisposable:[[[self publishSignalForStory:story peerId:peerId] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *stories)
    {
        __strong TGStoryScheduler *strongSelf = weakSelf;
        if (![strongSelf isPublishingStory:story])
            return;
        [strongSelf removeStory:story];
        [[TGStoriesStore instance] addStories:stories forPeerId:peerId];
        [[TGStoriesStore instance] refresh];
        [strongSelf publishDueStories];
    } error:^(id error)
    {
        [weakSelf publishingOfStory:story failedWithError:error];
    } completed:^
    {
        [weakSelf publishingOfStory:story failedWithError:nil];
    }]];
}

- (void)publishingOfStory:(TGScheduledStory *)story failedWithError:(id)error
{
    if (![self isPublishingStory:story])
        return;
    story.failed = true;
    [self save];
    [self finishPublishing];
    [self storiesChanged];
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"OnegramStories.Scheduled") message:[error isEqual:@"limit"] ? TGLocalized(@"OnegramStories.LimitReached") : TGLocalized(@"OnegramStories.ScheduledFailed") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    [self publishDueStories];
}

- (void)finishPublishing
{
    _publishingStory = nil;
    [_publishDisposable setDisposable:nil];
    [self endBackgroundTask];
}

- (void)beginBackgroundTask
{
    __weak TGStoryScheduler *weakSelf = self;
    _backgroundTask = OGPlatformBeginBackgroundTask([UIApplication sharedApplication], ^
    {
        [weakSelf endBackgroundTask];
    });
}

- (void)endBackgroundTask
{
    OGPlatformBackgroundTaskIdentifier task = _backgroundTask;
    _backgroundTask = OGPlatformBackgroundTaskInvalid;
    OGPlatformEndBackgroundTask([UIApplication sharedApplication], task);
}

- (void)cancelReminders
{
    UIApplication *application = [UIApplication sharedApplication];
    for (id notification in OGPlatformScheduledLocalNotifications(application))
    {
        if (OGPlatformLocalNotificationUserInfo(notification)[TGStorySchedulerNotificationKey] != nil)
            OGPlatformCancelLocalNotification(application, notification);
    }
}

- (void)updateReminders
{
    [self cancelReminders];
    if ([UIApplication sharedApplication].applicationState != UIApplicationStateBackground)
        return;
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    for (TGScheduledStory *story in [self stories])
    {
        if (story.failed || story.date <= now)
            continue;
        id notification = OGPlatformCreateLocalNotification();
        OGPlatformSetLocalNotificationFireDate(notification, [NSDate dateWithTimeIntervalSince1970:story.date]);
        OGPlatformSetLocalNotificationAlertBody(notification, TGLocalized(@"OnegramStories.ScheduledReminder"));
        OGPlatformSetLocalNotificationSoundName(notification, OGPlatformDefaultLocalNotificationSoundName());
        OGPlatformSetLocalNotificationUserInfo(notification, @{TGStorySchedulerNotificationKey: story.identifier});
        OGPlatformScheduleLocalNotification([UIApplication sharedApplication], notification);
    }
}

- (void)reloadForAccountSwitch
{
    TGDispatchOnMainThread(^
    {
        [_timer invalidate];
        _timer = nil;
        [self finishPublishing];
        _stories = nil;
    });
}

@end
