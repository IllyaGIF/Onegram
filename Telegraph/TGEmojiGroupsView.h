#import <UIKit/UIKit.h>

#import "TGEmojiGroupsSignals.h"

@interface TGEmojiGroupsView : UIView

@property (nonatomic, strong) UIColor *iconColor;
@property (nonatomic, strong) UIColor *selectionColor;
@property (nonatomic, strong, readonly) TGEmojiGroup *selectedGroup;
@property (nonatomic, copy) void (^groupSelected)(TGEmojiGroup *group);

- (instancetype)initWithKind:(TGEmojiGroupsKind)kind;

- (void)loadIfNeeded;
- (void)clearSelection;

@end
