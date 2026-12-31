/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import <Foundation/Foundation.h>

@class TGCollectionItemView;
@class TGPresentation;

@class TGCollectionItem;

@protocol TGCollectionItemContentObserver <NSObject>

- (void)collectionItemContentChanged:(TGCollectionItem *)item;

@end

@interface TGCollectionItem : NSObject

@property (nonatomic) bool highlightable;
@property (nonatomic) bool highlightDisabled;
@property (nonatomic) bool selectable;
@property (nonatomic) bool deselectAutomatically;
@property (nonatomic) bool transparent;
@property (nonatomic) bool groupedInTelegramStyle;
@property (nonatomic) bool ignoreSeparatorInset;
@property (nonatomic, copy) NSString *linkAlias;
@property (nonatomic, copy) bool (^canBeMovedToSectionAtIndex)(NSUInteger, NSUInteger);
@property (nonatomic, strong) TGPresentation *presentation;

@property (nonatomic) TGCollectionItemView *view;

@property (nonatomic, weak) id<TGCollectionItemContentObserver> contentObserver;

- (void)contentChanged;

- (Class)itemViewClass;

- (TGCollectionItemView *)dequeueItemView:(PSUICollectionView *)collectionView registeredIdentifiers:(NSMutableSet *)registeredIdentifiers forIndexPath:(NSIndexPath *)indexPath;
- (CGSize)itemSizeForContainerSize:(CGSize)containerSize;
- (bool)scalesWithInterface;
- (bool)spansContainerWidth;
- (CGSize)itemSizeForContainerSize:(CGSize)containerSize safeAreaInset:(UIEdgeInsets)safeAreaInset;

- (void)bindView:(TGCollectionItemView *)view;
- (void)unbindView;
- (TGCollectionItemView *)boundView;
- (void)itemSelected:(id)actionTarget;
- (bool)itemWantsMenu;
- (bool)itemCanPerformAction:(SEL)action;
- (void)itemPerformAction:(SEL)action;

@end
