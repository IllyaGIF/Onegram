/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import "TGCollectionMenuView.h"
#import "TGCollectionMenuLayout.h"

#import "TGEditableCollectionItemView.h"

@interface UIScrollView () <UIGestureRecognizerDelegate>

@end

@interface TGCollectionMenuView ()
{
    bool _userRequestedEditing;
    NSIndexPath *_editingCellIndexPath;
    
    CFAbsoluteTime _disableTouchesStartTime;
    CGSize _validSize;
}

@end

@implementation TGCollectionMenuView

- (instancetype)initWithFrame:(CGRect)frame collectionViewLayout:(PSUICollectionViewLayout *)layout
{
    self = [super initWithFrame:frame collectionViewLayout:layout];
    if (self != nil)
    {
        _allowEditingCells = true;
    }
    return self;
}

- (void)setContentHost:(UIView<TGCollectionMenuViewHost> *)contentHost
{
    _contentHost = contentHost;
    if (contentHost == nil)
        return;
    self.dataSource = nil;
    self.delegate = nil;
    self.alwaysBounceVertical = false;
    self.scrollEnabled = false;
    self.scrollsToTop = false;
    self.delaysContentTouches = false;
    TGCollectionMenuLayout *layout = (TGCollectionMenuLayout *)self.collectionViewLayout;
    if ([layout isKindOfClass:[TGCollectionMenuLayout class]])
    {
        layout.longPressGestureRecognizer.enabled = false;
        layout.panGestureRecognizer.enabled = false;
    }
}

- (void)setScrollEnabled:(BOOL)scrollEnabled
{
    [super setScrollEnabled:scrollEnabled && _contentHost == nil];
}

- (void)setContentInset:(UIEdgeInsets)contentInset
{
    [super setContentInset:contentInset];
    [_contentHost collectionMenuViewLayoutChanged:self];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    UIView<TGCollectionMenuViewHost> *host = _contentHost;
    if (host == nil)
        return;
    CGRect bounds = self.bounds;
    if (!CGRectEqualToRect(host.frame, bounds))
        host.frame = bounds;
    [host collectionMenuViewLayoutChanged:self];
}

- (void)updateVisibleItemsNow
{
    if (_contentHost != nil)
        return;
    CGRect bounds = self.bounds;
    [self setBounds:CGRectOffset(bounds, 0.0f, 0.1f)];
    [self setBounds:bounds];
    [self layoutSubviews];
}

- (void)setBounds:(CGRect)bounds
{
    [super setBounds:bounds];
    
    if (isnan(bounds.origin.x)) {
        bounds.origin.x = 0.0f;
    }
    if (isnan(bounds.origin.y)) {
        bounds.origin.y = 0.0f;
    }
    if (isnan(bounds.size.width)) {
        bounds.size.width = 0.0f;
    }
    if (isnan(bounds.size.height)) {
        bounds.size.height = 0.0f;
    }
    
    if (!CGSizeEqualToSize(_validSize, bounds.size)) {
        _validSize = bounds.size;
        if (_layoutForSize) {
            _layoutForSize(bounds.size);
        }
    }
}

- (void)setFrame:(CGRect)frame {
    [super setFrame:frame];
    
    if (!CGSizeEqualToSize(_validSize, frame.size)) {
        _validSize = frame.size;
        if (_layoutForSize) {
            _layoutForSize(frame.size);
        }
    }
}

- (void)performBatchUpdates:(void (^)(void))updates completion:(void (^)(BOOL finished))completion
{
    UIView<TGCollectionMenuViewHost> *host = _contentHost;
    if (host == nil)
    {
        [super performBatchUpdates:updates completion:completion];
        return;
    }
    if (updates != nil)
        updates();
    [host collectionMenuViewContentChanged:self];
    if (completion != nil)
        completion(true);
}

- (bool)forwardContentChange
{
    UIView<TGCollectionMenuViewHost> *host = _contentHost;
    if (host == nil)
        return false;
    [host collectionMenuViewContentChanged:self];
    return true;
}

