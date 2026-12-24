#import "TGStickerKeyboardTabPanel.h"

#import "LegacyComponentsInternal.h"

#import "TGStickerKeyboardTabCell.h"
#import "TGStickerKeyboardTabSettingsCell.h"

#import "TGStickerPack.h"

static bool TGStickerKeyboardTabPanelColorIsDark(UIColor *color)
{
    if (color == nil)
        return false;
    CGColorRef cgColor = color.CGColor;
    size_t count = CGColorGetNumberOfComponents(cgColor);
    const CGFloat *components = CGColorGetComponents(cgColor);
    if (components == NULL)
        return false;
    if (count >= 3)
        return (components[0] * 0.299f + components[1] * 0.587f + components[2] * 0.114f) < 0.5f;
    if (count >= 1)
        return components[0] < 0.5f;
    return false;
}

@interface TGStickerKeyboardTabPanel () <PSUICollectionViewDataSource, PSUICollectionViewDelegateFlowLayout>
{
    TGStickerKeyboardViewStyle _style;
    
    bool _showRecent;
    bool _showFavorite;
    bool _showGroup;
    bool _showGroupLast;
    bool _showGifs;
    bool _showTrendingFirst;
    bool _showTrendingLast;
    NSArray *_stickerPacks;
    
    PSUICollectionView *_collectionView;
    PSUICollectionViewFlowLayout *_collectionLayout;
    UIView *_bottomStripe;
    bool _current;
    UIView<TGCurrentGlassSurface> *_currentGlass;
    
    NSString *_trendingStickersBadge;
    CGFloat _innerAlpha;
    
    NSString *_avatarUrl;
    int64_t _peerId;
    NSString *_title;
    
    bool _expanded;
}

@end

@implementation TGStickerKeyboardTabPanel

- (instancetype)initWithFrame:(CGRect)frame
{
    return [self initWithFrame:frame style:TGStickerKeyboardViewDefaultStyle];
}

- (instancetype)initWithFrame:(CGRect)frame style:(TGStickerKeyboardViewStyle)style
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _style = style;
        
        _collectionLayout = [[PSUICollectionViewFlowLayout alloc] init];
        _collectionLayout.scrollDirection = UICollectionViewScrollDirectionHorizontal;
        _collectionView = [[PSUICollectionView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, frame.size.width, frame.size.height) collectionViewLayout:_collectionLayout];
        if (iosMajorVersion() >= 11)
            _collectionView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        _collectionView.delegate = self;
        _collectionView.dataSource = self;
        _collectionView.backgroundColor = nil;
        _collectionView.opaque = false;
        _collectionView.showsHorizontalScrollIndicator = false;
        _collectionView.showsVerticalScrollIndicator = false;
        _collectionView.contentInset = UIEdgeInsetsZero;
        [_collectionView registerClass:[TGStickerKeyboardTabCell class] forCellWithReuseIdentifier:@"TGStickerKeyboardTabCell"];
        [_collectionView registerClass:[TGStickerKeyboardTabSettingsCell class] forCellWithReuseIdentifier:@"TGStickerKeyboardTabSettingsCell"];
        [self addSubview:_collectionView];
        
        switch (style)
        {
            case TGStickerKeyboardViewDarkBlurredStyle:
            {
                self.backgroundColor = UIColorRGB(0x444444);
            }
                break;
                
            case TGStickerKeyboardViewPaintStyle:
            {
                self.backgroundColor = [UIColor clearColor];
                _collectionView.contentInset = UIEdgeInsetsMake(0.0f, 12.0f, 0.0f, 12.0f);
            }
                break;
                
            case TGStickerKeyboardViewPaintDarkStyle:
            {
                self.backgroundColor = [UIColor clearColor];
                _collectionView.contentInset = UIEdgeInsetsMake(0.0f, 12.0f, 0.0f, 12.0f);
            }
                break;
                
            default:
            {
                self.backgroundColor = UIColorRGB(0xf7f7f7);
                
                CGFloat stripeHeight = TGScreenPixel;
                _bottomStripe = [[UIView alloc] initWithFrame:CGRectMake(0.0f, frame.size.height, frame.size.width, stripeHeight)];
                _bottomStripe.backgroundColor = UIColorRGB(0xbec2c6);
                [self addSubview:_bottomStripe];
            }
                break;
        }
        
        _innerAlpha = 1.0f;
        
        _current = style == TGStickerKeyboardViewDefaultStyle && TGLegacyCurrentInterfaceActive();
        if (_current)
        {
            _currentGlass = TGLegacyMakeCurrentGlassView(false);
            if (_currentGlass != nil)
                [self insertSubview:_currentGlass belowSubview:_collectionView];
            _collectionView.clipsToBounds = true;
            _collectionView.contentInset = UIEdgeInsetsMake(0.0f, 4.0f, 0.0f, 4.0f);
            _bottomStripe.hidden = true;
            self.backgroundColor = [UIColor clearColor];
            [self layoutForSize:frame.size];
        }
    }
    return self;
}

