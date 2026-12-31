#import "TGExteriaTransferController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGCheckButtonView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGDialogFilterIcons.h"
#import "TGExteriaSettings.h"
#import "TGOnegramSettingsTileIcons.h"
#import "TGPresentation.h"

static const CGFloat TGExteriaSectionRowHeight = 44.0f;
static const CGFloat TGExteriaSectionIconSide = 29.0f;
static const CGFloat TGExteriaSectionSpacing = 12.0f;
static const CGFloat TGExteriaSecondaryButtonHeight = 40.0f;
static const CGFloat TGExteriaMinimumPreviewHeight = 170.0f;
static const CGFloat TGExteriaCompactMinimumPreviewHeight = 110.0f;

static NSString *TGExteriaSectionTitle(TGExteriaSection section)
{
    switch (section)
    {
        case TGExteriaSectionAppearance: return TGLocalized(@"Appearance.Title");
        case TGExteriaSectionChatList: return TGLocalized(@"OnegramSettings.ChatList");
        case TGExteriaSectionChats: return TGLocalized(@"OnegramSettings.Chats");
        case TGExteriaSectionNotifications: return TGLocalized(@"Notifications.Title");
        case TGExteriaSectionPrivacy: return TGLocalized(@"PrivacySettings.Title");
        case TGExteriaSectionTranslator: return TGLocalized(@"OnegramTransfer.Translator");
        case TGExteriaSectionPowerSaving: return TGLocalized(@"OnegramPowerSaving.Title");
        case TGExteriaSectionConnection: return TGLocalized(@"OnegramTransfer.Connection");
    }
    return nil;
}

static UIImage *TGExteriaSectionIcon(TGExteriaSection section)
{
    switch (section)
    {
        case TGExteriaSectionAppearance: return TGImageNamed(@"SettingsWallpaperIcon.png");
        case TGExteriaSectionChatList: return TGDialogFilterSettingsIcon();
        case TGExteriaSectionChats: return TGImageNamed(@"SettingsSupportIcon.png");
        case TGExteriaSectionNotifications: return TGImageNamed(@"SettingsNotificationsIcon.png");
        case TGExteriaSectionPrivacy: return TGImageNamed(@"SettingsPrivacyIcon.png");
        case TGExteriaSectionTranslator: return TGImageNamed(@"SettingsLanguageIcon.png");
        case TGExteriaSectionPowerSaving: return TGOnegramSettingsPowerTileIcon();
        case TGExteriaSectionConnection: return TGImageNamed(@"SettingsProxyIcon.png");
    }
    return nil;
}

@interface TGExteriaSectionRow : UIControl
{
    UIImageView *_iconView;
    UILabel *_titleLabel;
    UILabel *_countLabel;
    UIView *_separatorView;
    TGCheckButtonView *_checkView;
    UIColor *_highlightColor;
}

- (instancetype)initWithSection:(TGExteriaSection)section count:(NSUInteger)count;
- (void)applyPresentation:(TGPresentation *)presentation panelColor:(UIColor *)panelColor;
- (void)setSeparatorHidden:(bool)hidden;

@end

@implementation TGExteriaSectionRow

- (instancetype)initWithSection:(TGExteriaSection)section count:(NSUInteger)count
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        self.tag = section;
        _iconView = [[UIImageView alloc] initWithImage:TGExteriaSectionIcon(section)];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:_iconView];
        _titleLabel = TGInterfacePreviewLabel(TGSystemFontOfSize(16.0f));
        _titleLabel.textAlignment = NSTextAlignmentLeft;
        _titleLabel.text = TGExteriaSectionTitle(section);
        [self addSubview:_titleLabel];
        _countLabel = TGInterfacePreviewLabel(TGSystemFontOfSize(16.0f));
        _countLabel.textAlignment = NSTextAlignmentRight;
        _countLabel.text = [[NSString alloc] initWithFormat:@"%d", (int)count];
        [self addSubview:_countLabel];
        _separatorView = [[UIView alloc] init];
        _separatorView.userInteractionEnabled = false;
        [self addSubview:_separatorView];
        self.isAccessibilityElement = true;
        self.accessibilityLabel = [[NSString alloc] initWithFormat:@"%@, %@", _titleLabel.text, _countLabel.text];
        self.selected = true;
    }
    return self;
}

