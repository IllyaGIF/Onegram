#import "TGModernConversationRestrictedInputPanel.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"
#import "TGCurrentStyle.h"

static const CGFloat TGModernConversationRestrictedInputPanelCurrentHeight = 40.0f;
static const CGFloat TGModernConversationRestrictedInputPanelCurrentInset = 8.0f;
static const CGFloat TGModernConversationRestrictedInputPanelCurrentVerticalInset = 6.0f;

@interface TGModernConversationRestrictedInputPanel ()
{
    CALayer *_stripeLayer;
    
    UILabel *_label;
    
    bool _current;
    OGCurrentGlassView *_currentGlassView;
    UIEdgeInsets _safeAreaInset;
}

@end

@implementation TGModernConversationRestrictedInputPanel

- (CGFloat)baseHeight {
    if ([TGPresentation currentStyle])
        return TGModernConversationRestrictedInputPanelCurrentHeight + TGModernConversationRestrictedInputPanelCurrentVerticalInset * 2.0f;
    
    static CGFloat value = 0.0f;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^ {
        value = UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone ? 45.0f : 56.0f;
    });

    return value;
}

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:CGRectMake(frame.origin.x, frame.origin.y, frame.size.width, [self baseHeight])];
    if (self)
    {
        self.backgroundColor = UIColorRGB(0xf7f7f7);
        
        _stripeLayer = [[CALayer alloc] init];
        _stripeLayer.backgroundColor = UIColorRGB(0xb2b2b2).CGColor;
        [self.layer addSublayer:_stripeLayer];
        
        _label = [[UILabel alloc] init];
        _label.font = TGSystemFontOfSize(13.0f);
        _label.textColor = UIColorRGB(0x8e8e93);
        _label.numberOfLines = 0;
        _label.textAlignment = NSTextAlignmentCenter;
        [self addSubview:_label];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    
    _current = [TGPresentation currentStyle];
    self.backgroundColor = _current ? [UIColor clearColor] : presentation.pallete.barBackgroundColor;
    _stripeLayer.backgroundColor = presentation.pallete.barSeparatorColor.CGColor;
    _stripeLayer.hidden = _current;
    _label.textColor = presentation.pallete.secondaryTextColor;
    if (_current && _currentGlassView == nil)
    {
        _currentGlassView = [[OGCurrentGlassView alloc] init];
        _currentGlassView.userInteractionEnabled = false;
        [self insertSubview:_currentGlassView belowSubview:_label];
    }
    _currentGlassView.hidden = !_current;
    if (_current)
    {
        [TGCurrentStyle configureGlassView:_currentGlassView dark:presentation.pallete.isDark];
        _currentGlassView.cornerRadius = TGModernConversationRestrictedInputPanelCurrentHeight / 2.0f;
    }
    [self setNeedsLayout];
}

- (void)setTimeout:(int32_t)timeout {
    if (timeout == 0 || timeout == INT32_MAX) {
        _label.text = TGLocalized(@"Conversation.RestrictedText");
    } else {
        NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
        [formatter setDateFormat:@"E, d MMM HH:mm"];
        formatter.locale = [[NSLocale alloc] initWithLocaleIdentifier:effectiveLocalization().languageCode];
        NSString *dateStringPlain = [formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:timeout]];
        
        _label.text = [NSString stringWithFormat:TGLocalized(@"Conversation.RestrictedTextTimed"), dateStringPlain];
    }
    [self setNeedsLayout];
}

- (void)adjustForSize:(CGSize)size keyboardHeight:(CGFloat)keyboardHeight duration:(NSTimeInterval)duration animationCurve:(int)animationCurve contentAreaHeight:(CGFloat)contentAreaHeight safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    [self _adjustForSize:size keyboardHeight:keyboardHeight duration:duration animationCurve:animationCurve contentAreaHeight:contentAreaHeight safeAreaInset:safeAreaInset];
}

- (void)_adjustForSize:(CGSize)size keyboardHeight:(CGFloat)keyboardHeight duration:(NSTimeInterval)duration animationCurve:(int)animationCurve contentAreaHeight:(CGFloat)__unused contentAreaHeight safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    _safeAreaInset = safeAreaInset;
    dispatch_block_t block = ^
    {
        CGSize messageAreaSize = size;
        
        self.frame = CGRectMake(0, messageAreaSize.height - keyboardHeight - [self baseHeight] - safeAreaInset.bottom, messageAreaSize.width, [self baseHeight] + safeAreaInset.bottom);
        [self layoutSubviews];
    };
    
    if (duration > DBL_EPSILON)
        [UIView animateWithDuration:duration delay:0 options:animationCurve << 16 animations:block completion:nil];
    else
        block();
}

- (void)changeToSize:(CGSize)size keyboardHeight:(CGFloat)keyboardHeight duration:(NSTimeInterval)duration contentAreaHeight:(CGFloat)contentAreaHeight safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    [self _adjustForSize:size keyboardHeight:keyboardHeight duration:duration animationCurve:0 contentAreaHeight:contentAreaHeight safeAreaInset:safeAreaInset];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    _stripeLayer.frame = CGRectMake(0.0f, -TGRetinaPixel, self.frame.size.width, TGRetinaPixel);
    
    if (_current)
    {
        CGFloat height = TGModernConversationRestrictedInputPanelCurrentHeight;
        CGFloat left = _safeAreaInset.left + TGModernConversationRestrictedInputPanelCurrentInset;
        CGFloat width = MAX(0.0f, self.bounds.size.width - left - _safeAreaInset.right - TGModernConversationRestrictedInputPanelCurrentInset);
        CGFloat top = TGModernConversationRestrictedInputPanelCurrentVerticalInset;
        _currentGlassView.frame = CGRectMake(left, top, width, height);
        CGSize labelSize = [_label sizeThatFits:CGSizeMake(MAX(0.0f, width - 32.0f), height - 4.0f)];
        labelSize.height = MIN(labelSize.height, height - 4.0f);
        _label.frame = CGRectMake(left + CGFloor((width - labelSize.width) / 2.0f), top + CGFloor((height - labelSize.height) / 2.0f), labelSize.width, labelSize.height);
        return;
    }
    
    CGSize labelSize = [_label sizeThatFits:CGSizeMake(self.bounds.size.width - 10.0f, [self baseHeight] - 8.0f)];
    _label.frame = CGRectMake(CGFloor((self.bounds.size.width - labelSize.width) / 2.0f), CGFloor(([self baseHeight] - labelSize.height) / 2.0f), labelSize.width, labelSize.height);
}

@end