- (CGRect)currentCapsuleFrameForSize:(CGSize)size
{
    const CGFloat horizontalInset = 8.0f;
    const CGFloat verticalInset = 3.0f;
    return CGRectMake(horizontalInset, verticalInset, MAX(0.0f, size.width - horizontalInset * 2.0f), MAX(0.0f, size.height - verticalInset * 2.0f));
}

- (void)setPallete:(TGStickerKeyboardPallete *)pallete
{
    _pallete = pallete;
    _bottomStripe.backgroundColor = pallete.separatorColor;
    if (_current)
    {
        TGLegacyConfigureCurrentGlassView(_currentGlass, TGStickerKeyboardTabPanelColorIsDark(pallete.backgroundColor));
        self.backgroundColor = [UIColor clearColor];
        return;
    }
    self.backgroundColor = pallete.backgroundColor;
}

- (void)setAvatarUrl:(NSString *)avatarUrl peerId:(int64_t)peerId title:(NSString *)title
{
    _avatarUrl = avatarUrl;
    _peerId = peerId;
    _title = title;
    
    TGStickerKeyboardTabCell *cell = (TGStickerKeyboardTabCell *)[_collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:3]];
    [cell setUrl:_avatarUrl peerId:peerId title:title];
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event
{
    if (_expanded)
        return CGRectContainsPoint(CGRectMake(0, -15.0f, self.bounds.size.width, self.bounds.size.height + 15.0f), point);
    
    return [super pointInside:point withEvent:event];
}

- (void)arrowTapped
{
    if (self.toggleExpanded != nil)
        self.toggleExpanded();
}

- (void)setFrame:(CGRect)frame
{
    bool sizeUpdated = !CGSizeEqualToSize(frame.size, self.frame.size);
    [super setFrame:frame];
    
    if (sizeUpdated && frame.size.width > FLT_EPSILON && frame.size.height > FLT_EPSILON)
        [self layoutForSize:frame.size];
}

- (void)setInnerAlpha:(CGFloat)alpha
{
    _innerAlpha = alpha;
    _collectionView.alpha = _innerAlpha;
    for (TGStickerKeyboardTabCell *cell in _collectionView.visibleCells)
    {
        if ([cell respondsToSelector:@selector(setInnerAlpha:)])
        {
            NSIndexPath *indexPath = [_collectionView indexPathForCell:cell];
            if (!_expanded || indexPath.row != 0 || !_showGifs)
                [cell setInnerAlpha:_innerAlpha];
        }
    }
    
    CGAffineTransform transform = CGAffineTransformMakeTranslation(0.0f, 36.0f * (1.0f - alpha));
    transform = CGAffineTransformScale(transform, alpha, alpha);
}

