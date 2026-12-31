#import "TGConversationScrollButton.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"
#import "TGPresentationAssets.h"
#import "TGCurrentStyle.h"

#import "../OnegramPlatform/OGPlatformGraphics.h"
#import "../OnegramUI/Material/OGMaterialRipple.h"

@interface TGConversationScrollButton () {
    TGConversationScrollButtonKind _kind;
    UIImageView *_badgeBackround;
    UILabel *_badgeLabel;
    OGCurrentGlassView *_currentGlassView;
}

@end

@implementation TGConversationScrollButton

- (instancetype)initWithKind:(TGConversationScrollButtonKind)kind {
    self = [super initWithFrame:CGRectMake(0.0f, 0.0f, 38.0f, 38.0f)];
    if (self != nil) {
        _kind = kind;
        
        _badgeBackround = [[UIImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 22.0f, 22.0f)];
        _badgeLabel = [[UILabel alloc] init];
        _badgeLabel.backgroundColor = [UIColor clearColor];
        _badgeLabel.textColor = [UIColor whiteColor];
        _badgeLabel.font = TGSystemFontOfSize(14);
        [self addSubview:_badgeBackround];
        [self addSubview:_badgeLabel];
        
        _badgeLabel.hidden = true;
        _badgeBackround.hidden = true;
    }
    return self;
}

- (UIImage *)imageWithGlyphColor:(UIColor *)glyphColor backgroundColor:(UIColor *)backgroundColor
{
    UIColor *borderColor = [UIColor clearColor];
    switch (_kind)
    {
        case TGConversationScrollButtonKindMentions:
            return [TGPresentationAssets chatMentionsButton:glyphColor backgroundColor:backgroundColor borderColor:borderColor];
        case TGConversationScrollButtonKindReactions:
            return [TGPresentationAssets chatReactionsButton:glyphColor backgroundColor:backgroundColor borderColor:borderColor];
        default:
            return [TGPresentationAssets chatDownButton:glyphColor backgroundColor:backgroundColor borderColor:borderColor];
    }
}

- (UIImage *)themedImage
{
    switch (_kind)
    {
        case TGConversationScrollButtonKindMentions:
            return _presentation.images.chatMentionsImage;
        case TGConversationScrollButtonKindReactions:
            return _presentation.images.chatReactionsImage;
        default:
            return _presentation.images.chatDownImage;
    }
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
 
    bool current = [TGPresentation currentStyle];
    if (current)
    {
        if (_currentGlassView == nil)
        {
            _currentGlassView = [[OGCurrentGlassView alloc] initWithFrame:self.bounds];
            _currentGlassView.userInteractionEnabled = false;
            [self insertSubview:_currentGlassView atIndex:0];
        }
        [TGCurrentStyle configureGlassView:_currentGlassView dark:presentation.pallete.isDark];
        UIColor *glyphColor = presentation.pallete.isDark ? [UIColor whiteColor] : [UIColor blackColor];
        [self setImage:[self imageWithGlyphColor:glyphColor backgroundColor:[UIColor clearColor]] forState:UIControlStateNormal];
    }
    else if ([TGPresentation materialStyle])
    {
        TGPresentationPallete *pallete = presentation.pallete;
        UIColor *surfaceColor = pallete.menuBackgroundColor ?: pallete.backgroundColor;
        UIColor *glyphColor = pallete.secondaryTextColor ?: pallete.textColor;
        [self setImage:[self imageWithGlyphColor:glyphColor backgroundColor:surfaceColor] forState:UIControlStateNormal];
        self.adjustsImageWhenHighlighted = false;
        OGMaterialRippleView *rippleView = [OGMaterialRippleView attachToControl:self];
        rippleView.rippleColor = OGMaterialRippleColor(pallete.isDark);
        rippleView.layer.cornerRadius = self.bounds.size.height / 2.0f;
        [self bringSubviewToFront:rippleView];
        [self bringSubviewToFront:_badgeBackround];
        [self bringSubviewToFront:_badgeLabel];
        OGPlatformApplyRoundedViewShadow(self, [UIColor blackColor], pallete.isDark ? 0.4f : 0.22f, 3.0f, CGSizeMake(0.0f, 1.5f), self.bounds.size.height / 2.0f);
    }
    else
        [self setImage:[self themedImage] forState:UIControlStateNormal];
    _currentGlassView.hidden = !current;
    
    _badgeBackround.image = presentation.images.chatBadgeImage;
    _badgeLabel.textColor = presentation.pallete.accentContrastColor;
    _badgeLabel.font = [TGPresentation classicTelegramStyle] ? [TGPresentation classicTelegramBoldFontOfSize:13.0f] : TGSystemFontOfSize(14.0f);
    [self setImage:[TGPresentation classicTelegramStyle] && _kind == TGConversationScrollButtonKindDown ? [TGPresentation classicIOS6ResourceImage:@"ConversationScrollDown_Highlighted"] : nil forState:UIControlStateHighlighted];
}

- (void)setBadgeCount:(NSInteger)badgeCount {
    if (_badgeCount != badgeCount) {
        _badgeCount = badgeCount;
        
        if (badgeCount <= 0) {
            _badgeLabel.hidden = true;
            _badgeBackround.hidden = true;
        } else {
            _badgeLabel.hidden = false;
            _badgeBackround.hidden = false;
            _badgeLabel.text = [NSString stringWithFormat:@"%d", (int)badgeCount];
            [_badgeLabel sizeToFit];
            [self setNeedsLayout];
        }
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    
    if (_currentGlassView != nil)
    {
        _currentGlassView.frame = self.bounds;
        _currentGlassView.cornerRadius = self.bounds.size.height / 2.0f;
        if ([self.subviews objectAtIndex:0] != _currentGlassView)
            [self sendSubviewToBack:_currentGlassView];
    }
    
    if (!_badgeLabel.hidden) {
        _badgeLabel.frame = CGRectMake(TGScreenPixelFloor((self.frame.size.width - _badgeLabel.frame.size.width) / 2.0f), -11.0f, _badgeLabel.frame.size.width, _badgeLabel.frame.size.height);
        CGFloat backgroundWidth = MAX(22.0f, _badgeLabel.frame.size.width + 12.0f);
        _badgeBackround.frame = CGRectMake(TGScreenPixelFloor((self.frame.size.width - backgroundWidth) / 2.0f), _badgeLabel.frame.origin.y - 3.0f + TGScreenPixel, backgroundWidth, _badgeBackround.frame.size.height);
    }
}

@end
