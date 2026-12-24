#import "TGUserInfoBusinessHoursCollectionItemView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"

enum { TGUserInfoBusinessHoursDayCount = 6 };
static const CGFloat TGUserInfoBusinessHoursArrowWidth = 13.0f;
static const CGFloat TGUserInfoBusinessHoursArrowHeight = 8.0f;

typedef struct {
    CGRect titleFrame;
    CGRect statusFrame;
    CGRect todayFrame;
    CGRect switchFrame;
    CGRect arrowFrame;
    CGRect dayTitleFrames[TGUserInfoBusinessHoursDayCount];
    CGRect dayTextFrames[TGUserInfoBusinessHoursDayCount];
    CGFloat height;
} TGUserInfoBusinessHoursLayout;

static UIFont *TGUserInfoBusinessHoursTitleFont(void)
{
    return TGSystemFontOfSize(14.0f);
}

static UIFont *TGUserInfoBusinessHoursStatusFont(void)
{
    return TGSystemFontOfSize(17.0f);
}

static UIFont *TGUserInfoBusinessHoursValueFont(void)
{
    return TGSystemFontOfSize(15.0f);
}

static UIFont *TGUserInfoBusinessHoursSwitchFont(void)
{
    return TGSystemFontOfSize(12.0f);
}

static CGSize TGUserInfoBusinessHoursTextSize(NSString *text, UIFont *font, CGFloat width)
{
    if (text.length == 0)
        return CGSizeZero;
    CGSize size = [text sizeWithFont:font constrainedToSize:CGSizeMake(MAX(1.0f, width), CGFLOAT_MAX) lineBreakMode:NSLineBreakByWordWrapping];
    return CGSizeMake(CGCeil(size.width), CGCeil(size.height));
}

static CGRect TGUserInfoBusinessHoursMirroredFrame(CGRect frame, CGFloat width)
{
    return CGRectMake(width - CGRectGetMaxX(frame), frame.origin.y, frame.size.width, frame.size.height);
}

static TGUserInfoBusinessHoursLayout TGUserInfoBusinessHoursMakeLayout(TGUserInfoBusinessHoursContent *content, bool expanded, CGFloat width, UIEdgeInsets safeAreaInset)
{
    TGUserInfoBusinessHoursLayout layout;
    memset(&layout, 0, sizeof(layout));

    safeAreaInset = TGCollectionItemViewTelegramContentInset(safeAreaInset);
    CGFloat left = 15.0f + safeAreaInset.left;
    CGFloat right = width - 15.0f - safeAreaInset.right;
    CGFloat contentWidth = MAX(1.0f, right - left);

    CGSize titleSize = TGUserInfoBusinessHoursTextSize(content.title, TGUserInfoBusinessHoursTitleFont(), contentWidth);
    layout.titleFrame = CGRectMake(left, 11.0f, titleSize.width, titleSize.height);

    CGFloat valueRight = content.expandable ? right - TGUserInfoBusinessHoursArrowWidth - 8.0f : right;

    CGSize statusSize = TGUserInfoBusinessHoursTextSize(content.statusText, TGUserInfoBusinessHoursStatusFont(), contentWidth);
    layout.statusFrame = CGRectMake(left, 30.0f, statusSize.width, statusSize.height);

    CGSize todaySize = TGUserInfoBusinessHoursTextSize(content.todayText, TGUserInfoBusinessHoursValueFont(), MAX(60.0f, valueRight - left - statusSize.width - 12.0f));
    layout.todayFrame = CGRectMake(valueRight - todaySize.width, 32.0f, todaySize.width, todaySize.height);

    if (content.expandable)
        layout.arrowFrame = CGRectMake(right - TGUserInfoBusinessHoursArrowWidth, 30.0f + CGFloor((MAX(statusSize.height, 21.0f) - TGUserInfoBusinessHoursArrowHeight) / 2.0f), TGUserInfoBusinessHoursArrowWidth, TGUserInfoBusinessHoursArrowHeight);

    CGFloat bottom = MAX(CGRectGetMaxY(layout.statusFrame), CGRectGetMaxY(layout.todayFrame));
    if (content.timezoneSwitchTitle.length != 0)
    {
        CGSize switchSize = TGUserInfoBusinessHoursTextSize(content.timezoneSwitchTitle, TGUserInfoBusinessHoursSwitchFont(), contentWidth);
        switchSize.width += 14.0f;
        switchSize.height += 4.0f;
        layout.switchFrame = CGRectMake(valueRight - switchSize.width, CGRectGetMaxY(layout.todayFrame) + 5.0f, switchSize.width, switchSize.height);
        bottom = MAX(bottom, CGRectGetMaxY(layout.switchFrame));
    }

    CGFloat collapsedHeight = MAX(61.0f, bottom + 10.0f);
    CGFloat currentY = collapsedHeight - 1.0f;
    NSUInteger dayCount = MIN(MIN(content.dayTitles.count, content.dayTexts.count), TGUserInfoBusinessHoursDayCount);
    for (NSUInteger i = 0; i < dayCount; i++)
    {
        CGSize dayTitleSize = TGUserInfoBusinessHoursTextSize(content.dayTitles[i], TGUserInfoBusinessHoursValueFont(), contentWidth);
        CGSize dayTextSize = TGUserInfoBusinessHoursTextSize(content.dayTexts[i], TGUserInfoBusinessHoursValueFont(), MAX(60.0f, valueRight - left - dayTitleSize.width - 12.0f));
        layout.dayTitleFrames[i] = CGRectMake(left, currentY, dayTitleSize.width, dayTitleSize.height);
        layout.dayTextFrames[i] = CGRectMake(valueRight - dayTextSize.width, currentY, dayTextSize.width, dayTextSize.height);
        currentY += MAX(dayTitleSize.height, dayTextSize.height) + 10.0f;
    }
    layout.height = expanded && content.expandable && dayCount != 0 ? currentY + 2.0f : collapsedHeight;

    if (TGIsRTL())
    {
        layout.titleFrame = TGUserInfoBusinessHoursMirroredFrame(layout.titleFrame, width);
        layout.statusFrame = TGUserInfoBusinessHoursMirroredFrame(layout.statusFrame, width);
        layout.todayFrame = TGUserInfoBusinessHoursMirroredFrame(layout.todayFrame, width);
        layout.switchFrame = TGUserInfoBusinessHoursMirroredFrame(layout.switchFrame, width);
        layout.arrowFrame = TGUserInfoBusinessHoursMirroredFrame(layout.arrowFrame, width);
        for (NSUInteger i = 0; i < TGUserInfoBusinessHoursDayCount; i++)
        {
            layout.dayTitleFrames[i] = TGUserInfoBusinessHoursMirroredFrame(layout.dayTitleFrames[i], width);
            layout.dayTextFrames[i] = TGUserInfoBusinessHoursMirroredFrame(layout.dayTextFrames[i], width);
        }
    }
    return layout;
}