- (void)setHidden:(bool)hidden animated:(bool)animated
{
    if (!hidden && animated && _collectionView.visibleCells.count == 0)
        [_collectionView layoutSubviews];
    
    for (PSUICollectionViewCell *cell in _collectionView.visibleCells)
    {
        if (animated)
        {
            [UIView animateWithDuration:0.3 delay:0.0f options:UIViewAnimationOptionBeginFromCurrentState animations:^
            {
                cell.alpha = hidden ? 0.0f : 1.0f;
            } completion:nil];
        }
        else
        {
            cell.alpha = hidden ? 0.0f : 1.0f;
        }
    }
}

- (void)setBounds:(CGRect)bounds
{
    bool sizeUpdated = !CGSizeEqualToSize(bounds.size, self.bounds.size);
    [super setBounds:bounds];
    
    if (sizeUpdated && bounds.size.width > FLT_EPSILON && bounds.size.height > FLT_EPSILON)
        [self layoutForSize:bounds.size];
}

- (void)layoutForSize:(CGSize)size
{
    if (_current)
    {
        CGRect capsuleFrame = [self currentCapsuleFrameForSize:size];
        _currentGlass.frame = capsuleFrame;
        _currentGlass.cornerRadius = capsuleFrame.size.height / 2.0f;
        _collectionView.frame = capsuleFrame;
        _collectionView.layer.cornerRadius = capsuleFrame.size.height / 2.0f;
        [_collectionLayout invalidateLayout];
        return;
    }
    _collectionView.frame = CGRectMake(0.0f, 0.0f, size.width, _collectionView.frame.size.height);
    [_collectionLayout invalidateLayout];
    
    CGFloat stripeHeight = TGScreenPixel;
    _bottomStripe.frame = CGRectMake(0.0f, size.height, size.width, stripeHeight);
}

- (NSInteger)numberOfSectionsInCollectionView:(PSUICollectionView *)__unused collectionView
{
    return 5 + ((_style == TGStickerKeyboardViewDefaultStyle) ? 1 : 0);
}

- (NSInteger)collectionView:(PSUICollectionView *)__unused collectionView numberOfItemsInSection:(NSInteger)__unused section
{
    if (section == 0) {
        return (_showGifs ? 1 : 0) + (_showCustomEmoji ? 1 : 0) + (_showTrendingFirst ? 1 : 0);
    } else if (section == 1) {
        return (_showFavorite ? 1 : 0);
    } else if (section == 2) {
        return (_showRecent ? 1 : 0);
    } else if (section == 3) {
        return (_showGroup ? 1 : 0);
    } else if (section == 4) {
        return _stickerPacks.count;
    } else if (section == 5) {
        return 1 + (_showGroupLast ? 1 : 0) + (_showTrendingLast ? 1 : 0) + (_openStickerCreation != nil ? 1 : 0);
    } else {
        return 0;
    }
}

- (CGSize)collectionView:(PSUICollectionView *)__unused collectionView layout:(PSUICollectionViewLayout*)__unused collectionViewLayout sizeForItemAtIndexPath:(NSIndexPath *)__unused indexPath
{
    CGFloat width = 52.0f;
    if (_style == TGStickerKeyboardViewDefaultStyle)
        width = 48.0f;
    return CGSizeMake(width, _collectionView.frame.size.height);
}

- (UIEdgeInsets)collectionView:(PSUICollectionView *)__unused collectionView layout:(PSUICollectionViewLayout *)__unused collectionViewLayout insetForSectionAtIndex:(NSInteger)__unused section
{
    return UIEdgeInsetsZero;
}

- (CGFloat)collectionView:(PSUICollectionView *)__unused collectionView layout:(PSUICollectionViewLayout*)__unused collectionViewLayout minimumLineSpacingForSectionAtIndex:(NSInteger)__unused section
{
    return 0.0f;
}

- (CGFloat)collectionView:(PSUICollectionView *)collectionView layout:(PSUICollectionViewLayout*)__unused collectionViewLayout minimumInteritemSpacingForSectionAtIndex:(NSInteger)__unused section
{
    return (collectionView.frame.size.width < 330.0f) ? 0.0f : 4.0f;
}

