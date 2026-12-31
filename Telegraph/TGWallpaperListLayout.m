/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import "TGWallpaperListLayout.h"

#import "TGWallpaperItemsBackgroundDecorationView.h"
#import "TGPresentation.h"

static const CGFloat TGWallpaperListBackgroundPadding = 15.0f;

@interface TGWallpaperListLayout ()
{
    bool _updatingCollectionItems;
}

@end

@implementation TGWallpaperListLayout

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        [self registerClass:[TGWallpaperItemsBackgroundDecorationView class] forDecorationViewOfKind:@"TGWallpaperItemsBackgroundDecorationView"];
    }
    return self;
}

- (void)prepareForCollectionViewUpdates:(NSArray *)updateItems
{
    _updatingCollectionItems = true;
    
    [super prepareForCollectionViewUpdates:updateItems];
}

- (void)finalizeCollectionViewUpdates
{
    _updatingCollectionItems = false;
    
    [super finalizeCollectionViewUpdates];
}

- (PSUICollectionViewLayoutAttributes *)initialLayoutAttributesForAppearingItemAtIndexPath:(NSIndexPath *)itemIndexPath
{
    if (_updatingCollectionItems || itemIndexPath.section != 0)
        return [super initialLayoutAttributesForAppearingItemAtIndexPath:itemIndexPath];
    
    return nil;
}

- (PSUICollectionViewLayoutAttributes *)finalLayoutAttributesForDisappearingItemAtIndexPath:(NSIndexPath *)itemIndexPath
{
    if (_updatingCollectionItems || itemIndexPath.section != 0)
        return [super finalLayoutAttributesForDisappearingItemAtIndexPath:itemIndexPath];
    
    return [self layoutAttributesForItemAtIndexPath:itemIndexPath];
}

- (NSArray *)layoutAttributesForElementsInRect:(CGRect)rect
{
    NSMutableArray *array = [[NSMutableArray alloc] initWithArray:[super layoutAttributesForElementsInRect:rect]];
    
    if ([TGPresentation materialStyle] || [self.collectionView numberOfSections] < 2 || [self.collectionView numberOfItemsInSection:1] == 0)
        return array;
    
    CGFloat backgroundTop = [self layoutAttributesForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:1]].frame.origin.y - TGWallpaperListBackgroundPadding;
    TGWallpaperItemsBackgroundDecorationAttributes *attributes = [TGWallpaperItemsBackgroundDecorationAttributes layoutAttributesForDecorationViewOfKind:[TGWallpaperItemsBackgroundDecorationView kind] withIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
    attributes.frame = CGRectMake(0.0f, backgroundTop, self.collectionView.frame.size.width, self.collectionViewContentSize.height - backgroundTop - 32.0f);
    attributes.zIndex = -1;
    attributes.presentation = self.presentation;
    [array addObject:attributes];
    
    return array;
}

@end
