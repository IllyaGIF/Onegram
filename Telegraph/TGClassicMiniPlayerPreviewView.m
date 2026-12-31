#import "TGClassicMiniPlayerPreviewView.h"

#import "TGMusicPlayerView.h"

static const CGFloat TGClassicMiniPlayerPreviewTopMargin = 12.0f;
static const CGFloat TGClassicMiniPlayerPreviewBottomMargin = 4.0f;

@interface TGClassicMiniPlayerPreviewView ()
{
    TGMusicPlayerView *_playerView;
}

@end

@implementation TGClassicMiniPlayerPreviewView

- (instancetype)initWithPresentation:(TGPresentation *)presentation
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        self.sideMargin = 0.0f;
        self.topMargin = TGClassicMiniPlayerPreviewTopMargin;
        self.userInteractionEnabled = false;
        _playerView = [[TGMusicPlayerView alloc] initPreviewWithPresentation:presentation];
        [self addSubview:_playerView];
    }
    return self;
}

- (CGFloat)heightForWidth:(CGFloat)__unused width
{
    return [_playerView preferredHeight] + TGClassicMiniPlayerPreviewBottomMargin;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    _playerView.frame = CGRectMake(0.0f, 0.0f, self.bounds.size.width, [_playerView preferredHeight]);
}

@end