- (PSUICollectionViewCell *)collectionView:(PSUICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath
{
    if (indexPath.section == 0) {
        TGStickerKeyboardTabSettingsCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"TGStickerKeyboardTabSettingsCell" forIndexPath:indexPath];
        [cell setPallete:_pallete];
        [cell setStyle:_style];
        [cell setInnerAlpha:_innerAlpha];
        
        if (indexPath.item == 0 && _showGifs) {
            [cell setMode:TGStickerKeyboardTabSettingsCellGifs];
            [cell setBadge:nil];
            
            if (_expanded)
                [cell setInnerAlpha:0.0f];
        } else if (indexPath.item == [self customEmojiItemIndex]) {
            [cell setMode:TGStickerKeyboardTabSettingsCellCustomEmoji];
            [cell setBadge:nil];
        } else {
            [cell setMode:TGStickerKeyboardTabSettingsCellTrending];
            [cell setBadge:_trendingStickersBadge];
        }
        
        return cell;
    } else if (indexPath.section == 1 || indexPath.section == 2 || indexPath.section == 3 || indexPath.section == 4) {
        TGStickerKeyboardTabCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"TGStickerKeyboardTabCell" forIndexPath:indexPath];
        [cell setPallete:_pallete];
        [cell setStyle:_style];
        
        if (indexPath.section == 1) {
            if (_showFavorite) {
                [cell setFavorite];
            } else {
                [cell setNone];
            }
        }
        else if (indexPath.section == 2) {
            if (_showRecent) {
                [cell setRecent];
            } else {
                [cell setNone];
            }
        }
        else if (indexPath.section == 3) {
            if (_showGroup) {
                [cell setUrl:_avatarUrl peerId:_peerId title:_title];
            } else {
                [cell setNone];
            }
        }
        else
        {
            if (((TGStickerPack *)_stickerPacks[indexPath.item]).documents.count != 0)
                [cell setDocumentMedia:((TGStickerPack *)_stickerPacks[indexPath.item]).documents[0]];
            else
                [cell setNone];
        }
        
        [cell setInnerAlpha:_innerAlpha];
        
        return cell;
    } else if (indexPath.section == 5) {
        if (_showGroupLast && indexPath.row == 0)
        {
            TGStickerKeyboardTabCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"TGStickerKeyboardTabCell" forIndexPath:indexPath];
            [cell setPallete:_pallete];
            [cell setStyle:_style];
            [cell setUrl:_avatarUrl peerId:_peerId title:_title];
            [cell setInnerAlpha:_innerAlpha];
            
            return cell;
        }
        else
        {
            TGStickerKeyboardTabSettingsCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"TGStickerKeyboardTabSettingsCell" forIndexPath:indexPath];
            [cell setPallete:_pallete];
            [cell setStyle:_style];

            if (indexPath.item == [self trendingLastItemIndex]) {
                [cell setBadge:_trendingStickersBadge];
                [cell setMode:TGStickerKeyboardTabSettingsCellTrending];
                cell.pressed = nil;
            } else if (indexPath.item == [self createStickerItemIndex]) {
                [cell setBadge:nil];
                [cell setMode:TGStickerKeyboardTabSettingsCellCreateSticker];
                cell.pressed = self.openStickerCreation;
            } else {
                [cell setBadge:nil];
                [cell setMode:TGStickerKeyboardTabSettingsCellSettings];
                cell.pressed = self.openSettings;
            }
            
            [cell setInnerAlpha:_innerAlpha];
            
            return cell;
        }
    } else {
        return nil;
    }
}

