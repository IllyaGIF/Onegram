/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import <UIKit/UIKit.h>

#import "TGCollectionMenuSectionList.h"

typedef enum {
    TGCollectionItemViewPositionFirstInBlock = 1,
    TGCollectionItemViewPositionLastInBlock = 2,
    TGCollectionItemViewPositionMiddleInBlock = 4,
    TGCollectionItemViewPositionIncludeNextSeparator = 8
} TGCollectionItemViewPosition;

@class TGCollectionItem;
@class TGPresentation;
@class OGSettingsAppearance;

#ifdef __cplusplus
extern "C" {
#endif

CGFloat TGCollectionItemViewGroupedWidth(CGFloat containerWidth);
CGFloat TGCollectionItemViewPadSideMargin(CGFloat containerWidth);
UIEdgeInsets TGCollectionItemViewTelegramContentInset(UIEdgeInsets safeAreaInset);

#ifdef __cplusplus
}
#endif

@interface TGCollectionItemView : PSUICollectionViewCell
{
    UIView *_topStripeView;
    UIView *_bottomStripeView;
    
    int _itemPosition;
}


@property (nonatomic) bool ignoreSeparatorInset;

@property (nonatomic) UIEdgeInsets safeAreaInset;
@property (nonatomic) CGFloat separatorInset;
@property (nonatomic) UIEdgeInsets selectionInsets;
@property (nonatomic) CGFloat classicIOS6HorizontalInset;
@property (nonatomic, strong) OGSettingsAppearance *brandedGroupedAppearance;

@property (nonatomic, strong) TGCollectionItem *boundItem;
@property (nonatomic, strong) TGPresentation *presentation;

@property (nonatomic, assign) bool highlightDisabled;

- (void)setItemPosition:(int)itemPosition;
- (void)setItemPosition:(int)itemPosition animated:(bool)animated;

- (bool)usesBrandedGroupedSurface;
- (bool)usesCurrentGroupedInset;
- (UIColor *)cellBackgroundColor;
- (UIImage *)classicTelegramBackgroundImageSelected:(bool)selected;
- (void)updateGroupedBackground;
- (CGRect)classicIOS6GroupedFrame;

- (void)playFocusHighlight;

+ (CGFloat)classicIOS6DefaultHorizontalInset;

@end
