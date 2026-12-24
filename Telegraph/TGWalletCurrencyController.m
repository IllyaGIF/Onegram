#import "TGWalletCurrencyController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../OnegramPlatform/OGPlatformText.h"

#import "TGCollectionItemView.h"
#import "TGPresentation.h"
#import "TGWalletContext.h"
#import "TGWalletModels.h"
#import "TGCollectionItemDescription.h"

@interface TGWalletCurrencyCollectionItemView : TGCollectionItemView
{
    UILabel *_codeLabel;
    UILabel *_nameLabel;
    UIImageView *_checkView;
}

- (void)setCode:(NSString *)code name:(NSString *)name checked:(bool)checked;

@end

@implementation TGWalletCurrencyCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _codeLabel = [[UILabel alloc] init];
        _codeLabel.backgroundColor = [UIColor clearColor];
        _codeLabel.font = TGSystemFontOfSize(17.0f);
        [self addSubview:_codeLabel];
        _nameLabel = [[UILabel alloc] init];
        _nameLabel.backgroundColor = [UIColor clearColor];
        _nameLabel.font = TGSystemFontOfSize(14.0f);
        _nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_nameLabel];
        _checkView = [[UIImageView alloc] init];
        [self addSubview:_checkView];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    _codeLabel.textColor = presentation.pallete.collectionMenuTextColor;
    _nameLabel.textColor = presentation.pallete.collectionMenuVariantColor;
    _checkView.image = presentation.images.collectionMenuCheckImage;
    [_checkView sizeToFit];
    [self setNeedsLayout];
}

- (void)setCode:(NSString *)code name:(NSString *)name checked:(bool)checked
{
    _codeLabel.text = code;
    _nameLabel.text = name;
    _checkView.hidden = !checked;
    self.accessibilityLabel = [[NSString alloc] initWithFormat:@"%@, %@", code, name];
    self.accessibilityTraits = checked ? (UIAccessibilityTraitButton | UIAccessibilityTraitSelected) : UIAccessibilityTraitButton;
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat left = 15.0f + TGCollectionItemContentInset(self.safeAreaInset).left;
    CGSize checkSize = _checkView.frame.size;
    CGFloat right = bounds.size.width - 15.0f - TGCollectionItemContentInset(self.safeAreaInset).right;
    _checkView.frame = CGRectMake(right - checkSize.width, CGFloor((bounds.size.height - checkSize.height) / 2.0f), checkSize.width, checkSize.height);
    CGFloat textWidth = MAX(0.0f, right - checkSize.width - 10.0f - left);
    CGFloat codeHeight = CGCeil(OGPlatformFontLineHeight(_codeLabel.font));
    CGFloat nameHeight = CGCeil(OGPlatformFontLineHeight(_nameLabel.font));
    CGFloat top = CGFloor((bounds.size.height - codeHeight - nameHeight) / 2.0f);
    _codeLabel.frame = CGRectMake(left, top, textWidth, codeHeight);
    _nameLabel.frame = CGRectMake(left, top + codeHeight, textWidth, nameHeight);
}

@end

@interface TGWalletCurrencyCollectionItem : TGCollectionItem

@property (nonatomic, strong, readonly) NSString *code;
@property (nonatomic, strong, readonly) NSString *name;
@property (nonatomic) bool checked;
@property (nonatomic, copy) void (^pressed)(NSString *code);

- (instancetype)initWithCode:(NSString *)code name:(NSString *)name;

@end

@implementation TGWalletCurrencyCollectionItem

- (instancetype)initWithCode:(NSString *)code name:(NSString *)name
{
    self = [super init];
    if (self != nil)
    {
        _code = code;
        _name = name;
        self.selectable = true;
        self.highlightable = true;
        self.deselectAutomatically = true;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGWalletCurrencyCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, 56.0f);
}

- (void)bindView:(TGWalletCurrencyCollectionItemView *)view
{
    [super bindView:view];
    [view setCode:_code name:_name checked:_checked];
}

- (void)setChecked:(bool)checked
{
    _checked = checked;
    [(TGWalletCurrencyCollectionItemView *)self.boundView setCode:_code name:_name checked:_checked];
}

- (void)itemSelected:(id)__unused actionTarget
{
    if (_pressed != nil)
        _pressed(_code);
}

@end

static NSArray *TGWalletOrderedCurrencyCodes(NSString *selectedCurrency)
{
    NSArray *supported = TGWalletFiatCurrencyCodes();
    NSMutableArray *result = [[NSMutableArray alloc] initWithObjects:@"USD", @"EUR", nil];
    NSString *localCurrency = [[[NSLocale currentLocale] objectForKey:NSLocaleCurrencyCode] uppercaseString];
    if (localCurrency.length != 0 && [supported containsObject:localCurrency] && ![result containsObject:localCurrency])
        [result addObject:localCurrency];
    NSString *languageCode = effectiveLocalization().languageCode ?: effectiveLocalization().code;
    if ([languageCode hasPrefix:@"ru"] && ![result containsObject:@"RUB"])
        [result addObject:@"RUB"];
    if (selectedCurrency.length != 0 && ![result containsObject:selectedCurrency])
        [result insertObject:selectedCurrency atIndex:0];
    NSMutableArray *rest = [[NSMutableArray alloc] init];
    for (NSString *code in supported)
    {
        if (![result containsObject:code])
            [rest addObject:code];
    }
    [rest sortUsingSelector:@selector(compare:)];
    [result addObjectsFromArray:rest];
    return result;
}

@interface TGWalletCurrencyController ()
{
    NSArray *_items;
}

@end

@implementation TGWalletCurrencyController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.title = TGLocalized(@"Wallet.Currency");
        NSString *selectedCurrency = [[TGWalletContext currentContext] currentSnapshot].fiatCurrency;
        __weak TGWalletCurrencyController *weakSelf = self;
        NSMutableArray *items = [[NSMutableArray alloc] init];
        for (NSString *code in TGWalletOrderedCurrencyCodes(selectedCurrency))
        {
            TGWalletCurrencyCollectionItem *item = [[TGWalletCurrencyCollectionItem alloc] initWithCode:code name:TGWalletFiatCurrencyName(code)];
            item.checked = [code isEqualToString:selectedCurrency];
            item.pressed = ^(NSString *currency)
            {
                __strong TGWalletCurrencyController *strongSelf = weakSelf;
                [strongSelf currencySelected:currency];
            };
            [items addObject:item];
        }
        _items = items;
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
        UIEdgeInsets insets = section.insets;
        insets.top = 32.0f;
        section.insets = insets;
        [self.menuSections addSection:section];
    }
    return self;
}

- (void)currencySelected:(NSString *)currency
{
    for (TGWalletCurrencyCollectionItem *item in _items)
        item.checked = [item.code isEqualToString:currency];
    [[TGWalletContext currentContext] setFiatCurrency:currency];
    [self.navigationController popViewControllerAnimated:true];
}

@end