- (void)applyPresentation:(TGPresentation *)presentation panelColor:(UIColor *)panelColor
{
    TGPresentationPallete *pallete = presentation.pallete;
    _titleLabel.textColor = pallete.textColor;
    _countLabel.textColor = pallete.secondaryTextColor;
    _separatorView.backgroundColor = pallete.separatorColor;
    _highlightColor = TGInterfacePreviewBlend(panelColor, pallete.textColor, 0.08f);
    [_checkView removeFromSuperview];
    _checkView = [[TGCheckButtonView alloc] initWithStyle:TGCheckButtonStyleDefaultBlue pallete:presentation.checkButtonPallete];
    _checkView.userInteractionEnabled = false;
    [_checkView setSelected:self.selected animated:false];
    [self addSubview:_checkView];
    [self setNeedsLayout];
}

- (void)setSeparatorHidden:(bool)hidden
{
    _separatorView.hidden = hidden;
}

- (void)setSelected:(BOOL)selected
{
    [super setSelected:selected];
    [_checkView setSelected:selected animated:true];
    self.accessibilityTraits = selected ? (UIAccessibilityTraitButton | UIAccessibilityTraitSelected) : UIAccessibilityTraitButton;
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    self.backgroundColor = highlighted ? _highlightColor : [UIColor clearColor];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    CGSize checkSize = _checkView.bounds.size;
    CGFloat checkLeft = size.width - checkSize.width;
    _checkView.frame = CGRectMake(checkLeft, CGFloor((size.height - checkSize.height) / 2.0f), checkSize.width, checkSize.height);
    _iconView.frame = CGRectMake(0.0f, CGFloor((size.height - TGExteriaSectionIconSide) / 2.0f), TGExteriaSectionIconSide, TGExteriaSectionIconSide);
    CGFloat titleLeft = TGExteriaSectionIconSide + TGExteriaSectionSpacing;
    CGFloat countWidth = CGCeil([_countLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, size.height)].width);
    CGFloat countLeft = checkLeft - TGExteriaSectionSpacing - countWidth;
    _countLabel.frame = CGRectMake(countLeft, 0.0f, countWidth, size.height);
    _titleLabel.frame = CGRectMake(titleLeft, 0.0f, MAX(0.0f, countLeft - TGExteriaSectionSpacing - titleLeft), size.height);
    CGFloat separatorHeight = TGSeparatorHeight();
    _separatorView.frame = CGRectMake(titleLeft, size.height - separatorHeight, size.width - titleLeft, separatorHeight);
}

@end

@interface TGExteriaSectionsView : UIScrollView

@end

@implementation TGExteriaSectionsView

- (BOOL)touchesShouldCancelInContentView:(UIView *)__unused view
{
    return true;
}

@end

@interface TGExteriaTransferController ()
{
    TGExteriaSettings *_settings;
    UILabel *_textLabel;
    UILabel *_detailLabel;
    TGExteriaSectionsView *_sectionsView;
    NSArray *_sectionRows;
    TGModernButton *_secondaryButton;
    id<SDisposable> _presentationDisposable;
    bool _transferred;
}

@end

@implementation TGExteriaTransferController

- (instancetype)initWithPreviewWindow:(UIWindow *)previewWindow settings:(TGExteriaSettings *)settings completion:(dispatch_block_t)completion
{
    self = [super initWithPreviewWindow:previewWindow completion:completion];
    if (self != nil)
        _settings = settings;
    return self;
}

- (void)dealloc
{
    [_presentationDisposable dispose];
}

- (TGInterfacePreviewFocus)previewFocus
{
    return _transferred ? TGInterfacePreviewFocusScreen : TGInterfacePreviewFocusTop;
}

- (UILabel *)addPanelLabelWithFont:(UIFont *)font
{
    UILabel *label = TGInterfacePreviewLabel(font);
    label.numberOfLines = 0;
    label.lineBreakMode = NSLineBreakByWordWrapping;
    [_panelView addSubview:label];
    return label;
}

