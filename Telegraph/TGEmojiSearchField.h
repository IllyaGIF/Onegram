#import <UIKit/UIKit.h>

#import "TGEmojiGroupsSignals.h"

@class TGPresentation;

@interface TGEmojiSearchField : UIView

+ (CGFloat)height;

@property (nonatomic, strong) TGPresentation *presentation;
@property (nonatomic, strong) NSString *placeholder;
@property (nonatomic, readonly) bool isActive;

@property (nonatomic, copy) void (^activityChanged)(bool active);
@property (nonatomic, copy) void (^queryChanged)(NSString *query);
@property (nonatomic, copy) void (^groupSelected)(TGEmojiGroup *group);

- (instancetype)initWithKind:(TGEmojiGroupsKind)kind;

- (void)loadIfNeeded;
- (void)deactivate;

@end
