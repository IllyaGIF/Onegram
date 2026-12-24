#import "TGStickerAssociatedInputPanelCell.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGImageView.h"
#import "TGAnimatedStickerView.h"
#import "TGDocumentMediaAttachment+Telegraph.h"

@interface TGStickerAssociatedInputPanelCell ()
{
    TGImageView *_imageView;
    TGAnimatedStickerView *_animatedView;
    NSString *_previousUri;
    
    bool _highlighted;
}

@end

@implementation TGStickerAssociatedInputPanelCell

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _imageView = [[TGImageView alloc] initWithFrame:CGRectMake(3.0f - TGRetinaPixel, 3.0f, 64.0f, 64.0f)];
        _imageView.contentMode = UIViewContentModeScaleAspectFit;
        [self.contentView addSubview:_imageView];
    }
    return self;
}

- (void)prepareForReuse
{
    [super prepareForReuse];
    
    _previousUri = nil;
    [_imageView reset];
    [_animatedView reset];
}

- (void)setDocument:(TGDocumentMediaAttachment *)document
{
    _document = document;
    
    NSString *uri = [document stickerPreviewUriForSize:CGSizeMake(128.0f, 128.0f)];
    if ([_previousUri isEqualToString:uri])
        return;
    
    _previousUri = uri;
    if ([TGAnimatedStickerView isAnimatedStickerDocument:document])
    {
        [_imageView reset];
        _imageView.hidden = true;
        if (_animatedView == nil)
        {
            _animatedView = [[TGAnimatedStickerView alloc] initWithFrame:_imageView.frame];
            _animatedView.playing = false;
            [self.contentView addSubview:_animatedView];
        }
        _animatedView.hidden = false;
        [_animatedView setDocument:document placeholderUri:uri];
    }
    else
    {
        [_animatedView reset];
        _animatedView.hidden = true;
        _imageView.hidden = false;
        [_imageView loadUri:uri withOptions:nil];
    }
}

- (void)setHighlighted:(bool)highlighted animated:(bool)__unused animated
{
    if (_highlighted != highlighted)
    {
        _highlighted = highlighted;
        
        if (iosMajorVersion() >= 8)
        {
            [UIView animateWithDuration:0.6 delay:0.0 usingSpringWithDamping:0.6f initialSpringVelocity:0.0f options:UIViewAnimationOptionBeginFromCurrentState animations:^
            {
                CGAffineTransform transform = _highlighted ? CGAffineTransformMakeScale(0.8f, 0.8f) : CGAffineTransformIdentity;
                _imageView.transform = transform;
                _animatedView.transform = transform;
            } completion:nil];
        }
    }
}

@end
