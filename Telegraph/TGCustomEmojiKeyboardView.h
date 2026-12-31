#import <UIKit/UIKit.h>

#import "TGEmojiGroupsSignals.h"

@class TGPresentation;
@class TGCustomEmojiItem;

@interface TGCustomEmojiKeyboardView : UIView

@property (nonatomic, strong) TGPresentation *presentation;
@property (nonatomic) UIEdgeInsets contentInset;
@property (nonatomic) bool hidesHint;
@property (nonatomic, strong) NSArray *featuredItems;
@property (nonatomic, strong) NSString *featuredTitle;
@property (nonatomic, strong) NSArray *collectibleItems;
@property (nonatomic, strong) NSString *collectibleTitle;
@property (nonatomic, strong) NSString *hintText;
@property (nonatomic, copy) void (^itemSelected)(TGCustomEmojiItem *item, UIImage *image);
@property (nonatomic, copy) void (^itemLongPressed)(TGCustomEmojiItem *item);

@property (nonatomic) TGEmojiGroupsKind groupsKind;
@property (nonatomic, copy) void (^searchActivityChanged)(bool active);

- (void)loadIfNeeded;
- (void)endSearch;

@end
