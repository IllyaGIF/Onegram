#import "TGUndoBarView.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGTimerTarget.h"

const NSTimeInterval TGUndoBarDuration = 5.0;

static const CGFloat TGUndoBarMinimumHeight = 48.0f;
static const CGFloat TGUndoBarCounterWidth = 48.0f;
static const CGFloat TGUndoBarSideInset = 14.0f;
static const CGFloat TGUndoBarVerticalInset = 12.0f;

@interface TGUndoBarView ()
{
    UILabel *_counterLabel;
    UILabel *_textLabel;
    UIButton *_undoButton;
    NSTimer *_timer;
    int _remainingSeconds;
    bool _showsCounter;
}

@end

@implementation TGUndoBarView

- (instancetype)initWithText:(NSString *)text
{
    return [self initWithText:text icon:nil buttonTitle:TGLocalized(@"Undo.Undo")];
}

- (instancetype)initWithText:(NSString *)text icon:(NSString *)icon buttonTitle:(NSString *)buttonTitle
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        self.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.8f];
        self.layer.cornerRadius = 9.0f;
        
        _remainingSeconds = (int)TGUndoBarDuration;
        _counterLabel = [self labelWithFont:TGMediumSystemFontOfSize(14.0f)];
        _counterLabel.textAlignment = NSTextAlignmentCenter;
        _showsCounter = icon.length == 0;
        if (!_showsCounter)
            _counterLabel.font = TGEmojiFontOfSize(26.0f);
        _counterLabel.text = _showsCounter ? [NSString stringWithFormat:@"%d", _remainingSeconds] : icon;
        
        _textLabel = [self labelWithFont:TGSystemFontOfSize(14.0f)];
        _textLabel.numberOfLines = 0;
        _textLabel.text = text;
        
        _undoButton = [[UIButton alloc] init];
        _undoButton.titleLabel.font = TGSystemFontOfSize(17.0f);
        _undoButton.hidden = buttonTitle.length == 0;
        [_undoButton setTitle:buttonTitle forState:UIControlStateNormal];
        [_undoButton setTitleColor:UIColorRGB(0x5ac8fa) forState:UIControlStateNormal];
        [_undoButton addTarget:self action:@selector(undoButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_undoButton];
        
        _timer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(secondPassed) interval:1.0 repeat:true];
    }
    return self;
}

- (void)dealloc
{
    [_timer invalidate];
}

- (UILabel *)labelWithFont:(UIFont *)font
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.textColor = [UIColor whiteColor];
    label.font = font;
    [self addSubview:label];
    return label;
}

- (CGFloat)undoButtonWidth
{
    if (_undoButton.hidden)
        return TGUndoBarSideInset;
    return CGCeil([[_undoButton titleForState:UIControlStateNormal] sizeWithFont:_undoButton.titleLabel.font].width) + TGUndoBarSideInset * 2.0f;
}

- (CGFloat)heightForWidth:(CGFloat)width
{
    CGFloat textWidth = width - TGUndoBarCounterWidth - [self undoButtonWidth];
    CGFloat textHeight = [_textLabel sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)].height;
    return MAX(TGUndoBarMinimumHeight, CGCeil(textHeight) + TGUndoBarVerticalInset * 2.0f);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    CGFloat undoWidth = [self undoButtonWidth];
    _counterLabel.frame = CGRectMake(0.0f, 0.0f, TGUndoBarCounterWidth, size.height);
    _textLabel.frame = CGRectMake(TGUndoBarCounterWidth, 0.0f, size.width - TGUndoBarCounterWidth - undoWidth, size.height);
    _undoButton.frame = CGRectMake(size.width - undoWidth, 0.0f, undoWidth, size.height);
}

- (void)secondPassed
{
    _remainingSeconds--;
    if (_remainingSeconds <= 0)
        [self dismiss];
    else if (_showsCounter)
        _counterLabel.text = [NSString stringWithFormat:@"%d", _remainingSeconds];
}

- (void)undoButtonPressed
{
    if (_undoPressed != nil)
        _undoPressed();
    [self dismiss];
}

- (void)dismiss
{
    [_timer invalidate];
    _timer = nil;
    self.userInteractionEnabled = false;
    [UIView animateWithDuration:0.2 animations:^
    {
        self.alpha = 0.0f;
    } completion:^(__unused BOOL finished)
    {
        [self removeFromSuperview];
    }];
}

@end
