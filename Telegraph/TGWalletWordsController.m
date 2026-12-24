#import "TGWalletWordsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"
#import "../OnegramPlatform/OGPlatformText.h"

#import "TGCollectionItemView.h"
#import "TGCustomAlertView.h"
#import "TGPresentation.h"
#import "TGWalletImportController.h"

static const CGFloat TGWalletWordsSideInset = 30.0f;
static const CGFloat TGWalletWordsMaxContentWidth = 430.0f;
static const CGFloat TGWalletWordsTopInset = 33.0f;
static const CGFloat TGWalletWordsTitleSpacing = 11.0f;
static const CGFloat TGWalletWordsListSpacing = 25.0f;
static const CGFloat TGWalletWordsMaxListWidth = 296.0f;
static const CGFloat TGWalletWordsMinColumnWidth = 116.0f;
static const CGFloat TGWalletWordsNumberWidth = 30.0f;
static const CGFloat TGWalletWordsNumberSpacing = 8.0f;
static const CGFloat TGWalletWordsRowSpacing = 12.0f;
static const CGFloat TGWalletWordsButtonSpacing = 36.0f;
static const CGFloat TGWalletWordsButtonHeight = 52.0f;
static const CGFloat TGWalletWordsBottomInset = 24.0f;
static const CFAbsoluteTime TGWalletWordsMinimumDisplayTime = 10.0;

static UIFont *TGWalletWordsTitleFont(void)
{
    return TGBoldSystemFontOfSize(28.0f);
}

static UIFont *TGWalletWordsTextFont(void)
{
    return TGSystemFontOfSize(16.0f);
}

static UIFont *TGWalletWordsWordFont(void)
{
    return TGMediumSystemFontOfSize(17.0f);
}

static CGFloat TGWalletWordsContentWidth(CGFloat width, UIEdgeInsets safeAreaInset)
{
    CGFloat sideInset = TGWalletWordsSideInset + MAX(safeAreaInset.left, safeAreaInset.right);
    return MAX(1.0f, MIN(TGWalletWordsMaxContentWidth, width - sideInset * 2.0f));
}

static CGFloat TGWalletWordsTextHeight(NSString *text, UIFont *font, CGFloat width)
{
    if (text.length == 0)
        return 0.0f;
    return CGCeil(OGPlatformTextSize(text, font, CGSizeMake(width, CGFLOAT_MAX), NSLineBreakByWordWrapping).height);
}

static NSUInteger TGWalletWordsLeftCount(NSUInteger count)
{
    return MIN((NSUInteger)12, (count + 1) / 2);
}

static CGFloat TGWalletWordsHeight(NSUInteger count, CGFloat contentWidth, NSString *title, NSString *text)
{
    CGFloat height = TGWalletWordsTopInset;
    height += TGWalletWordsTextHeight(title, TGWalletWordsTitleFont(), contentWidth) + TGWalletWordsTitleSpacing;
    height += TGWalletWordsTextHeight(text, TGWalletWordsTextFont(), contentWidth) + TGWalletWordsListSpacing;
    NSUInteger leftCount = TGWalletWordsLeftCount(count);
    NSUInteger rowCount = MAX(leftCount, count - leftCount);
    CGFloat rowHeight = CGCeil(OGPlatformFontLineHeight(TGWalletWordsWordFont()));
    if (rowCount != 0)
        height += rowCount * rowHeight + (rowCount - 1) * TGWalletWordsRowSpacing;
    height += TGWalletWordsButtonSpacing + TGWalletWordsButtonHeight + TGWalletWordsBottomInset;
    return CGCeil(height);
}

@interface TGWalletWordsCollectionItemView : TGCollectionItemView
{
    UILabel *_titleLabel;
    UILabel *_textLabel;
    NSMutableArray *_numberLabels;
    NSMutableArray *_wordLabels;
    TGModernButton *_doneButton;
}

@property (nonatomic, copy) void (^donePressed)(void);