- (void)insertSections:(NSIndexSet *)sections
{
    if (![self forwardContentChange])
        [super insertSections:sections];
}

- (void)deleteSections:(NSIndexSet *)sections
{
    if (![self forwardContentChange])
        [super deleteSections:sections];
}

- (void)reloadSections:(NSIndexSet *)sections
{
    if (![self forwardContentChange])
        [super reloadSections:sections];
}

- (void)moveSection:(NSInteger)section toSection:(NSInteger)newSection
{
    if (![self forwardContentChange])
        [super moveSection:section toSection:newSection];
}

- (void)insertItemsAtIndexPaths:(NSArray *)indexPaths
{
    if (![self forwardContentChange])
        [super insertItemsAtIndexPaths:indexPaths];
}

- (void)reloadItemsAtIndexPaths:(NSArray *)indexPaths
{
    if (![self forwardContentChange])
        [super reloadItemsAtIndexPaths:indexPaths];
}

- (void)moveItemAtIndexPath:(NSIndexPath *)indexPath toIndexPath:(NSIndexPath *)newIndexPath
{
    if (![self forwardContentChange])
        [super moveItemAtIndexPath:indexPath toIndexPath:newIndexPath];
}

- (void)selectItemAtIndexPath:(NSIndexPath *)indexPath animated:(BOOL)animated scrollPosition:(PSTCollectionViewScrollPosition)scrollPosition
{
    if (_contentHost == nil)
        [super selectItemAtIndexPath:indexPath animated:animated scrollPosition:scrollPosition];
}

- (void)deselectItemAtIndexPath:(NSIndexPath *)indexPath animated:(BOOL)animated
{
    if (_contentHost == nil)
        [super deselectItemAtIndexPath:indexPath animated:animated];
}

- (void)scrollToItemAtIndexPath:(NSIndexPath *)indexPath atScrollPosition:(PSTCollectionViewScrollPosition)scrollPosition animated:(BOOL)animated
{
    UIView<TGCollectionMenuViewHost> *host = _contentHost;
    if (host == nil)
        [super scrollToItemAtIndexPath:indexPath atScrollPosition:scrollPosition animated:animated];
    else
        [host collectionMenuView:self revealItemAtIndexPath:indexPath top:(scrollPosition & PSTCollectionViewScrollPositionTop) != 0];
}

- (void)focusItemAtIndexPath:(NSIndexPath *)indexPath
{
    UIView<TGCollectionMenuViewHost> *host = _contentHost;
    if (host != nil)
    {
        [host collectionMenuView:self focusItemAtIndexPath:indexPath];
        return;
    }
    [super scrollToItemAtIndexPath:indexPath atScrollPosition:PSTCollectionViewScrollPositionCenteredVertically animated:false];
    [self updateVisibleItemsNow];
    PSUICollectionViewCell *cell = [super cellForItemAtIndexPath:indexPath];
    if ([cell isKindOfClass:[TGCollectionItemView class]])
        [(TGCollectionItemView *)cell playFocusHighlight];
}

- (PSUICollectionViewCell *)cellForItemAtIndexPath:(NSIndexPath *)indexPath
{
    UIView<TGCollectionMenuViewHost> *host = _contentHost;
    return host == nil ? (PSUICollectionViewCell *)[super cellForItemAtIndexPath:indexPath] : [host collectionMenuView:self cellForItemAtIndexPath:indexPath];
}

- (NSArray *)visibleCells
{
    UIView<TGCollectionMenuViewHost> *host = _contentHost;
    return host == nil ? [super visibleCells] : [host visibleCellsInCollectionMenuView:self];
}

- (NSArray *)indexPathsForVisibleItems
{
    UIView<TGCollectionMenuViewHost> *host = _contentHost;
    return host == nil ? [super indexPathsForVisibleItems] : [host indexPathsForVisibleItemsInCollectionMenuView:self];
}

