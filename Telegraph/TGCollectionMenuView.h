/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import <UIKit/UIKit.h>

@class TGCollectionMenuView;

@protocol TGCollectionMenuViewDelegate <PSUICollectionViewDelegate>

@optional

- (void)collectionMenuViewDidEnterEditingMode:(TGCollectionMenuView *)collectionMenuView;
- (void)collectionMenuViewDidLeaveEditingMode:(TGCollectionMenuView *)collectionMenuView;

@end

@protocol TGCollectionMenuViewHost <NSObject>

- (void)collectionMenuViewContentChanged:(TGCollectionMenuView *)collectionMenuView;
- (void)collectionMenuViewLayoutChanged:(TGCollectionMenuView *)collectionMenuView;
- (void)collectionMenuViewEditingChanged:(TGCollectionMenuView *)collectionMenuView;
- (void)collectionMenuView:(TGCollectionMenuView *)collectionMenuView revealItemAtIndexPath:(NSIndexPath *)indexPath top:(bool)top;
- (void)collectionMenuView:(TGCollectionMenuView *)collectionMenuView focusItemAtIndexPath:(NSIndexPath *)indexPath;
- (PSUICollectionViewCell *)collectionMenuView:(TGCollectionMenuView *)collectionMenuView cellForItemAtIndexPath:(NSIndexPath *)indexPath;
- (NSArray *)visibleCellsInCollectionMenuView:(TGCollectionMenuView *)collectionMenuView;
- (NSArray *)indexPathsForVisibleItemsInCollectionMenuView:(TGCollectionMenuView *)collectionMenuView;

@end

@interface TGCollectionMenuView : PSUICollectionView

@property (nonatomic, weak) UIView<TGCollectionMenuViewHost> *contentHost;

@property (nonatomic) bool editing;
@property (nonatomic) bool allowEditingCells;
@property (nonatomic) bool blockScrolling;

@property (nonatomic, copy) void (^layoutForSize)(CGSize size);

- (void)setEditing:(bool)editing animated:(bool)animated;
- (void)setAllowEditingCells:(bool)allowEditingCells animated:(bool)animated;

- (void)_setEditingCell:(id)cell editing:(bool)editing;
- (void)_selectCell:(id)cell;
- (void)setupCellForEditing:(PSUICollectionViewCell *)cell;
- (void)updateVisibleItemsNow;
- (void)focusItemAtIndexPath:(NSIndexPath *)indexPath;

@end