- (void)setTitle:(NSString *)title text:(NSString *)text words:(NSArray *)words buttonTitle:(NSString *)buttonTitle;

@end

@implementation TGWalletWordsCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.highlightDisabled = true;
        _titleLabel = [self labelWithFont:TGWalletWordsTitleFont()];
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.numberOfLines = 0;
        _textLabel = [self labelWithFont:TGWalletWordsTextFont()];
        _textLabel.textAlignment = NSTextAlignmentCenter;
        _textLabel.numberOfLines = 0;
        _numberLabels = [[NSMutableArray alloc] init];
        _wordLabels = [[NSMutableArray alloc] init];
        _doneButton = [[TGModernButton alloc] init];
        _doneButton.layer.cornerRadius = TGWalletWordsButtonHeight / 2.0f;
        _doneButton.titleLabel.font = TGSemiboldSystemFontOfSize(17.0f);
        [_doneButton addTarget:self action:@selector(doneButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_doneButton];
    }
    return self;
}

- (UILabel *)labelWithFont:(UIFont *)font
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.font = font;
    [self addSubview:label];
    return label;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    _titleLabel.textColor = presentation.pallete.collectionMenuTextColor;
    _textLabel.textColor = presentation.pallete.collectionMenuTextColor;
    for (UILabel *label in _numberLabels)
        label.textColor = presentation.pallete.collectionMenuVariantColor;
    for (UILabel *label in _wordLabels)
        label.textColor = presentation.pallete.collectionMenuTextColor;
    _doneButton.backgroundColor = presentation.pallete.accentColor;
    [_doneButton setTitleColor:presentation.pallete.accentContrastColor];
}

- (void)setTitle:(NSString *)title text:(NSString *)text words:(NSArray *)words buttonTitle:(NSString *)buttonTitle
{
    [_doneButton setTitle:buttonTitle forState:UIControlStateNormal];
    _titleLabel.text = title;
    _textLabel.text = text;
    while (_wordLabels.count < words.count)
    {
        UILabel *numberLabel = [self labelWithFont:TGSystemFontOfSize(17.0f)];
        numberLabel.textAlignment = NSTextAlignmentRight;
        numberLabel.textColor = self.presentation.pallete.collectionMenuVariantColor;
        [_numberLabels addObject:numberLabel];
        UILabel *wordLabel = [self labelWithFont:TGWalletWordsWordFont()];
        wordLabel.lineBreakMode = NSLineBreakByClipping;
        wordLabel.textColor = self.presentation.pallete.collectionMenuTextColor;
        [_wordLabels addObject:wordLabel];
    }
    for (NSUInteger index = 0; index < _wordLabels.count; index++)
    {
        UILabel *numberLabel = [_numberLabels objectAtIndex:index];
        UILabel *wordLabel = [_wordLabels objectAtIndex:index];
        bool visible = index < words.count;
        numberLabel.hidden = !visible;
        wordLabel.hidden = !visible;
        numberLabel.text = visible ? [[NSString alloc] initWithFormat:@"%d.", (int)index + 1] : nil;
        wordLabel.text = visible ? [words objectAtIndex:index] : nil;
    }
    [self setNeedsLayout];
}