- (void)loadView
{
    [super loadView];
    _leadingButton.hidden = true;
    _trailingButton.hidden = true;
    [_nextButton addTarget:self action:@selector(nextPressed) forControlEvents:UIControlEventTouchUpInside];
    _textLabel = [self addPanelLabelWithFont:TGSystemFontOfSize(15.0f)];
    _detailLabel = [self addPanelLabelWithFont:TGSystemFontOfSize(14.0f)];

    _sectionsView = [[TGExteriaSectionsView alloc] init];
    _sectionsView.backgroundColor = [UIColor clearColor];
    [_panelView addSubview:_sectionsView];
    NSMutableArray *rows = [[NSMutableArray alloc] init];
    [[_settings sections] enumerateIndexesUsingBlock:^(NSUInteger section, __unused BOOL *stop)
    {
        TGExteriaSectionRow *row = [[TGExteriaSectionRow alloc] initWithSection:(TGExteriaSection)section count:[_settings changeCountInSections:[NSIndexSet indexSetWithIndex:section]]];
        [row addTarget:self action:@selector(sectionPressed:) forControlEvents:UIControlEventTouchUpInside];
        [_sectionsView addSubview:row];
        [rows addObject:row];
    }];
    _sectionRows = rows;
    [(TGExteriaSectionRow *)[rows lastObject] setSeparatorHidden:true];

    _secondaryButton = [[TGModernButton alloc] init];
    _secondaryButton.modernHighlight = true;
    _secondaryButton.titleLabel.font = TGSystemFontOfSize(16.0f);
    [_secondaryButton addTarget:self action:@selector(secondaryPressed) forControlEvents:UIControlEventTouchUpInside];
    [_panelView addSubview:_secondaryButton];
    [self reloadContent];

    __weak TGExteriaTransferController *weakSelf = self;
    _presentationDisposable = [[[TGPresentation signal] deliverOn:[SQueue mainQueue]] startWithNext:^(__unused TGPresentation *presentation)
    {
        [weakSelf applyColors];
    }];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    if (!_sectionsView.hidden && _sectionsView.scrollEnabled)
        [_sectionsView flashScrollIndicators];
}

- (void)applyColors
{
    [super applyColors];
    TGPresentation *presentation = TGPresentation.current;
    _textLabel.textColor = presentation.pallete.textColor;
    _detailLabel.textColor = presentation.pallete.secondaryTextColor;
    [_secondaryButton setTitleColor:presentation.pallete.accentColor forState:UIControlStateNormal];
    _sectionsView.indicatorStyle = presentation.pallete.isDark ? UIScrollViewIndicatorStyleWhite : UIScrollViewIndicatorStyleDefault;
    for (TGExteriaSectionRow *row in _sectionRows)
        [row applyPresentation:presentation panelColor:[self panelColor]];
}

- (NSIndexSet *)selectedSections
{
    NSMutableIndexSet *sections = [[NSMutableIndexSet alloc] init];
    for (TGExteriaSectionRow *row in _sectionRows)
    {
        if (row.selected)
            [sections addIndex:(NSUInteger)row.tag];
    }
    return sections;
}

- (NSString *)resultDetails
{
    NSMutableArray *details = [[NSMutableArray alloc] init];
    if (_settings.unsupportedCount != 0)
        [details addObject:[[NSString alloc] initWithFormat:TGLocalized(@"OnegramTransfer.Unsupported"), (int)_settings.unsupportedCount]];
    if ([_settings requiresRestartForSections:[self selectedSections]])
        [details addObject:TGLocalized(@"OnegramTransfer.Restart")];
    [details addObject:TGLocalized(@"OnegramTransfer.Continue")];
    return [details componentsJoinedByString:@" "];
}

- (void)updateNextButton
{
    bool enabled = _transferred || [self selectedSections].count != 0;
    _nextButton.enabled = enabled;
    _nextButton.alpha = enabled ? 1.0f : 0.5f;
}

- (void)reloadContent
{
    if (_transferred)
    {
        _titleLabel.text = TGLocalized(@"OnegramTransfer.DoneTitle");
        _textLabel.text = [[NSString alloc] initWithFormat:TGLocalized(@"OnegramTransfer.DoneText"), (int)[_settings changeCountInSections:[self selectedSections]]];
        _detailLabel.text = [self resultDetails];
    }
    else
    {
        _titleLabel.text = TGLocalized(@"OnegramTransfer.Title");
        _textLabel.text = TGLocalized(@"OnegramTransfer.Text");
    }
    _detailLabel.hidden = !_transferred;
    _sectionsView.hidden = _transferred;
    [_nextButton setTitle:TGLocalized(_transferred ? @"Common.Next" : @"OnegramTransfer.Accept") forState:UIControlStateNormal];
    [_secondaryButton setTitle:TGLocalized(_transferred ? @"OnegramTransfer.Revert" : @"OnegramTransfer.Decline") forState:UIControlStateNormal];
    [self updateNextButton];
    [self applyColors];
    [self updateLayoutAnimated];
}