static UIImage *TGUserInfoBusinessHoursArrowImage(UIColor *color)
{
    CGSize size = CGSizeMake(TGUserInfoBusinessHoursArrowWidth, TGUserInfoBusinessHoursArrowHeight);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 2.0f);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextMoveToPoint(context, 1.5f, 1.5f);
    CGContextAddLineToPoint(context, size.width / 2.0f, size.height - 1.5f);
    CGContextAddLineToPoint(context, size.width - 1.5f, 1.5f);
    CGContextStrokePath(context);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

@implementation TGUserInfoBusinessHoursContent

@end

@interface TGUserInfoBusinessHoursCollectionItemView ()
{
    UIView *_separatorView;
    UILabel *_titleLabel;
    UILabel *_statusLabel;
    UILabel *_todayLabel;
    TGModernButton *_switchButton;
    UIImageView *_arrowView;
    NSMutableArray *_dayTitleLabels;
    NSMutableArray *_dayTextLabels;

    TGUserInfoBusinessHoursContent *_content;
    bool _expanded;
}

@end

@implementation TGUserInfoBusinessHoursCollectionItemView

+ (CGFloat)heightForContent:(TGUserInfoBusinessHoursContent *)content expanded:(bool)expanded width:(CGFloat)width safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    return TGUserInfoBusinessHoursMakeLayout(content, expanded, width, safeAreaInset).height;
}