- (void)collectionView:(PSUICollectionView *)__unused collectionView willDisplayCell:(PSUICollectionViewCell *)cell forItemAtIndexPath:(NSIndexPath *)indexPath
{
    if (iosMajorVersion() < 8)
        return;
    
    if (indexPath.section == 0) {
        if (indexPath.item == 0 && _showGifs) {
            if ([cell isKindOfClass:[TGStickerKeyboardTabSettingsCell class]])
            {
                TGStickerKeyboardTabSettingsCell *settingsCell = (TGStickerKeyboardTabSettingsCell *)cell;
                [settingsCell setInnerAlpha:_expanded && settingsCell.mode == TGStickerKeyboardTabSettingsCellGifs ? 0.0f : 1.0f];
            }
        }
    }
    else
    {
        if ([cell isKindOfClass:[TGStickerKeyboardTabSettingsCell class]])
        {
            TGStickerKeyboardTabSettingsCell *settingsCell = (TGStickerKeyboardTabSettingsCell *)cell;
            [settingsCell setInnerAlpha:_innerAlpha];
        }
    }
}

- (void)collectionView:(PSUICollectionView *)__unused collectionView didEndDisplayingCell:(PSUICollectionViewCell *)cell forItemAtIndexPath:(NSIndexPath *)indexPath
{
    if (iosMajorVersion() < 8)
        return;
    
    if (indexPath.section == 0) {
        if (indexPath.item == 0 && _showGifs) {
            if ([cell isKindOfClass:[TGStickerKeyboardTabSettingsCell class]])
            {
                TGStickerKeyboardTabSettingsCell *settingsCell = (TGStickerKeyboardTabSettingsCell *)cell;
                [settingsCell setInnerAlpha:_expanded && settingsCell.mode == TGStickerKeyboardTabSettingsCellGifs ? 0.0f : 1.0f];
            }
        }
    }
}

- (void)updateCellsVisibility
{
    if (!_expanded)
        return;
    
    for (PSUICollectionViewCell *cell in _collectionView.visibleCells)
    {
        if ([cell isKindOfClass:[TGStickerKeyboardTabSettingsCell class]])
        {
            TGStickerKeyboardTabSettingsCell *settingsCell = (TGStickerKeyboardTabSettingsCell *)cell;
            [settingsCell setInnerAlpha:settingsCell.mode == TGStickerKeyboardTabSettingsCellGifs ? 0.0f : 1.0f];
        }
        else
        {
            if ([cell isKindOfClass:[TGStickerKeyboardTabCell class]])
            {
                TGStickerKeyboardTabCell *tabCell = (TGStickerKeyboardTabCell *)cell;
                [tabCell setInnerAlpha:1.0f];
            }
        }
    }
}

- (void)collectionView:(PSUICollectionView *)__unused collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath
{
    if (indexPath.section == 0) {
        if (indexPath.item == 0 && _showGifs) {
            [self scrollToGifsButton];
        } else if (indexPath.item == [self customEmojiItemIndex]) {
            [self scrollToCustomEmojiButton];
        } else {
            [self scrollToTrendingButton];
        }
    } else if (indexPath.section == 1 || indexPath.section == 2 || indexPath.section == 3 || indexPath.section == 4) {
        if (_currentStickerPackIndexChanged)
            _currentStickerPackIndexChanged(indexPath.section - 1 + indexPath.row);
    } else if (indexPath.section == 5) {
        if (_showGroupLast && indexPath.item == 0) {
            if (_currentStickerPackIndexChanged)
                _currentStickerPackIndexChanged(_stickerPacks.count + 3);
        } else if (indexPath.item == [self trendingLastItemIndex]) {
            [self scrollToTrendingButton];
        }
    }
}

- (void)setStickerPacks:(NSArray *)stickerPacks showRecent:(bool)showRecent showFavorite:(bool)showFavorite showGroup:(bool)showGroup showGroupLast:(bool)showGroupLast showGifs:(bool)showGifs showTrendingFirst:(bool)showTrendingFirst showTrendingLast:(bool)showTrendingLast {
    _stickerPacks = stickerPacks;
    _showRecent = showRecent;
    _showFavorite = showFavorite;
    _showGroup = showGroup;
    _showGroupLast = showGroupLast;
    _showGifs = showGifs;
    _showTrendingFirst = showTrendingFirst;
    _showTrendingLast = showTrendingLast;
    
    [_collectionView reloadData];
}

