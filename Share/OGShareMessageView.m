#import "OGShareMessageView.h"

static const CGFloat OGShareMessageMargin = 24.0f;

@implementation OGShareMessageView
{
    UILabel *_label;
}

- (instancetype)initWithText:(NSString *)text
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _label = [[UILabel alloc] init];
        _label.font = [UIFont systemFontOfSize:17.0f];
        _label.textColor = [UIColor blackColor];
        _label.textAlignment = NSTextAlignmentCenter;
        _label.numberOfLines = 0;
        _label.text = text;
        [self.cardView addSubview:_label];
    }
    return self;
}

- (CGFloat)cardHeightForWidth:(CGFloat)width
{
    return (CGFloat)ceil([_label sizeThatFits:CGSizeMake(width - OGShareMessageMargin * 2.0f, CGFLOAT_MAX)].height) + OGShareMessageMargin * 2.0f;
}

- (void)layoutCard
{
    _label.frame = CGRectInset(self.cardView.bounds, OGShareMessageMargin, OGShareMessageMargin);
}

@end
