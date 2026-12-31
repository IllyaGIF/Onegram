#import "TGWallpaperItemCell.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGWallpaperInfo.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGRemoteImageView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGCheckButtonView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGColorWallpaperInfo.h"

#import "TGPresentation.h"
#import "TGCloudThemeWallpaper.h"

static const CGFloat TGWallpaperItemMinimumContrast = 0.1f;
static const CGFloat TGWallpaperItemMaterialCornerRadius = 16.0f;

static CGFloat TGWallpaperItemLuminance(uint32_t rgb)
{
    return (0.299f * ((rgb >> 16) & 0xff) + 0.587f * ((rgb >> 8) & 0xff) + 0.114f * (rgb & 0xff)) / 255.0f;
}

@interface TGWallpaperItemCell ()
{
    TGRemoteImageView *_imageView;
    TGCheckButtonView *_checkView;
}

@end

@implementation TGWallpaperItemCell

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _imageView = [[TGRemoteImageView alloc] initWithFrame:self.bounds];
        _imageView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _imageView.fadeTransition = true;
        _imageView.clipsToBounds = true;
        _imageView.contentMode = UIViewContentModeScaleAspectFill;
        [self addSubview:_imageView];
    }
    return self;
}

- (void)setWallpaperInfo:(TGWallpaperInfo *)wallpaperInfo
{
    _wallpaperInfo = wallpaperInfo;
    CGFloat cornerRadius = [TGPresentation materialStyle] ? TGWallpaperItemMaterialCornerRadius : 0.0f;
    self.layer.cornerRadius = cornerRadius;
    _imageView.layer.cornerRadius = cornerRadius;
    UIImage *thumbnailImage = [wallpaperInfo thumbnailImage];
    if (thumbnailImage != nil)
        [_imageView loadImage:thumbnailImage];
    else if ([wallpaperInfo isKindOfClass:[TGPatternWallpaperInfo class]])
    {
        TGPatternWallpaperInfo *patternInfo = (TGPatternWallpaperInfo *)wallpaperInfo;
        if (patternInfo.thumbnailUrl.length != 0)
            [_imageView loadImage:patternInfo.thumbnailUrl filter:[patternInfo thumbnailFilter] placeholder:[patternInfo placeholderImage]];
        else
            [_imageView loadImage:[patternInfo placeholderImage]];
    }
    else
        [_imageView loadImage:[wallpaperInfo thumbnailUrl] filter:nil placeholder:self.presentation.images.placeholderImage];
    
    if ([wallpaperInfo isKindOfClass:[TGColorWallpaperInfo class]] && ((TGColorWallpaperInfo *)wallpaperInfo).color == TGColorHexCode([UIColor whiteColor]))
    {
        self.layer.borderWidth = TGScreenPixel;
        self.layer.borderColor = UIColorRGB(0xc7c7cc).CGColor;
    }
    else if ([self blendsWithBackground:wallpaperInfo])
    {
        self.layer.borderWidth = TGScreenPixel;
        self.layer.borderColor = self.presentation.pallete.collectionMenuSeparatorColor.CGColor;
    }
    else
    {
        self.layer.borderWidth = 0.0f;
        self.layer.borderColor = NULL;
    }
}

- (bool)blendsWithBackground:(TGWallpaperInfo *)wallpaperInfo
{
    uint32_t color = 0;
    if ([wallpaperInfo isKindOfClass:[TGColorWallpaperInfo class]])
        color = ((TGColorWallpaperInfo *)wallpaperInfo).color;
    else if (![wallpaperInfo isKindOfClass:[TGPatternWallpaperInfo class]] || !((TGPatternWallpaperInfo *)wallpaperInfo).isDark)
        return false;
    CGFloat background = TGWallpaperItemLuminance(TGColorHexCode(self.presentation.pallete.collectionMenuCellBackgroundColor));
    return fabs(TGWallpaperItemLuminance(color) - background) < TGWallpaperItemMinimumContrast;
}

- (UIImage *)currentImage
{
    UIImage *image = [_imageView currentImage];
    if (image == nil && [_wallpaperInfo isKindOfClass:[TGPatternWallpaperInfo class]])
        return [(TGPatternWallpaperInfo *)_wallpaperInfo placeholderImage];
    return image;
}

- (void)setIsSelected:(bool)isSelected
{
    _isSelected = isSelected;
    
    if (_checkView == nil)
    {
        _checkView = [[TGCheckButtonView alloc] initWithStyle:TGCheckButtonStyleMedia];
        _checkView.frame = CGRectMake(self.frame.size.width - 3.0f - _checkView.frame.size.width, self.frame.size.height - 3.0f - _checkView.frame.size.height, _checkView.frame.size.width, _checkView.frame.size.height);
        [_checkView setSelected:true animated:false];
        _checkView.userInteractionEnabled = false;
        [self addSubview:_checkView];
    }
    _checkView.hidden = !isSelected;
}

@end