- (void)setCurrentStickerPackIndex:(NSUInteger)currentStickerPackIndex animated:(bool)animated
{
    NSInteger section = 0;
    NSInteger row = 0;
    
    if (_style != TGStickerKeyboardViewPaintStyle && _style != TGStickerKeyboardViewPaintDarkStyle)
    {
        section = currentStickerPackIndex + 1;
        
        if (section >= 4 + _stickerPacks.count)
        {
            section = 5 + currentStickerPackIndex - _stickerPacks.count - 3;
        }
        else if (section >= 4)
        {
            section = 4;
            row = currentStickerPackIndex - 3;
        }
    }
    else
    {
        if (currentStickerPackIndex == 0)
        {
            section = 2;
            row = 0;
        }
        else
        {
            section = 4;
            row = currentStickerPackIndex - 1;
        }
    }
 
    NSArray *selectedItems = [_collectionView indexPathsForSelectedItems];
    if (selectedItems.count == 1 && ((NSIndexPath *)selectedItems[0]).section == (NSInteger)section && ((NSIndexPath *)selectedItems[0]).row == (NSInteger)row)
        return;
    
    PSTCollectionViewLayoutAttributes *attributes = [_collectionLayout layoutAttributesForItemAtIndexPath:[NSIndexPath indexPathForItem:row inSection:section]];
    UICollectionViewScrollPosition scrollPosition = UICollectionViewScrollPositionNone;
    if (!CGRectContainsRect(_collectionView.bounds, attributes.frame))
    {
        if (attributes.frame.origin.x < _collectionView.bounds.origin.x + _collectionView.bounds.size.width / 2.0f)
        {
            scrollPosition = UICollectionViewScrollPositionLeft;
        }
        else
            scrollPosition = UICollectionViewScrollPositionRight;
    }
    [_collectionView selectItemAtIndexPath:[NSIndexPath indexPathForItem:row inSection:section] animated:animated scrollPosition:scrollPosition];
}

- (void)setCurrentGifsModeSelected {
    [self scrollToGifsButton];
}

- (void)setCurrentTrendingModeSelected {
    [self scrollToTrendingButton];
}

- (void)scrollToGifsButton {
    PSTCollectionViewLayoutAttributes *attributes = [_collectionLayout layoutAttributesForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
    UICollectionViewScrollPosition scrollPosition = UICollectionViewScrollPositionNone;
    if (!CGRectContainsRect(_collectionView.bounds, attributes.frame))
    {
        if (attributes.frame.origin.x < _collectionView.bounds.origin.x + _collectionView.bounds.size.width / 2.0f)
        {
            scrollPosition = UICollectionViewScrollPositionLeft;
        }
        else
            scrollPosition = UICollectionViewScrollPositionRight;
    }
    [_collectionView selectItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0] animated:false scrollPosition:scrollPosition];
    
    if (_navigateToGifs) {
        _navigateToGifs();
    }
}

- (NSInteger)trendingLastItemIndex {
    return _showTrendingLast ? (_showGroupLast ? 1 : 0) : -1;
}

- (NSInteger)createStickerItemIndex {
    return _openStickerCreation != nil ? (_showGroupLast ? 1 : 0) + (_showTrendingLast ? 1 : 0) : -1;
}

- (void)setOpenStickerCreation:(void (^)(void))openStickerCreation {
    bool changed = (_openStickerCreation != nil) != (openStickerCreation != nil);
    _openStickerCreation = [openStickerCreation copy];
    if (changed)
        [_collectionView reloadData];
}

- (NSInteger)customEmojiItemIndex {
    return _showCustomEmoji ? (_showGifs ? 1 : 0) : -1;
}

- (void)setShowCustomEmoji:(bool)showCustomEmoji {
    if (_showCustomEmoji == showCustomEmoji)
        return;
    _showCustomEmoji = showCustomEmoji;
    [_collectionView reloadData];
}

- (void)setCurrentCustomEmojiModeSelected {
    [self scrollToCustomEmojiButton];
}