- (void)reloadData
{
    if ([self forwardContentChange])
        return;
    [super reloadData];
    [self updateVisibleItemsNow];
    [self layoutSubviews];
    
    CGPoint offset = self.contentOffset;
    UIEdgeInsets inset = self.contentInset;
    
    if (offset.y < -inset.top)
    {
        offset.y = -inset.top;
        CGRect bounds = self.bounds;
        bounds.origin.y = offset.y;
        self.bounds = bounds;
    }
}

- (BOOL)canCancelContentTouches
{
    return true;
}

- (BOOL)touchesShouldCancelInContentView:(UIView *)__unused view
{
    return true;
}

- (void)setEditing:(bool)editing
{
    [self setEditing:editing animated:false];
}

- (void)setEditing:(bool)editing animated:(bool)animated
{
    if (_editing != editing)
    {
        _userRequestedEditing = editing;
        
        _editing = editing;
        _editingCellIndexPath = nil;
        
        for (id cell in [self visibleCells])
        {
            if ([cell isKindOfClass:[TGEditableCollectionItemView class]])
            {
                [(TGEditableCollectionItemView *)cell setShowsDeleteIndicator:_userRequestedEditing && _allowEditingCells animated:animated];
                if (!_editing)
                    [(TGEditableCollectionItemView *)cell setShowsEditingOptions:false animated:animated];
            }
        }
        [_contentHost collectionMenuViewEditingChanged:self];
    }
}

- (void)setAllowEditingCells:(bool)allowEditingCells
{
    [self setAllowEditingCells:allowEditingCells animated:false];
}

- (void)setAllowEditingCells:(bool)allowEditingCells animated:(bool)animated
{
    if(_allowEditingCells != allowEditingCells)
    {
        _allowEditingCells = allowEditingCells;
        
        for (id cell in [self visibleCells])
        {
            if ([cell isKindOfClass:[TGEditableCollectionItemView class]])
            {
                [(TGEditableCollectionItemView *)cell setShowsDeleteIndicator:_userRequestedEditing && _allowEditingCells animated:animated];
                if (!_editing)
                    [(TGEditableCollectionItemView *)cell setShowsEditingOptions:false animated:animated];
            }
        }
        [_contentHost collectionMenuViewEditingChanged:self];
    }
}

- (void)_setEditingCell:(id)cell editing:(bool)editing
{
    NSIndexPath *indexPath = [self indexPathForCell:cell];
    if (indexPath != nil)
        [self _setEditingIndexPath:indexPath editing:editing];
}

- (void)_setEditingIndexPath:(NSIndexPath *)indexPath editing:(bool)editing
{
    if (editing)
    {
        if (!_editing)
        {
            _editing = true;
            
            id<TGCollectionMenuViewDelegate> delegate = (id<TGCollectionMenuViewDelegate>)self.delegate;
            if ([delegate respondsToSelector:@selector(collectionMenuViewDidEnterEditingMode:)])
                [delegate collectionMenuViewDidEnterEditingMode:self];
        }
        
        if (_editingCellIndexPath != nil && ![_editingCellIndexPath isEqual:indexPath])
        {
            TGEditableCollectionItemView *previousEditingCell = (TGEditableCollectionItemView *)[self cellForItemAtIndexPath:_editingCellIndexPath];
            if ([previousEditingCell isKindOfClass:[TGEditableCollectionItemView class]])
                [previousEditingCell setShowsEditingOptions:false animated:true];
        }
        
        _editingCellIndexPath = indexPath;
    }
    else if ([_editingCellIndexPath isEqual:indexPath])
    {
        _editingCellIndexPath = nil;
        
        _editing = _userRequestedEditing;
        
        if (!_editing)
        {
            id<TGCollectionMenuViewDelegate> delegate = (id<TGCollectionMenuViewDelegate>)self.delegate;
            if ([delegate respondsToSelector:@selector(collectionMenuViewDidLeaveEditingMode:)])
                [delegate collectionMenuViewDidLeaveEditingMode:self];
        }
    }
}

