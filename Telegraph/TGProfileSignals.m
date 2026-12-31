#import "TGProfileSignals.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGAppConfiguration.h"
#import "TGBusinessInfo.h"
#import "TGCachedUserData.h"
#import "TGDatabase.h"
#import "TGStoriesSignals.h"
#import "TGTLDynamic.h"
#import "TGTelegraph.h"
#import "TGUploadFileSignals.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMediaVideoConverter.h"

static const CGFloat TGProfilePhotoMinimumSide = 160.0f;
static const CGFloat TGProfilePhotoQuality = 0.6f;
static const double TGContactNoteDefaultLengthLimit = 128.0;

@implementation TGProfileSignals

+ (NSUInteger)contactNoteLengthLimit
{
    return (NSUInteger)TGAppConfigurationDouble([TGAppConfiguration currentConfiguration], @"contact_note_length_limit", TGContactNoteDefaultLengthLimit);
}

+ (SSignal *)confirmedRequestWithMethod:(NSString *)method parameters:(NSDictionary *)parameters
{
    return [[TGTLDynamicRpc requestSignalWithMethod:method parameters:parameters dynamicTypes:nil failOnFloodErrors:true] mapToSignal:^SSignal *(id result)
    {
        if (![result respondsToSelector:@selector(boolValue)] || ![result boolValue])
            return [SSignal fail:nil];
        return [SSignal single:@true];
    }];
}

+ (void)updateCachedDataForUserId:(int64_t)userId change:(TGCachedUserData *(^)(TGCachedUserData *data))change
{
    [TGDatabaseInstance() updateCachedUserData:userId block:^TGCachedUserData *(TGCachedUserData *data)
    {
        if (data == nil)
            data = [[TGCachedUserData alloc] initWithAbout:nil groupsInCommonCount:0 groupsInCommon:nil supportsCalls:false callsPrivate:false];
        return change(data);
    }];
}

+ (SSignal *)setBirthdayWithDay:(int32_t)day month:(int32_t)month year:(int32_t)year
{
    NSMutableDictionary *fields = [[NSMutableDictionary alloc] initWithDictionary:@{@"day": @(day), @"month": @(month)}];
    if (year != 0)
        fields[@"year"] = @(year);
    return [self confirmedRequestWithMethod:@"account.updateBirthday" parameters:@{@"birthday": [TGTLDynamicObject objectWithConstructor:@"birthday" fields:fields]}];
}

+ (SSignal *)removeBirthday
{
    return [self confirmedRequestWithMethod:@"account.updateBirthday" parameters:@{}];
}

+ (SSignal *)updateWorkHours:(TGBusinessWorkHours *)workHours
{
    NSMutableDictionary *parameters = [[NSMutableDictionary alloc] init];
    if (workHours != nil)
    {
        NSMutableArray *weeklyOpen = [[NSMutableArray alloc] init];
        for (NSUInteger index = 0; index + 1 < workHours.weeklyOpenMinutes.count; index += 2)
            [weeklyOpen addObject:[TGTLDynamicObject objectWithConstructor:@"businessWeeklyOpen" fields:@{@"start_minute": workHours.weeklyOpenMinutes[index], @"end_minute": workHours.weeklyOpenMinutes[index + 1]}]];
        parameters[@"business_work_hours"] = [TGTLDynamicObject objectWithConstructor:@"businessWorkHours" fields:@{@"timezone_id": workHours.timezoneId, @"weekly_open": weeklyOpen}];
    }
    int64_t userId = TGTelegraphInstance.clientUserId;
    return [[self confirmedRequestWithMethod:@"account.updateBusinessWorkHours" parameters:parameters] onNext:^(__unused id next)
    {
        [self updateCachedDataForUserId:userId change:^TGCachedUserData *(TGCachedUserData *data)
        {
            TGBusinessInfo *info = data.businessInfo;
            TGBusinessInfo *updatedInfo = workHours == nil && info.location == nil && info.intro == nil ? nil : [[TGBusinessInfo alloc] initWithWorkHours:workHours location:info.location intro:info.intro];
            return [data updateBusinessInfo:updatedInfo];
        }];
    }];
}

+ (SSignal *)updateNote:(NSString *)note forUserId:(int64_t)userId
{
    id inputUser = [TGStoriesSignals inputUserForUserId:userId];
    if (inputUser == nil)
        return [SSignal fail:nil];
    TGTLDynamicObject *noteText = [TGTLDynamicObject objectWithConstructor:@"textWithEntities" fields:@{@"text": note ?: @"", @"entities": @[]}];
    return [[self confirmedRequestWithMethod:@"contacts.updateContactNote" parameters:@{@"id": inputUser, @"note": noteText}] onNext:^(__unused id next)
    {
        [self updateCachedDataForUserId:userId change:^TGCachedUserData *(TGCachedUserData *data)
        {
            return [data updateContactNote:note.length == 0 ? nil : note];
        }];
    }];
}

+ (SSignal *)uploadedPhoto:(UIImage *)image
{
    if (MIN(image.size.width, image.size.height) < TGProfilePhotoMinimumSide)
        image = TGScaleImageToPixelSize(image, CGSizeMake(TGProfilePhotoMinimumSide, TGProfilePhotoMinimumSide));
    NSData *data = UIImageJPEGRepresentation(image, TGProfilePhotoQuality);
    if (data == nil)
        return [SSignal fail:nil];
    return [TGUploadFileSignals uploadedFileWithData:data mediaTypeTag:TGNetworkMediaTypeTagImage];
}

