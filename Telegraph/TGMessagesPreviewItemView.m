#import "TGMessagesPreviewItemView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetController.h"

#import "TGMessagesPreviewView.h"

static const CGFloat TGMessagesPreviewSideInset = 16.0f;
static const CGFloat TGMessagesPreviewVerticalPadding = 8.0f;
static const CGFloat TGMessagesPreviewMinimumHeight = 120.0f;
static const CGFloat TGMessagesPreviewReservedHeight = 60.0f;

@interface TGMessagesPreviewItemView ()
{
    UILabel *_titleLabel;
    UILabel *_subtitleLabel;
    NSUInteger _buttonCount;
}
@end

@implementation TGMessagesPreviewItemView

- (instancetype)initWithPreviewView:(TGMessagesPreviewView *)previewView buttonCount:(NSUInteger)buttonCount
{
    self = [super initWithType:TGMenuSheetItemTypeDefault];
    if (self != nil)
    {
        _buttonCount = buttonCount;
        
        _titleLabel = [self labelWithFont:TGMediumSystemFontOfSize(16.0f) color:[UIColor blackColor]];
        _subtitleLabel = [self labelWithFont:TGSystemFontOfSize(13.0f) color:UIColorRGB(0x8e8e93)];
        
        _previewView = previewView;
        [self addSubview:_previewView];
    }
    return self;
}

- (UILabel *)labelWithFont:(UIFont *)font color:(UIColor *)color
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.textAlignment = NSTextAlignmentCenter;
    label.font = font;
    label.textColor = color;
    label.adjustsFontSizeToFitWidth = true;
    label.minimumFontSize = 10.0f;
    [self addSubview:label];
    return label;
}

- (void)setPallete:(TGMenuSheetPallete *)pallete
{
    [super setPallete:pallete];
    _titleLabel.textColor = pallete.textColor;
    _subtitleLabel.textColor = pallete.secondaryTextColor;
}

- (void)setTitle:(NSString *)title subtitle:(NSString *)subtitle
{
    _titleLabel.text = title;
    _subtitleLabel.text = subtitle;
    [self setNeedsLayout];
}

- (CGFloat)headerHeight
{
    if (_titleLabel.text.length == 0)
        return 0.0f;
    return _subtitleLabel.text.length == 0 ? 40.0f : 54.0f;
}

- (CGFloat)maximumPreviewHeightForScreenHeight:(CGFloat)screenHeight
{
    CGFloat buttonsHeight = _buttonCount * TGMenuSheetButtonItemViewHeight;
    return MAX(TGMessagesPreviewMinimumHeight, screenHeight - buttonsHeight - [self headerHeight] - TGMessagesPreviewReservedHeight);
}

- (CGFloat)preferredHeightForWidth:(CGFloat)width screenHeight:(CGFloat)screenHeight
{
    CGFloat maximumHeight = [self maximumPreviewHeightForScreenHeight:screenHeight];
    if (fabs(_previewView.frame.size.width - width) > FLT_EPSILON)
    {
        _previewView.frame = CGRectMake(0.0f, [self headerHeight], width, maximumHeight);
        [_previewView layoutIfNeeded];
    }
    CGFloat contentHeight = _previewView.contentHeight + TGMessagesPreviewVerticalPadding;
    return CGCeil([self headerHeight] + MIN(maximumHeight, contentHeight));
}

- (bool)handlesPan
{
    return true;
}

- (bool)passPanOffset:(CGFloat)__unused offset
{
    return !_previewView.scrollsContent;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    CGSize size = self.bounds.size;
    CGFloat headerHeight = [self headerHeight];
    CGFloat labelWidth = MAX(0.0f, size.width - TGMessagesPreviewSideInset * 2.0f);
    bool hasSubtitle = _subtitleLabel.text.length != 0;
    _titleLabel.frame = CGRectMake(TGMessagesPreviewSideInset, hasSubtitle ? 9.0f : 10.0f, labelWidth, 20.0f);
    _subtitleLabel.frame = CGRectMake(TGMessagesPreviewSideInset, 30.0f, labelWidth, 17.0f);
    _titleLabel.hidden = headerHeight < FLT_EPSILON;
    _subtitleLabel.hidden = !hasSubtitle;
    _previewView.frame = CGRectMake(0.0f, headerHeight, size.width, MAX(0.0f, size.height - headerHeight));
}

@end
