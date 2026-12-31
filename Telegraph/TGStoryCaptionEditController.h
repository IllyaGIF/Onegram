#import "TGCollectionMenuController.h"

@class TGStoryItem;

@interface TGStoryCaptionEditController : TGCollectionMenuController

@property (nonatomic, copy) void (^completion)(bool changed);

- (instancetype)initWithStory:(TGStoryItem *)story;

@end