+ (SSignal *)updatePhotoWithMethod:(NSString *)method parameters:(NSDictionary *)parameters userId:(int64_t)userId
{
    return [[TGTLDynamicRpc requestSignalWithMethod:method parameters:parameters dynamicTypes:[NSSet setWithObject:@"photos.Photo"]] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]])
            return [SSignal fail:nil];
        [TGStoriesSignals processUsers:[result arrayField:@"users"] chats:nil];
        [TGDatabaseInstance() clearPeerProfilePhotos:userId];
        return [SSignal single:@true];
    }];
}

+ (SSignal *)updateContactPhotoWithFiles:(SSignal *)files suggestion:(bool)suggestion userId:(int64_t)userId
{
    id inputUser = [TGStoriesSignals inputUserForUserId:userId];
    if (inputUser == nil)
        return [SSignal fail:nil];
    return [[files mapToSignal:^SSignal *(NSDictionary *fileParameters)
    {
        NSMutableDictionary *parameters = [[NSMutableDictionary alloc] initWithDictionary:fileParameters];
        parameters[suggestion ? @"suggest" : @"save"] = @true;
        parameters[@"user_id"] = inputUser;
        return [self updatePhotoWithMethod:@"photos.uploadContactProfilePhoto" parameters:parameters userId:userId];
    }] onNext:^(__unused id next)
    {
        if (suggestion)
            return;
        [self updateCachedDataForUserId:userId change:^TGCachedUserData *(TGCachedUserData *data)
        {
            return [data updateHasPersonalPhoto:true];
        }];
    }];
}

+ (SSignal *)filesForPhoto:(UIImage *)image
{
    return [[self uploadedPhoto:image] map:^id(id inputFile)
    {
        return @{@"file": inputFile};
    }];
}

+ (SSignal *)setPhoto:(UIImage *)image forUserId:(int64_t)userId
{
    return [self updateContactPhotoWithFiles:[self filesForPhoto:image] suggestion:false userId:userId];
}

+ (SSignal *)suggestPhoto:(UIImage *)image toUserId:(int64_t)userId
{
    return [self updateContactPhotoWithFiles:[self filesForPhoto:image] suggestion:true userId:userId];
}

+ (SSignal *)uploadedVideoAsset:(AVAsset *)videoAsset adjustments:(TGVideoEditAdjustments *)adjustments
{
#if defined(ONEGRAM_ARMV6)
    return [SSignal fail:nil];
#else
    return [[[TGMediaVideoConverter convertAVAsset:videoAsset adjustments:adjustments watcher:nil inhibitAudio:true] filter:^bool(id value)
    {
        return [value isKindOfClass:[TGMediaVideoConversionResult class]];
    }] mapToSignal:^SSignal *(TGMediaVideoConversionResult *result)
    {
        NSString *path = result.fileURL.path;
        return [[TGUploadFileSignals uploadedFileWithPath:path liveData:nil mediaTypeTag:TGNetworkMediaTypeTagVideo] onDispose:^
        {
            [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
        }];
    }];
#endif
}

+ (SSignal *)updateContactPhoto:(UIImage *)coverImage videoAsset:(AVAsset *)videoAsset adjustments:(TGVideoEditAdjustments *)adjustments coverPosition:(NSTimeInterval)coverPosition suggestion:(bool)suggestion userId:(int64_t)userId
{
    SSignal *files = [[SSignal combineSignals:@[[self uploadedPhoto:coverImage], [self uploadedVideoAsset:videoAsset adjustments:adjustments]]] map:^id(NSArray *inputFiles)
    {
        return @{@"file": inputFiles[0], @"video": inputFiles[1], @"video_start_ts": @(coverPosition)};
    }];
    return [self updateContactPhotoWithFiles:files suggestion:suggestion userId:userId];
}

+ (SSignal *)resetPhotoForUserId:(int64_t)userId
{
    id inputUser = [TGStoriesSignals inputUserForUserId:userId];
    if (inputUser == nil)
        return [SSignal fail:nil];
    return [[self updatePhotoWithMethod:@"photos.uploadContactProfilePhoto" parameters:@{@"save": @true, @"user_id": inputUser} userId:userId] onNext:^(__unused id next)
    {
        [self updateCachedDataForUserId:userId change:^TGCachedUserData *(TGCachedUserData *data)
        {
            return [data updateHasPersonalPhoto:false];
        }];
    }];
}

+ (SSignal *)acceptSuggestedPhoto:(TGImageMediaAttachment *)photo
{
    TGTLDynamicObject *inputPhoto = [TGTLDynamicObject objectWithConstructor:@"inputPhoto" fields:@{@"id": @(photo.imageId), @"access_hash": @(photo.accessHash), @"file_reference": photo.originInfo.fileReference ?: [NSData data]}];
    return [self updatePhotoWithMethod:@"photos.updateProfilePhoto" parameters:@{@"id": inputPhoto} userId:TGTelegraphInstance.clientUserId];
}

@end