- (void)scrollToCustomEmojiButton {
    NSInteger item = [self customEmojiItemIndex];
    if (item < 0 || item >= [self collectionView:_collectionView numberOfItemsInSection:0])
        return;
    NSIndexPath *indexPath = [NSIndexPath indexPathForItem:item inSection:0];
    PSTCollectionViewLayoutAttributes *attributes = [_collectionLayout layoutAttributesForItemAtIndexPath:indexPath];
    UICollectionViewScrollPosition scrollPosition = UICollectionViewScrollPositionNone;
    if (!CGRectContainsRect(_collectionView.bounds, attributes.frame))
    {
        if (attributes.frame.origin.x < _collectionView.bounds.origin.x + _collectionView.bounds.size.width / 2.0f)
            scrollPosition = UICollectionViewScrollPositionLeft;
        else
            scrollPosition = UICollectionViewScrollPositionRight;
    }
    [_collectionView selectItemAtIndexPath:indexPath animated:false scrollPosition:scrollPosition];
    
    if (_navigateToCustomEmoji) {
        _navigateToCustomEmoji();
    }
}

- (void)scrollToTrendingButton {
    NSIndexPath *indexPath = [NSIndexPath indexPathForItem:(_showGifs ? 1 : 0) + (_showCustomEmoji ? 1 : 0) inSection:0];
    if (_showTrendingLast) {
        indexPath = [NSIndexPath indexPathForItem:[self trendingLastItemIndex] inSection:5];
    }
    if (indexPath.section < [self numberOfSectionsInCollectionView:_collectionView] && indexPath.item < [self collectionView:_collectionView numberOfItemsInSection:indexPath.section]) {
        PSTCollectionViewLayoutAttributes *attributes = [_collectionLayout layoutAttributesForItemAtIndexPath:indexPath];
        
        UICollectionViewScrollPosition scrollPosition = UICollectionViewScrollPositionNone;
        if (!CGRectContainsRect(_collectionView.bounds, attributes.frame))
        {
            if (attributes.frame.origin.x < _collectionView.bounds.origin.x + _collectionView.bounds.size.width / 2.0f)
                scrollPosition = UICollectionViewScrollPositionLeft;
            else
                scrollPosition = UICollectionViewScrollPositionRight;
        }
        [_collectionView selectItemAtIndexPath:indexPath animated:false scrollPosition:scrollPosition];
        
        if (_showTrendingLast) {
            if (_navigateToTrendingLast) {
                _navigateToTrendingLast();
            }
        } else {
            if (_navigateToTrendingFirst) {
                _navigateToTrendingFirst();
            }
        }
    }
}

- (void)setTrendingStickersBadge:(NSString *)badge {
    if (!TGStringCompare(_trendingStickersBadge, badge)) {
        _trendingStickersBadge = badge;
        for (id cell in [_collectionView visibleCells]) {
            if ([cell isKindOfClass:[TGStickerKeyboardTabSettingsCell class]]) {
                if (((TGStickerKeyboardTabSettingsCell *)cell).mode == TGStickerKeyboardTabSettingsCellTrending) {
                    [(TGStickerKeyboardTabSettingsCell *)cell setBadge:badge];
                }
            }
        }
        NSInteger trendingItem = [self trendingLastItemIndex];
        if (trendingItem >= 0) {
            TGStickerKeyboardTabSettingsCell *cell = (TGStickerKeyboardTabSettingsCell *)[_collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForItem:trendingItem inSection:5]];
            if ([cell isKindOfClass:[TGStickerKeyboardTabSettingsCell class]]) {
                [cell setBadge:badge];
            }
        }
    }
}

- (void)setExpanded:(bool)expanded
{
    _expanded = expanded;
    
    [self updateExpanded:expanded];
}

