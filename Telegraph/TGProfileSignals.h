#import <UIKit/UIKit.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@class AVAsset;
@class TGBusinessWorkHours;
@class TGImageMediaAttachment;
@class TGVideoEditAdjustments;

@interface TGProfileSignals : NSObject

+ (SSignal *)setBirthdayWithDay:(int32_t)day month:(int32_t)month year:(int32_t)year;
+ (SSignal *)removeBirthday;
+ (SSignal *)updateWorkHours:(TGBusinessWorkHours *)workHours;
+ (SSignal *)updateNote:(NSString *)note forUserId:(int64_t)userId;
+ (SSignal *)setPhoto:(UIImage *)image forUserId:(int64_t)userId;
+ (SSignal *)suggestPhoto:(UIImage *)image toUserId:(int64_t)userId;
+ (SSignal *)updateContactPhoto:(UIImage *)coverImage videoAsset:(AVAsset *)videoAsset adjustments:(TGVideoEditAdjustments *)adjustments coverPosition:(NSTimeInterval)coverPosition suggestion:(bool)suggestion userId:(int64_t)userId;
+ (SSignal *)resetPhotoForUserId:(int64_t)userId;
+ (SSignal *)acceptSuggestedPhoto:(TGImageMediaAttachment *)photo;
+ (NSUInteger)contactNoteLengthLimit;

@end
