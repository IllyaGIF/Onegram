#import "TGRoundMessageTimeViewModel.h"
#import "TGRoundMessageTimeView.h"
#import "../OnegramPlatform/OGPlatformText.h"

@interface TGRoundMessageTimeViewModel ()
{
    UIFont *_font;
    UIColor *_textColor;
    
    NSString *_time;
}
@end

@implementation TGRoundMessageTimeViewModel

- (instancetype)initWithFont:(UIFont *)font textColor:(UIColor *)textColor
{
    self = [super init];
    if (self != nil)
    {
        _font = font;
        _textColor = textColor;
    }
    return self;
}

- (Class)viewClass
{
    return [TGRoundMessageTimeView class];
}

- (void)setTime:(NSString *)time
{
    _time = time;
    [(TGRoundMessageTimeView *)[self boundView] setText:_time];
}

- (void)bindViewToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage
{
    [super bindViewToContainer:container viewStorage:viewStorage];
    
    TGRoundMessageTimeView *view = (TGRoundMessageTimeView *)[self boundView];
    [view setFont:_font];
    [view setTextColor:_textColor];
    [view setText:_time];
}

- (void)unbindView:(TGModernViewStorage *)viewStorage
{
    [super unbindView:viewStorage];
}

- (void)layoutForContainerSize:(CGSize)containerSize
{
    CGRect frame = self.frame;
    frame.size = OGPlatformTextSize(@"8:8:88", _font, containerSize, NSLineBreakByWordWrapping);
    frame.size.width = CGFloor(frame.size.width);
    frame.size.height = CGFloor(frame.size.height);
    self.frame = frame;
}


@end