- (void)_selectCell:(id)cell
{
    NSIndexPath *indexPath = [self indexPathForCell:cell];
    if (indexPath != nil)
    {
        id<PSUICollectionViewDelegate> delegate = self.delegate;
        if (![delegate respondsToSelector:@selector(collectionView:shouldSelectItemAtIndexPath:)] || [delegate collectionView:self shouldSelectItemAtIndexPath:indexPath])
        {
            [self selectItemAtIndexPath:indexPath animated:false scrollPosition:UICollectionViewScrollPositionNone];
            
            if ([delegate respondsToSelector:@selector(collectionView:didSelectItemAtIndexPath:)])
                [delegate collectionView:self didSelectItemAtIndexPath:indexPath];
        }
    }
}

- (void)setupCellForEditing:(PSUICollectionViewCell *)cell
{
    if ([cell isKindOfClass:[TGEditableCollectionItemView class]])
    {
        [(TGEditableCollectionItemView *)cell setShowsDeleteIndicator:_userRequestedEditing && _allowEditingCells animated:false];
        if (!_editing)
            [(TGEditableCollectionItemView *)cell setShowsEditingOptions:false animated:false];
    }
}

- (void)deleteItemsAtIndexPaths:(NSArray *)indexPaths
{
    if ([self forwardContentChange])
        return;
    if (_editingCellIndexPath != nil && [indexPaths containsObject:_editingCellIndexPath])
    {
        _editingCellIndexPath = nil;
        
        _editing = _userRequestedEditing;
        
        if (!_editing)
        {
            id<TGCollectionMenuViewDelegate> delegate = (id<TGCollectionMenuViewDelegate>)self.delegate;
            if ([delegate respondsToSelector:@selector(collectionMenuViewDidLeaveEditingMode:)])
                [delegate collectionMenuViewDidLeaveEditingMode:self];
        }
    }
    
    [super deleteItemsAtIndexPaths:indexPaths];
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    if (_editingCellIndexPath != nil)
    {
        PSUICollectionViewCell *cell = [self cellForItemAtIndexPath:_editingCellIndexPath];
        if (cell == nil)
        {
            [self _setEditingIndexPath:_editingCellIndexPath editing:false];
            
            return nil;
        }
        else
        {
            CGRect frame = cell.frame;
            
            UIView *cellResult = [cell hitTest:CGPointMake(point.x - frame.origin.x, point.y - frame.origin.y) withEvent:event];
            if (cellResult == nil)
            {
                if ([cell isKindOfClass:[TGEditableCollectionItemView class]])
                    [(TGEditableCollectionItemView *)cell setShowsEditingOptions:false animated:true];
                
                [self _setEditingCell:cell editing:false];
                
                _disableTouchesStartTime = CFAbsoluteTimeGetCurrent();
                
                return nil;
            }
            return cellResult;
        }
    }
    
    if (ABS(CFAbsoluteTimeGetCurrent() - _disableTouchesStartTime) < 0.3)
        return nil;
    
    return [super hitTest:point withEvent:event];
}

- (void)setContentOffset:(CGPoint)contentOffset
{
    if (self.blockScrolling && fabs(-contentOffset.y - self.contentInset.top) > 1.0f)
        return;
    [super setContentOffset:contentOffset];
}

- (void)setContentOffset:(CGPoint)contentOffset animated:(BOOL)animated
{
    UIView<TGCollectionMenuViewHost> *host = _contentHost;
    if (host != nil)
    {
        if (contentOffset.y <= -self.contentInset.top + 1.0f)
            [host collectionMenuView:self revealItemAtIndexPath:nil top:true];
        return;
    }
    if (self.blockScrolling && fabs(-contentOffset.y - self.contentInset.top) > 1.0f)
        return;
    [super setContentOffset:contentOffset animated:animated];
}

@end