- (void)doneButtonPressed
{
    if (_donePressed != nil)
        _donePressed();
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat contentWidth = TGWalletWordsContentWidth(bounds.size.width, self.safeAreaInset);
    CGFloat centerX = self.safeAreaInset.left + (bounds.size.width - self.safeAreaInset.left - self.safeAreaInset.right) / 2.0f;
    CGFloat contentX = CGFloor(centerX - contentWidth / 2.0f);
    CGFloat y = TGWalletWordsTopInset;

    CGFloat titleHeight = TGWalletWordsTextHeight(_titleLabel.text, _titleLabel.font, contentWidth);
    _titleLabel.frame = CGRectMake(contentX, y, contentWidth, titleHeight);
    y += titleHeight + TGWalletWordsTitleSpacing;
    CGFloat textHeight = TGWalletWordsTextHeight(_textLabel.text, _textLabel.font, contentWidth);
    _textLabel.frame = CGRectMake(contentX, y, contentWidth, textHeight);
    y += textHeight + TGWalletWordsListSpacing;

    NSUInteger count = 0;
    for (UILabel *label in _wordLabels)
    {
        if (!label.hidden)
            count++;
    }
    CGFloat listWidth = MIN(contentWidth, TGWalletWordsMaxListWidth);
    CGFloat columnSpacing = MIN(40.0f, MAX(16.0f, listWidth - TGWalletWordsMinColumnWidth * 2.0f));
    CGFloat columnWidth = MAX(0.0f, CGFloor((listWidth - columnSpacing) / 2.0f));
    CGFloat listX = CGFloor(centerX - (columnWidth * 2.0f + columnSpacing) / 2.0f);
    CGFloat wordWidth = MAX(0.0f, columnWidth - TGWalletWordsNumberWidth - TGWalletWordsNumberSpacing);
    CGFloat rowHeight = CGCeil(OGPlatformFontLineHeight(TGWalletWordsWordFont()));
    NSUInteger leftCount = TGWalletWordsLeftCount(count);
    for (NSUInteger index = 0; index < count; index++)
    {
        bool left = index < leftCount;
        NSUInteger row = left ? index : index - leftCount;
        CGFloat columnX = left ? listX : listX + columnWidth + columnSpacing;
        CGFloat rowY = y + row * (rowHeight + TGWalletWordsRowSpacing);
        ((UILabel *)[_numberLabels objectAtIndex:index]).frame = CGRectMake(columnX, rowY, TGWalletWordsNumberWidth, rowHeight);
        ((UILabel *)[_wordLabels objectAtIndex:index]).frame = CGRectMake(columnX + TGWalletWordsNumberWidth + TGWalletWordsNumberSpacing, rowY, wordWidth, rowHeight);
    }
    NSUInteger rowCount = MAX(leftCount, count - leftCount);
    if (rowCount != 0)
        y += rowCount * rowHeight + (rowCount - 1) * TGWalletWordsRowSpacing;
    y += TGWalletWordsButtonSpacing;
    _doneButton.frame = CGRectMake(contentX, y, contentWidth, TGWalletWordsButtonHeight);
}

@end

@interface TGWalletWordsCollectionItem : TGCollectionItem
{
    NSArray *_words;
    NSString *_title;
    NSString *_text;
    NSString *_buttonTitle;
}

@property (nonatomic, copy) void (^donePressed)(void);

- (instancetype)initWithTitle:(NSString *)title text:(NSString *)text words:(NSArray *)words buttonTitle:(NSString *)buttonTitle;

@end

@implementation TGWalletWordsCollectionItem

- (instancetype)initWithTitle:(NSString *)title text:(NSString *)text words:(NSArray *)words buttonTitle:(NSString *)buttonTitle
{
    self = [super init];
    if (self != nil)
    {
        _title = title;
        _text = text;
        _words = words;
        _buttonTitle = buttonTitle;
        self.transparent = true;
        self.highlightable = false;
        self.selectable = false;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGWalletWordsCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return [self itemSizeForContainerSize:containerSize safeAreaInset:UIEdgeInsetsZero];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    return CGSizeMake(containerSize.width, TGWalletWordsHeight(_words.count, TGWalletWordsContentWidth(containerSize.width, safeAreaInset), _title, _text));
}

- (void)bindView:(TGWalletWordsCollectionItemView *)view
{
    [super bindView:view];
    [view setTitle:_title text:_text words:_words buttonTitle:_buttonTitle];
    __weak TGWalletWordsCollectionItem *weakSelf = self;
    view.donePressed = ^
    {
        __strong TGWalletWordsCollectionItem *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_donePressed != nil)
            strongSelf->_donePressed();
    };
}

