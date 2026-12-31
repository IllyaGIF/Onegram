#import <Foundation/Foundation.h>

extern NSString *const TGSessionReviewsUpdatedNotification;

@interface TGSessionReview : NSObject

@property (nonatomic, readonly) int64_t sessionHash;
@property (nonatomic, strong, readonly) NSString *device;
@property (nonatomic, strong, readonly) NSString *location;

@end

@interface TGSessionReviews : NSObject

+ (NSArray *)pendingReviews;
+ (void)addReviewWithSessionHash:(int64_t)sessionHash device:(NSString *)device location:(NSString *)location date:(int32_t)date;
+ (void)removeReviewWithSessionHash:(int64_t)sessionHash;
+ (void)confirmReview:(TGSessionReview *)review;
+ (void)rejectReview:(TGSessionReview *)review;

+ (NSString *)titleForReviews:(NSArray *)reviews;
+ (NSString *)textForReview:(TGSessionReview *)review;

@end