- (void)setSafeAreaInset:(UIEdgeInsets)safeAreaInset
{
    _safeAreaInset = safeAreaInset;
    UIEdgeInsets initialInset = UIEdgeInsetsZero;
    if (_style == TGStickerKeyboardViewPaintStyle || _style == TGStickerKeyboardViewPaintDarkStyle)
        initialInset = UIEdgeInsetsMake(0.0f, 12.0f, 0.0f, 12.0f);
    
    if (_expanded)
        initialInset = UIEdgeInsetsMake(0.0f, -48.0f, 0.0f, 0.0f);
    
    _collectionView.contentInset = UIEdgeInsetsMake(initialInset.top, initialInset.left + _safeAreaInset.left, initialInset.bottom, initialInset.right + _safeAreaInset.right);
    
    if (!_expanded && _collectionView.contentOffset.x <= -_safeAreaInset.left + 60.0f)
        [_collectionView setContentOffset:CGPointMake(-_safeAreaInset.left - initialInset.left, 0.0f)];
    else if (_expanded && _collectionView.contentOffset.x <= 60.0f)
        [_collectionView setContentOffset:CGPointMake(-_safeAreaInset.left + 48.0f, 0.0f)];
}

- (void)updateExpanded:(bool)expanded
{
    if (iosMajorVersion() < 8)
        return;
    
    if (!_showGifs)
        return;
    
    [UIView animateWithDuration:0.2 animations:^
    {
        _collectionView.contentInset = expanded ? UIEdgeInsetsMake(0.0f, -48.0f + _safeAreaInset.left, 0.0f, _safeAreaInset.right) : UIEdgeInsetsMake(0.0f, _safeAreaInset.left, 0.0f, _safeAreaInset.right);
        
        if (!expanded && _collectionView.contentOffset.x <= -_safeAreaInset.left + 60.0f)
            [_collectionView setContentOffset:CGPointMake(-_safeAreaInset.left, 0.0f)];
        
        TGStickerKeyboardTabSettingsCell *cell = (TGStickerKeyboardTabSettingsCell *)[_collectionView cellForItemAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
        if ([cell isKindOfClass:[TGStickerKeyboardTabSettingsCell class]] && _showGifs && !expanded)
            [cell setInnerAlpha:1.0f];
    } completion:^(BOOL finished)
    {
        if (expanded && finished)
            [self updateCellsVisibility];
    }];
}

@end


@implementation TGStickerKeyboardPallete

+ (instancetype)palleteWithBackgroundColor:(UIColor *)backgroundColor separatorColor:(UIColor *)separatorColor selectionColor:(UIColor *)selectionColor gifIcon:(UIImage *)gifIcon trendingIcon:(UIImage *)trendingIcon favoritesIcon:(UIImage *)favoritesIcon recentIcon:(UIImage *)recentIcon settingsIcon:(UIImage *)settingsIcon badge:(UIImage *)badge badgeTextColor:(UIColor *)badgeTextColor
{
    TGStickerKeyboardPallete *pallete = [[TGStickerKeyboardPallete alloc] init];
    pallete->_backgroundColor = backgroundColor;
    pallete->_separatorColor = separatorColor;
    pallete->_selectionColor = selectionColor;
    pallete->_gifIcon = gifIcon;
    pallete->_trendingIcon = trendingIcon;
    pallete->_favoritesIcon = favoritesIcon;
    pallete->_recentIcon = recentIcon;
    pallete->_settingsIcon = settingsIcon;
    pallete->_badge = badge;
    pallete->_badgeTextColor = badgeTextColor;
    return pallete;
}

- (instancetype)palleteWithCustomEmojiIcon:(UIImage *)customEmojiIcon createStickerIcon:(UIImage *)createStickerIcon
{
    TGStickerKeyboardPallete *pallete = [TGStickerKeyboardPallete palleteWithBackgroundColor:_backgroundColor separatorColor:_separatorColor selectionColor:_selectionColor gifIcon:_gifIcon trendingIcon:_trendingIcon favoritesIcon:_favoritesIcon recentIcon:_recentIcon settingsIcon:_settingsIcon badge:_badge badgeTextColor:_badgeTextColor];
    pallete->_customEmojiIcon = customEmojiIcon;
    pallete->_createStickerIcon = createStickerIcon;
    return pallete;
}

@end
