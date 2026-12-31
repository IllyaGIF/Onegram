#import <UIKit/UIKit.h>

@class SSignal;
@class TGDocumentMediaAttachment;

@interface TGReactionEntry : NSObject

@property (nonatomic, strong, readonly) NSString *reaction;
@property (nonatomic, readonly) bool inactive;
@property (nonatomic, strong, readonly) TGDocumentMediaAttachment *appearAnimation;
@property (nonatomic, strong, readonly) TGDocumentMediaAttachment *selectAnimation;
@property (nonatomic, strong, readonly) TGDocumentMediaAttachment *activateAnimation;
@property (nonatomic, strong, readonly) TGDocumentMediaAttachment *effectAnimation;
@property (nonatomic, strong, readonly) TGDocumentMediaAttachment *aroundAnimation;
@property (nonatomic, strong, readonly) TGDocumentMediaAttachment *centerAnimation;

@end

@interface TGReactionSection : NSObject

@property (nonatomic, strong, readonly) NSString *title;
@property (nonatomic, strong, readonly) NSArray *reactions;

- (instancetype)initWithTitle:(NSString *)title reactions:(NSArray *)reactions;

@end

@interface TGReactionCatalog : NSObject

+ (SSignal *)loadedSignal;
+ (void)refreshIfNeeded;
+ (void)setNeedsRefresh;

+ (NSArray *)activeReactions;
+ (NSArray *)topReactions;
+ (NSArray *)recentReactions;
+ (TGReactionEntry *)entryForReaction:(NSString *)reaction;

+ (bool)animationsEnabled;
+ (void)prepareTopReactionsWithSide:(CGFloat)side;

@end
