#import "TGWalletHeaderCollectionItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"

#import "TGCollectionItemView.h"
#import "TGPresentation.h"
#import "TGWalletCard.h"
#import "TGWalletCardView.h"
#import "TGWalletModels.h"

static const CGFloat TGWalletHeaderSideInset = 16.0f;
static const CGFloat TGWalletHeaderMaxCardWidth = 430.0f;
static const CGFloat TGWalletHeaderCardSpacing = 12.0f;
static const CGFloat TGWalletHeaderButtonHeight = 52.0f;

static CGFloat TGWalletHeaderCardWidth(CGFloat containerWidth, UIEdgeInsets safeAreaInset)
{
    return CGFloor(MIN(TGWalletHeaderMaxCardWidth, MAX(1.0f, containerWidth - safeAreaInset.left - safeAreaInset.right - TGWalletHeaderSideInset * 2.0f)));
}

@interface TGWalletHeaderCollectionItemView : TGCollectionItemView
{
    TGWalletCardView *_cardView;
    TGModernButton *_addFundsButton;
    bool _motionActive;
}

@property (nonatomic, copy) void (^cardPressed)(void);
@property (nonatomic, copy) void (^addFundsPressed)(void);

- (void)setBalance:(int64_t)balance fiatText:(NSString *)fiatText name:(NSString *)name address:(NSString *)address;
- (void)setStickers:(NSArray *)stickers backgroundGift:(TGStarGift *)backgroundGift;
- (void)setMotionActive:(bool)motionActive animated:(bool)animated;

@end

@implementation TGWalletHeaderCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.highlightDisabled = true;

        __weak TGWalletHeaderCollectionItemView *weakSelf = self;
        _cardView = [[TGWalletCardView alloc] initWithFrame:CGRectZero];
        _cardView.cardPressed = ^
        {
            __strong TGWalletHeaderCollectionItemView *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf->_cardPressed != nil)
                strongSelf->_cardPressed();
        };
        _cardView.qrPressed = _cardView.cardPressed;
        [self addSubview:_cardView];

        _addFundsButton = [[TGModernButton alloc] init];
        _addFundsButton.layer.cornerRadius = TGWalletHeaderButtonHeight / 2.0f;
        _addFundsButton.titleLabel.font = TGSemiboldSystemFontOfSize(17.0f);
        [_addFundsButton setTitle:TGLocalized(@"Wallet.AddFunds") forState:UIControlStateNormal];
        [_addFundsButton addTarget:self action:@selector(addFundsButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_addFundsButton];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    _addFundsButton.backgroundColor = presentation.pallete.accentColor;
    [_addFundsButton setTitleColor:presentation.pallete.accentContrastColor];
}

- (void)addFundsButtonPressed
{
    if (_addFundsPressed != nil)
        _addFundsPressed();
}

- (void)setBalance:(int64_t)balance fiatText:(NSString *)fiatText name:(NSString *)name address:(NSString *)address
{
    [_cardView setBalance:balance hasBalance:true fiatText:fiatText name:name address:address];
    _cardView.accessibilityLabel = [[NSString alloc] initWithFormat:@"%@, %@", name ?: @"", TGWalletGramAmountWithCurrencyString(balance, 2)];
    _addFundsButton.enabled = address.length != 0;
}

- (void)setStickers:(NSArray *)stickers backgroundGift:(TGStarGift *)backgroundGift
{
    [_cardView setStickers:stickers backgroundGift:backgroundGift];
}

- (void)setMotionActive:(bool)motionActive animated:(bool)animated
{
    if (_motionActive == motionActive)
        return;
    _motionActive = motionActive;
    [_cardView setMotionScale:motionActive ? 1.0f : 0.0f duration:animated ? 0.3 : 0.0];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat cardWidth = TGWalletHeaderCardWidth(bounds.size.width, self.safeAreaInset);
    CGSize cardSize = [TGWalletCardView sizeForWidth:cardWidth];
    CGFloat centerX = self.safeAreaInset.left + (bounds.size.width - self.safeAreaInset.left - self.safeAreaInset.right) / 2.0f;
    CGFloat left = CGFloor(centerX - cardSize.width / 2.0f);
    CGAffineTransform transform = _cardView.transform;
    _cardView.transform = CGAffineTransformIdentity;
    _cardView.frame = CGRectMake(left, 0.0f, cardSize.width, cardSize.height);
    _cardView.transform = transform;
    _addFundsButton.frame = CGRectMake(left, cardSize.height + TGWalletHeaderCardSpacing, cardSize.width, TGWalletHeaderButtonHeight);
}

@end

@interface TGWalletHeaderCollectionItem ()
{
    int64_t _balance;
    NSString *_fiatText;
    NSString *_name;
    NSString *_address;
    NSArray *_stickers;
    TGStarGift *_backgroundGift;
    bool _motionActive;
}

@end

@implementation TGWalletHeaderCollectionItem

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.transparent = true;
        self.highlightable = false;
        self.selectable = false;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGWalletHeaderCollectionItemView class];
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
    CGSize cardSize = [TGWalletCardView sizeForWidth:TGWalletHeaderCardWidth(containerSize.width, safeAreaInset)];
    return CGSizeMake(containerSize.width, cardSize.height + TGWalletHeaderCardSpacing + TGWalletHeaderButtonHeight);
}

- (void)bindView:(TGWalletHeaderCollectionItemView *)view
{
    [super bindView:view];
    __weak TGWalletHeaderCollectionItem *weakSelf = self;
    view.cardPressed = ^
    {
        __strong TGWalletHeaderCollectionItem *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_cardPressed != nil)
            strongSelf->_cardPressed();
    };
    view.addFundsPressed = ^
    {
        __strong TGWalletHeaderCollectionItem *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_addFundsPressed != nil)
            strongSelf->_addFundsPressed();
    };
    [view setBalance:_balance fiatText:_fiatText name:_name address:_address];
    [view setStickers:_stickers backgroundGift:_backgroundGift];
    [view setMotionActive:_motionActive animated:false];
}

- (void)unbindView
{
    TGWalletHeaderCollectionItemView *view = (TGWalletHeaderCollectionItemView *)self.boundView;
    view.cardPressed = nil;
    view.addFundsPressed = nil;
    [super unbindView];
}

- (void)setBalance:(int64_t)balance fiatText:(NSString *)fiatText name:(NSString *)name address:(NSString *)address
{
    if (_balance == balance && TGStringCompare(_fiatText, fiatText) && TGStringCompare(_name, name) && TGStringCompare(_address, address))
        return;
    _balance = balance;
    _fiatText = fiatText;
    _name = name;
    _address = address;
    [(TGWalletHeaderCollectionItemView *)self.boundView setBalance:balance fiatText:fiatText name:name address:address];
}

- (void)setStickers:(NSArray *)stickers backgroundGift:(TGStarGift *)backgroundGift
{
    if (_stickers == stickers && _backgroundGift == backgroundGift)
        return;
    _stickers = stickers;
    _backgroundGift = backgroundGift;
    [(TGWalletHeaderCollectionItemView *)self.boundView setStickers:stickers backgroundGift:backgroundGift];
}

- (void)setMotionActive:(bool)motionActive
{
    _motionActive = motionActive;
    [(TGWalletHeaderCollectionItemView *)self.boundView setMotionActive:motionActive animated:true];
}

@end
