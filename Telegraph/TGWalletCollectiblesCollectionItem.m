#import "TGWalletCollectiblesCollectionItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGImageView.h"

#import "TGCollectionItemView.h"
#import "TGPresentation.h"
#import "TGStarGift.h"
#import "TGStarGiftTileView.h"
#import "TGWalletModels.h"
#import "TGWalletUI.h"

static const NSUInteger TGWalletCollectiblesColumns = 3;
static const CGFloat TGWalletCollectiblesSideInset = 16.0f;
static const CGFloat TGWalletCollectiblesMaxWidth = 430.0f;
static const CGFloat TGWalletCollectiblesSpacing = 10.0f;
static const CGFloat TGWalletCollectiblesCornerRadius = 16.0f;

static CGRect TGWalletCollectiblesGridFrame(CGFloat containerWidth, UIEdgeInsets safeAreaInset)
{
    CGFloat available = MAX(1.0f, containerWidth - safeAreaInset.left - safeAreaInset.right - TGWalletCollectiblesSideInset * 2.0f);
    CGFloat width = CGFloor(MIN(TGWalletCollectiblesMaxWidth, available));
    CGFloat left = CGFloor(safeAreaInset.left + (containerWidth - safeAreaInset.left - safeAreaInset.right - width) / 2.0f);
    return CGRectMake(left, 0.0f, width, 0.0f);
}

static CGFloat TGWalletCollectiblesItemSide(CGFloat gridWidth)
{
    return CGFloor(MAX(0.0f, gridWidth - TGWalletCollectiblesSpacing * (TGWalletCollectiblesColumns - 1)) / TGWalletCollectiblesColumns);
}

@interface TGWalletCollectibleTileView : UIControl
{
    TGStarGiftTileView *_giftView;
    TGImageView *_imageView;
    NSString *_address;
}

@property (nonatomic, strong, readonly) TGWalletNftItem *item;

- (void)setItem:(TGWalletNftItem *)item presentation:(TGPresentation *)presentation side:(CGFloat)side;

@end

@implementation TGWalletCollectibleTileView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.isAccessibilityElement = true;
        self.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return self;
}

- (void)setItem:(TGWalletNftItem *)item presentation:(TGPresentation *)presentation side:(CGFloat)side
{
    _item = item;
    self.accessibilityLabel = [item displayTitle];
    TGStarGift *gift = item.gift;
    bool showsGift = gift != nil && gift.unique;
    if (showsGift)
    {
        if (_giftView == nil)
        {
            _giftView = [[TGStarGiftTileView alloc] init];
            _giftView.userInteractionEnabled = false;
            _giftView.animated = true;
            [self addSubview:_giftView];
        }
        _giftView.presentation = presentation;
        _giftView.hidden = false;
        if (![_address isEqualToString:item.address])
            [_giftView setGift:gift caption:nil];
        _imageView.hidden = true;
    }
    else
    {
        if (_imageView == nil)
        {
            _imageView = [[TGImageView alloc] init];
            _imageView.userInteractionEnabled = false;
            [self addSubview:_imageView];
        }
        _imageView.hidden = false;
        _giftView.hidden = true;
        if (![_address isEqualToString:item.address])
        {
            CGSize size = CGSizeMake(side, side);
            UIImage *placeholder = TGWalletNftPlaceholderImage(item, size, TGWalletCollectiblesCornerRadius, [presentation.pallete.collectionMenuVariantColor colorWithAlphaComponent:0.15f]);
            SSignal *signal = TGWalletNftImageSignal(item, size, TGWalletCollectiblesCornerRadius, false);
            if (signal != nil)
                [_imageView setSignal:[[SSignal single:placeholder] then:signal]];
            else
            {
                [_imageView reset];
                _imageView.image = placeholder;
            }
        }
    }
    _address = item.address;
    [self setNeedsLayout];
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.7f : 1.0f;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    _giftView.frame = self.bounds;
    _imageView.frame = self.bounds;
}

@end

@interface TGWalletCollectiblesCollectionItemView : TGCollectionItemView
{
    NSMutableArray *_tiles;
    NSArray *_items;
    CGFloat _side;
}

@property (nonatomic, copy) void (^itemPressed)(TGWalletNftItem *item);

- (void)setItems:(NSArray *)items side:(CGFloat)side;

@end

@implementation TGWalletCollectiblesCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.highlightDisabled = true;
        _tiles = [[NSMutableArray alloc] init];
        for (NSUInteger index = 0; index < TGWalletCollectiblesColumns; index++)
        {
            TGWalletCollectibleTileView *tile = [[TGWalletCollectibleTileView alloc] init];
            tile.hidden = true;
            [tile addTarget:self action:@selector(tilePressed:) forControlEvents:UIControlEventTouchUpInside];
            [self addSubview:tile];
            [_tiles addObject:tile];
        }
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    if (_items != nil)
        [self setItems:_items side:_side];
}

- (void)setItems:(NSArray *)items side:(CGFloat)side
{
    _items = items;
    _side = side;
    for (NSUInteger index = 0; index < _tiles.count; index++)
    {
        TGWalletCollectibleTileView *tile = [_tiles objectAtIndex:index];
        tile.hidden = index >= items.count;
        if (!tile.hidden)
            [tile setItem:[items objectAtIndex:index] presentation:self.presentation side:side];
    }
    [self setNeedsLayout];
}

- (void)tilePressed:(TGWalletCollectibleTileView *)tile
{
    if (tile.item != nil && _itemPressed != nil)
        _itemPressed(tile.item);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect grid = TGWalletCollectiblesGridFrame(self.bounds.size.width, self.safeAreaInset);
    CGFloat side = TGWalletCollectiblesItemSide(grid.size.width);
    for (NSUInteger index = 0; index < _tiles.count; index++)
    {
        UIView *tile = [_tiles objectAtIndex:index];
        tile.frame = CGRectMake(grid.origin.x + (side + TGWalletCollectiblesSpacing) * index, 0.0f, side, side);
    }
}

@end

@interface TGWalletCollectiblesCollectionItem ()
{
    CGFloat _itemSide;
}

@end

@implementation TGWalletCollectiblesCollectionItem

- (instancetype)initWithItems:(NSArray *)items
{
    self = [super init];
    if (self != nil)
    {
        _items = items;
        self.transparent = true;
        self.highlightable = false;
        self.selectable = false;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGWalletCollectiblesCollectionItemView class];
}

- (bool)scalesWithInterface
{
    return false;
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return [self itemSizeForContainerSize:containerSize safeAreaInset:UIEdgeInsetsZero];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    CGRect grid = TGWalletCollectiblesGridFrame(containerSize.width, safeAreaInset);
    _itemSide = TGWalletCollectiblesItemSide(grid.size.width);
    return CGSizeMake(containerSize.width, _itemSide + TGWalletCollectiblesSpacing);
}

- (void)bindView:(TGWalletCollectiblesCollectionItemView *)view
{
    [super bindView:view];
    __weak TGWalletCollectiblesCollectionItem *weakSelf = self;
    view.itemPressed = ^(TGWalletNftItem *item)
    {
        __strong TGWalletCollectiblesCollectionItem *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_itemPressed != nil)
            strongSelf->_itemPressed(item);
    };
    [view setItems:_items side:_itemSide];
}

- (void)unbindView
{
    ((TGWalletCollectiblesCollectionItemView *)self.boundView).itemPressed = nil;
    [super unbindView];
}

- (void)setItems:(NSArray *)items
{
    _items = items;
    [(TGWalletCollectiblesCollectionItemView *)self.boundView setItems:items side:_itemSide];
}

@end
