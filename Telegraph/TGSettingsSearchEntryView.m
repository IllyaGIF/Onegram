#import "TGSettingsSearchEntryView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGSearchBar.h"

#import "TGPresentation.h"

static const CGFloat TGSettingsSearchEntryFieldHeight = 36.0f;

@interface TGSettingsSearchEntryView ()
{
    TGSearchBar *_searchBar;
    UIView *_fieldView;
    UIImageView *_iconView;
    UILabel *_titleLabel;
}

@end

@implementation TGSettingsSearchEntryView

+ (CGFloat)height
{
    return [self usesSearchBar] ? [TGSearchBar searchBarBaseHeight] : 52.0f;
}

+ (bool)usesSearchBar
{
    return [TGPresentation classicThemeStyle] || [TGPresentation brandedIOS6Style] || [TGPresentation classicTelegramStyle];
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.isAccessibilityElement = true;
        self.accessibilityTraits = UIAccessibilityTraitSearchField;
        self.accessibilityLabel = TGLocalized(@"Common.Search");
        if ([TGSettingsSearchEntryView usesSearchBar])
        {
            _searchBar = [[TGSearchBar alloc] initWithFrame:self.bounds style:TGSearchBarStyleLightPlain];
            _searchBar.userInteractionEnabled = false;
            _searchBar.placeholder = TGLocalized(@"Common.Search");
            [self addSubview:_searchBar];
        }
        else
        {
            _fieldView = [[UIView alloc] init];
            _fieldView.userInteractionEnabled = false;
            _fieldView.layer.cornerRadius = 10.0f;
            [self addSubview:_fieldView];
            _iconView = [[UIImageView alloc] init];
            [_fieldView addSubview:_iconView];
            _titleLabel = [[UILabel alloc] init];
            _titleLabel.backgroundColor = [UIColor clearColor];
            _titleLabel.font = TGSystemFontOfSize(17.0f);
            _titleLabel.text = TGLocalized(@"Common.Search");
            [_fieldView addSubview:_titleLabel];
        }
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    _searchBar.pallete = presentation.searchBarPallete;
    TGPresentationPallete *pallete = presentation.pallete;
    _fieldView.backgroundColor = pallete.collectionMenuCellBackgroundColor;
    _titleLabel.textColor = pallete.collectionMenuPlaceholderColor;
    _iconView.image = TGTintedImage(presentation.images.chatTitleSearchIcon, pallete.collectionMenuPlaceholderColor);
    [self setNeedsLayout];
}

- (void)setSafeAreaInset:(UIEdgeInsets)safeAreaInset
{
    _safeAreaInset = safeAreaInset;
    _searchBar.safeAreaInset = safeAreaInset;
    [self setNeedsLayout];
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    _fieldView.alpha = highlighted ? 0.6f : 1.0f;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    _searchBar.frame = CGRectMake(0.0f, 0.0f, size.width, [TGSearchBar searchBarBaseHeight]);
    if (_fieldView == nil)
        return;
    _fieldView.frame = CGRectMake(15.0f + _safeAreaInset.left, CGFloor((size.height - TGSettingsSearchEntryFieldHeight) / 2.0f), size.width - 30.0f - _safeAreaInset.left - _safeAreaInset.right, TGSettingsSearchEntryFieldHeight);
    CGSize fieldSize = _fieldView.bounds.size;
    CGSize titleSize = [_titleLabel sizeThatFits:fieldSize];
    CGSize iconSize = CGSizeMake(18.0f, 18.0f);
    CGFloat contentWidth = iconSize.width + 6.0f + CGCeil(titleSize.width);
    CGFloat originX = CGFloor((fieldSize.width - contentWidth) / 2.0f);
    _iconView.contentMode = UIViewContentModeScaleAspectFit;
    _iconView.frame = CGRectMake(originX, CGFloor((fieldSize.height - iconSize.height) / 2.0f), iconSize.width, iconSize.height);
    _titleLabel.frame = CGRectMake(originX + iconSize.width + 6.0f, 0.0f, CGCeil(titleSize.width), fieldSize.height);
}

@end
