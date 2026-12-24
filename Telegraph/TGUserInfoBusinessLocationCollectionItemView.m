#import "TGUserInfoBusinessLocationCollectionItemView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGImageView.h"

#import "TGBusinessInfo.h"

@interface TGUserInfoBusinessLocationCollectionItemView ()
{
    TGBusinessLocation *_location;
    CGSize _loadedImageSize;

    TGImageView *_imageView;
}

@end

@implementation TGUserInfoBusinessLocationCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _imageView = [[TGImageView alloc] init];
        _imageView.userInteractionEnabled = false;
        [self addSubview:_imageView];
    }
    return self;
}

- (void)setLocation:(TGBusinessLocation *)location
{
    if (location == _location || [location isEqual:_location])
        return;

    _location = location;
    _loadedImageSize = CGSizeZero;
    [self setNeedsLayout];
}

- (void)updateImageIfNeeded
{
    if (!_location.hasCoordinate)
    {
        [_imageView reset];
        _imageView.hidden = true;
        _loadedImageSize = CGSizeZero;
        return;
    }

    _imageView.hidden = false;
    CGSize imageSize = _imageView.frame.size;
    if (imageSize.width < 1.0f || imageSize.height < 1.0f || CGSizeEqualToSize(imageSize, _loadedImageSize))
        return;

    _loadedImageSize = imageSize;
    NSString *uri = [[NSString alloc] initWithFormat:@"map-thumbnail://?latitude=%f&longitude=%f&width=%d&height=%d&flat=1&cornerRadius=4&offset=-10", _location.latitude, _location.longitude, (int)imageSize.width, (int)imageSize.height];
    [_imageView loadUri:uri withOptions:@{}];
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGSize size = self.bounds.size;
    CGFloat mapSide = MAX(0.0f, MIN(90.0f, size.height - 18.0f));
    CGFloat rightInset = 9.0f + TGCollectionItemViewTelegramContentInset(self.safeAreaInset).right;
    _imageView.frame = CGRectMake(size.width - mapSide - rightInset, TGScreenPixelFloor((size.height - mapSide) / 2.0f), mapSide, mapSide);

    [self updateImageIfNeeded];
}

@end