- (CGFloat)layoutLabel:(UILabel *)label left:(CGFloat)left top:(CGFloat)top width:(CGFloat)width
{
    CGFloat height = CGCeil([label sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height);
    label.frame = CGRectMake(left, top, width, height);
    return top + height;
}

- (CGFloat)layoutSectionsWithLeft:(CGFloat)left top:(CGFloat)top width:(CGFloat)width maximumHeight:(CGFloat)maximumHeight
{
    CGFloat contentHeight = TGExteriaSectionRowHeight * _sectionRows.count;
    CGFloat height = MIN(contentHeight, MAX(TGExteriaSectionRowHeight * 1.5f, CGFloor(maximumHeight)));
    _sectionsView.frame = CGRectMake(left, top, width, height);
    _sectionsView.contentSize = CGSizeMake(width, contentHeight);
    _sectionsView.scrollEnabled = contentHeight > height;
    [_sectionRows enumerateObjectsUsingBlock:^(TGExteriaSectionRow *row, NSUInteger index, __unused BOOL *stop)
    {
        row.frame = CGRectMake(0.0f, TGExteriaSectionRowHeight * index, width, TGExteriaSectionRowHeight);
    }];
    return top + height;
}

- (CGFloat)layoutPanelContentsForWidth:(CGFloat)width
{
    bool compact = [self compactLayout];
    bool sideBySide = [self sideBySideLayout];
    UIEdgeInsets insets = [self screenInsets];
    CGFloat trailingInset = sideBySide ? insets.right : 0.0f;
    CGFloat contentWidth = MIN(width - trailingInset - 32.0f, TGInterfacePreviewContentMaximumWidth);
    CGFloat contentLeft = CGFloor((width - trailingInset - contentWidth) / 2.0f);
    CGFloat spacing = compact ? 10.0f : 14.0f;
    CGFloat bottomInset = MAX(insets.bottom, compact ? 4.0f : 8.0f);
    CGFloat buttonsHeight = TGInterfacePreviewButtonHeight + TGExteriaSecondaryButtonHeight + bottomInset;
    CGFloat y = sideBySide ? insets.top + 8.0f : spacing;

    y = [self layoutLabel:_textLabel left:contentLeft top:y width:contentWidth] + spacing / 2.0f;
    if (_transferred)
        y = [self layoutLabel:_detailLabel left:contentLeft top:y width:contentWidth] + spacing;
    else
    {
        CGFloat reservedHeight = sideBySide ? 0.0f : insets.top + TGInterfacePreviewHeaderHeight + (compact ? TGExteriaCompactMinimumPreviewHeight : TGExteriaMinimumPreviewHeight);
        CGFloat maximumHeight = self.view.bounds.size.height - reservedHeight - y - spacing - buttonsHeight;
        y = [self layoutSectionsWithLeft:contentLeft top:y width:contentWidth maximumHeight:maximumHeight] + spacing;
    }

    if (sideBySide)
        y = MAX(y, self.view.bounds.size.height - buttonsHeight);
    _nextButton.frame = CGRectMake(contentLeft, y, contentWidth, TGInterfacePreviewButtonHeight);
    _secondaryButton.frame = CGRectMake(contentLeft, y + TGInterfacePreviewButtonHeight, contentWidth, TGExteriaSecondaryButtonHeight);
    return y + buttonsHeight;
}

- (void)sectionPressed:(TGExteriaSectionRow *)row
{
    row.selected = !row.selected;
    [self updateNextButton];
}

- (void)nextPressed
{
    if (_finished)
        return;
    if (_transferred)
    {
        [self finish];
        return;
    }
    _transferred = true;
    [_settings applySections:[self selectedSections]];
    [self reloadContent];
}

- (void)secondaryPressed
{
    if (_finished)
        return;
    if (!_transferred)
    {
        [self finish];
        return;
    }
    _transferred = false;
    [_settings revert];
    [self reloadContent];
}

- (void)finish
{
    if (_finished)
        return;
    _finished = true;
    [self completePreview];
}

@end