- (void)unbindView
{
    TGWalletWordsCollectionItemView *view = (TGWalletWordsCollectionItemView *)self.boundView;
    view.donePressed = nil;
    [view setTitle:nil text:nil words:@[] buttonTitle:nil];
    [super unbindView];
}

@end

@interface TGWalletWordsController ()
{
    NSArray *_words;
    CFAbsoluteTime _displayedAt;
}

@end

@implementation TGWalletWordsController

- (instancetype)initWithWords:(NSArray *)words
{
    self = [super init];
    if (self != nil)
    {
        _words = words;
        __weak TGWalletWordsController *weakSelf = self;
        [self addWordsItemWithButtonTitle:TGLocalized(@"Common.Done") pressed:^
        {
            __strong TGWalletWordsController *strongSelf = weakSelf;
            [strongSelf.navigationController popViewControllerAnimated:true];
        }];
    }
    return self;
}

- (instancetype)initForDisablingBackupWithWords:(NSArray *)words
{
    self = [super init];
    if (self != nil)
    {
        _words = words;
        __weak TGWalletWordsController *weakSelf = self;
        [self addWordsItemWithButtonTitle:TGLocalized(@"Wallet.Continue") pressed:^
        {
            __strong TGWalletWordsController *strongSelf = weakSelf;
            [strongSelf continuePressed];
        }];
        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)]];
    }
    return self;
}

- (void)addWordsItemWithButtonTitle:(NSString *)buttonTitle pressed:(void (^)(void))pressed
{
    self.title = TGLocalized(@"Wallet.SecretPhrase");
    TGWalletWordsCollectionItem *item = [[TGWalletWordsCollectionItem alloc] initWithTitle:TGLocalized(@"Wallet.Words.Title") text:TGLocalized(@"Wallet.SecretPhraseInfo") words:_words buttonTitle:buttonTitle];
    item.donePressed = pressed;
    TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:@[item]];
    section.insets = UIEdgeInsetsZero;
    [self.menuSections addSection:section];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    if (_displayedAt <= 0.0)
        _displayedAt = CFAbsoluteTimeGetCurrent();
}

- (void)continuePressed
{
    if (_displayedAt <= 0.0 || CFAbsoluteTimeGetCurrent() - _displayedAt < TGWalletWordsMinimumDisplayTime)
    {
        [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"Wallet.Words.TooFastTitle") message:TGLocalized(@"Wallet.Words.TooFastText") cancelButtonTitle:TGLocalized(@"Wallet.Words.TooFastAction") okButtonTitle:nil completionBlock:nil];
        return;
    }
    TGWalletImportController *verificationController = [[TGWalletImportController alloc] initForVerifyingWords:_words];
    __weak TGWalletWordsController *weakSelf = self;
    verificationController.completion = ^(TGWalletImportController *controller, __unused TGWalletState *state)
    {
        __strong TGWalletWordsController *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_verificationCompleted != nil)
            strongSelf->_verificationCompleted(strongSelf, controller);
    };
    [self.navigationController pushViewController:verificationController animated:true];
}

- (void)cancelPressed
{
    __weak TGWalletWordsController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"Wallet.Backup.CancelDisablingTitle") message:TGLocalized(@"Wallet.Backup.CancelDisablingText") cancelButtonTitle:TGLocalized(@"Wallet.Continue") okButtonTitle:TGLocalized(@"Wallet.Backup.CancelDisabling") completionBlock:^(bool okButtonPressed)
    {
        __strong TGWalletWordsController *strongSelf = weakSelf;
        if (strongSelf == nil || !okButtonPressed)
            return;
        if (strongSelf->_cancelled != nil)
            strongSelf->_cancelled(strongSelf);
        else
            [strongSelf.navigationController popViewControllerAnimated:true];
    }];
}

- (UIColor *)collectionMenuBackgroundColor
{
    if (![TGPresentation brandedIOS6Style] && ![TGPresentation classicThemeStyle])
        return self.presentation.pallete.collectionMenuCellBackgroundColor;
    return [super collectionMenuBackgroundColor];
}

@end