- (UILabel *)makeLabelWithFont:(UIFont *)font
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.font = font;
    label.numberOfLines = 0;
    label.lineBreakMode = NSLineBreakByWordWrapping;
    [self.contentView addSubview:label];
    return label;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.selectionInsets = UIEdgeInsetsMake(TGScreenPixel, 0.0f, 0.0f, 0.0f);

        _separatorView = [[UIView alloc] init];
        [self.backgroundView addSubview:_separatorView];

        bool rtl = TGIsRTL();
        _titleLabel = [self makeLabelWithFont:TGUserInfoBusinessHoursTitleFont()];
        _titleLabel.textAlignment = rtl ? NSTextAlignmentRight : NSTextAlignmentLeft;
        _statusLabel = [self makeLabelWithFont:TGUserInfoBusinessHoursStatusFont()];
        _statusLabel.textAlignment = rtl ? NSTextAlignmentRight : NSTextAlignmentLeft;
        _todayLabel = [self makeLabelWithFont:TGUserInfoBusinessHoursValueFont()];
        _todayLabel.textAlignment = rtl ? NSTextAlignmentLeft : NSTextAlignmentRight;

        _switchButton = [[TGModernButton alloc] init];
        _switchButton.extendedEdgeInsets = UIEdgeInsetsMake(12.0f, 12.0f, 12.0f, 12.0f);
        _switchButton.titleLabel.font = TGUserInfoBusinessHoursSwitchFont();
        _switchButton.layer.cornerRadius = 9.0f;
        _switchButton.hidden = true;
        [_switchButton addTarget:self action:@selector(switchButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:_switchButton];

        _arrowView = [[UIImageView alloc] init];
        _arrowView.hidden = true;
        [self.contentView addSubview:_arrowView];

        _dayTitleLabels = [[NSMutableArray alloc] init];
        _dayTextLabels = [[NSMutableArray alloc] init];
        for (NSUInteger i = 0; i < TGUserInfoBusinessHoursDayCount; i++)
        {
            UILabel *dayTitleLabel = [self makeLabelWithFont:TGUserInfoBusinessHoursValueFont()];
            dayTitleLabel.textAlignment = rtl ? NSTextAlignmentRight : NSTextAlignmentLeft;
            dayTitleLabel.alpha = 0.0f;
            [_dayTitleLabels addObject:dayTitleLabel];

            UILabel *dayTextLabel = [self makeLabelWithFont:TGUserInfoBusinessHoursValueFont()];
            dayTextLabel.textAlignment = rtl ? NSTextAlignmentLeft : NSTextAlignmentRight;
            dayTextLabel.alpha = 0.0f;
            [_dayTextLabels addObject:dayTextLabel];
        }
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];

    _separatorView.backgroundColor = presentation.pallete.collectionMenuSeparatorColor;
    _titleLabel.textColor = presentation.pallete.collectionMenuTextColor;
    _todayLabel.textColor = presentation.pallete.collectionMenuVariantColor;
    for (UILabel *label in _dayTitleLabels)
        label.textColor = presentation.pallete.collectionMenuTextColor;
    for (UILabel *label in _dayTextLabels)
        label.textColor = presentation.pallete.collectionMenuVariantColor;
    [_switchButton setTitleColor:presentation.pallete.collectionMenuAccentColor forState:UIControlStateNormal];
    _switchButton.backgroundColor = [presentation.pallete.collectionMenuAccentColor colorWithAlphaComponent:0.1f];
    _arrowView.image = TGUserInfoBusinessHoursArrowImage(presentation.pallete.collectionMenuAccessoryColor);
    [self updateStatusColor];
}

- (void)updateStatusColor
{
    _statusLabel.textColor = _content.isOpen ? self.presentation.pallete.dialogEncryptedColor : self.presentation.pallete.collectionMenuDestructiveColor;
}

- (void)switchButtonPressed
{
    if (_timezoneSwitchPressed)
        _timezoneSwitchPressed();
}

- (void)setContent:(TGUserInfoBusinessHoursContent *)content expanded:(bool)expanded animated:(bool)animated
{
    _content = content;
    _expanded = expanded && content.expandable;

    _titleLabel.text = content.title;
    _statusLabel.text = content.statusText;
    _todayLabel.text = content.todayText;
    [self updateStatusColor];

    _switchButton.hidden = content.timezoneSwitchTitle.length == 0;
    [_switchButton setTitle:content.timezoneSwitchTitle forState:UIControlStateNormal];
    _arrowView.hidden = !content.expandable;

    for (NSUInteger i = 0; i < TGUserInfoBusinessHoursDayCount; i++)
    {
        [_dayTitleLabels[i] setText:i < content.dayTitles.count ? content.dayTitles[i] : nil];
        [_dayTextLabels[i] setText:i < content.dayTexts.count ? content.dayTexts[i] : nil];
    }

    void (^changes)(void) = ^
    {
        CGFloat alpha = _expanded ? 1.0f : 0.0f;
        for (UILabel *label in _dayTitleLabels)
            label.alpha = alpha;
        for (UILabel *label in _dayTextLabels)
            label.alpha = alpha;
        _arrowView.transform = _expanded ? CGAffineTransformMakeRotation((CGFloat)M_PI) : CGAffineTransformIdentity;
    };
    if (animated)
        [UIView animateWithDuration:0.25 animations:changes];
    else
        changes();

    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGRect bounds = self.bounds;

    CGFloat separatorHeight = TGScreenPixel;
    CGFloat separatorInset = 15.0f + self.safeAreaInset.left;
    _separatorView.hidden = [TGPresentation classicTelegramStyle];
    _separatorView.frame = CGRectMake(separatorInset, bounds.size.height - separatorHeight, bounds.size.width - separatorInset, separatorHeight);

    if (_content == nil)
        return;

    TGUserInfoBusinessHoursLayout layout = TGUserInfoBusinessHoursMakeLayout(_content, _expanded, bounds.size.width, self.safeAreaInset);
    _titleLabel.frame = layout.titleFrame;
    _statusLabel.frame = layout.statusFrame;
    _todayLabel.frame = layout.todayFrame;
    _switchButton.frame = layout.switchFrame;
    _arrowView.bounds = CGRectMake(0.0f, 0.0f, layout.arrowFrame.size.width, layout.arrowFrame.size.height);
    _arrowView.center = CGPointMake(CGRectGetMidX(layout.arrowFrame), CGRectGetMidY(layout.arrowFrame));
    for (NSUInteger i = 0; i < TGUserInfoBusinessHoursDayCount; i++)
    {
        [_dayTitleLabels[i] setFrame:layout.dayTitleFrames[i]];
        [_dayTextLabels[i] setFrame:layout.dayTextFrames[i]];
    }
}

@end
