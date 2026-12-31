#import "TGSelectBetweenButton.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressSpinnerView.h"

#import "TGPresentation.h"

static const CGFloat TGSelectBetweenButtonHeight = 32.0f;
static const CGFloat TGSelectBetweenButtonSideInset = 14.0f;

@interface TGSelectBetweenButton ()
{
    TGActivityIndicatorView *_activityView;
}

@end

@implementation TGSelectBetweenButton

- (instancetype)initWithPresentation:(TGPresentation *)presentation
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        self.exclusiveTouch = true;
        self.backgroundColor = presentation.pallete.chatSystemBackgroundColor;
        self.layer.cornerRadius = TGSelectBetweenButtonHeight / 2.0f;
        self.titleLabel.font = TGMediumSystemFontOfSize(14.0f);
        self.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        self.contentEdgeInsets = UIEdgeInsetsMake(0.0f, TGSelectBetweenButtonSideInset, 0.0f, TGSelectBetweenButtonSideInset);
        [self setTitleColor:presentation.pallete.chatSystemTextColor forState:UIControlStateNormal];
        [self setTitle:TGLocalized(@"Conversation.SelectBetween") forState:UIControlStateNormal];
    }
    return self;
}

- (void)setLoading:(bool)loading
{
    if (_loading == loading)
        return;
    _loading = loading;
    self.userInteractionEnabled = !loading;
    [self setTitle:loading ? nil : TGLocalized(@"Conversation.SelectBetween") forState:UIControlStateNormal];
    if (loading && _activityView == nil)
    {
        _activityView = [[TGActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite];
        _activityView.color = [self titleColorForState:UIControlStateNormal];
        [self addSubview:_activityView];
        [self setNeedsLayout];
    }
    if (loading)
        [_activityView startAnimating];
    else
        [_activityView stopAnimating];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    _activityView.center = CGPointMake(CGFloor(self.bounds.size.width / 2.0f), CGFloor(self.bounds.size.height / 2.0f));
}

- (CGSize)sizeThatFits:(CGSize)size
{
    CGFloat titleWidth = CGCeil([TGLocalized(@"Conversation.SelectBetween") sizeWithFont:self.titleLabel.font].width);
    return CGSizeMake(MIN(size.width, titleWidth + TGSelectBetweenButtonSideInset * 2.0f), TGSelectBetweenButtonHeight);
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.6f : 1.0f;
}

@end
