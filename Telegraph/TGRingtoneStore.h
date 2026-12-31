#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@class TGDocumentMediaAttachment;

extern NSString *const TGRingtoneErrorTooLong;
extern NSString *const TGRingtoneErrorTooLarge;

@interface TGRingtone : NSObject

@property (nonatomic, readonly) int32_t soundId;
@property (nonatomic, readonly) bool isBundledByTelegram;
@property (nonatomic, strong, readonly) NSString *title;
@property (nonatomic, strong, readonly) TGDocumentMediaAttachment *document;

+ (NSString *)titleForDocument:(TGDocumentMediaAttachment *)document;

@end

@interface TGRingtoneStore : NSObject

+ (bool)isCloudSoundId:(int32_t)soundId;
+ (int32_t)soundIdForDocumentId:(int64_t)documentId;
+ (int64_t)documentIdForSoundId:(int32_t)soundId;
+ (NSString *)titleForSoundId:(int32_t)soundId;

+ (NSURL *)playableURLForSoundId:(int32_t)soundId;
+ (NSString *)notificationSoundNameForSoundId:(int32_t)soundId;

+ (int32_t)maximumDuration;
+ (int32_t)maximumSize;

+ (NSArray *)cachedRingtones;
+ (SSignal *)savedRingtones;
+ (SSignal *)downloadedSoundForRingtone:(TGRingtone *)ringtone;
+ (SSignal *)uploadRingtoneAtPath:(NSString *)path fileName:(NSString *)fileName;
+ (SSignal *)suitableDocumentsInChats;
+ (SSignal *)saveDocument:(TGDocumentMediaAttachment *)document;
+ (SSignal *)removeRingtone:(TGRingtone *)ringtone;

+ (void)downloadSavedSounds;

@end
