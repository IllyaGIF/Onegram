#import <UIKit/UIKit.h>

#import "TGStoriesSignals.h"

extern NSString *const TGStorySchedulerDidChangeNotification;

@interface TGScheduledStory : NSObject <NSCoding>

@property (nonatomic, strong, readonly) NSString *identifier;
@property (nonatomic) bool video;
@property (nonatomic) NSTimeInterval duration;
@property (nonatomic) CGSize dimensions;
@property (nonatomic, strong) NSString *caption;
@property (nonatomic, strong) NSArray *captionEntities;
@property (nonatomic, strong) NSArray *stickers;
@property (nonatomic, strong) TGStoryAudience *audience;
@property (nonatomic) int32_t period;
@property (nonatomic) bool pinned;
@property (nonatomic) NSTimeInterval date;
@property (nonatomic) bool failed;

@end

@interface TGStoryScheduler : NSObject

+ (TGStoryScheduler *)instance;

- (NSArray *)stories;
- (UIImage *)previewImageForStory:(TGScheduledStory *)story;
- (bool)isPublishingStory:(TGScheduledStory *)story;

- (bool)addStory:(TGScheduledStory *)story photoData:(NSData *)photoData videoPath:(NSString *)videoPath previewImage:(UIImage *)previewImage;
- (void)rescheduleStory:(TGScheduledStory *)story date:(NSTimeInterval)date;
- (void)publishStory:(TGScheduledStory *)story;
- (void)removeStory:(TGScheduledStory *)story;

- (void)publishDueStories;
- (void)updateReminders;
- (void)reloadForAccountSwitch;

@end
