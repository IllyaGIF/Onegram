#import <UIKit/UIKit.h>

@class TGPresentation;

typedef enum {
    TGArticleToolbarItemUndo = 0,
    TGArticleToolbarItemRedo,
    TGArticleToolbarItemHeading,
    TGArticleToolbarItemList,
    TGArticleToolbarItemTable,
    TGArticleToolbarItemMedia,
    TGArticleToolbarItemFormula,
    TGArticleToolbarItemBold,
    TGArticleToolbarItemItalic,
    TGArticleToolbarItemUnderline,
    TGArticleToolbarItemStrike,
    TGArticleToolbarItemSpoiler,
    TGArticleToolbarItemLink,
    TGArticleToolbarItemDivider,
    TGArticleToolbarItemDelete
} TGArticleToolbarItem;

@interface TGArticleToolbarView : UIView

@property (nonatomic, copy) void (^itemPressed)(TGArticleToolbarItem item);

- (instancetype)initWithPresentation:(TGPresentation *)presentation;
- (void)setItem:(TGArticleToolbarItem)item enabled:(bool)enabled selected:(bool)selected;

+ (CGFloat)preferredHeight;

@end
