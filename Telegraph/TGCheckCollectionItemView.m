#import "TGCheckCollectionItemView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"
#import "TGCollectionItemDescription.h"

@interface TGCheckCollectionItemView ()
{
    UIImageView *_checkView;
    UILabel *_label;
    bool _isChecked;
}

@end

@implementation TGCheckCollectionItemView

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
        self.separatorInset = 44.0f;
#endif
        
        _label = [[UILabel alloc] init];
        _label.textAlignment = NSTextAlignmentLeft;
        _label.textColor = [UIColor blackColor];
        _label.backgroundColor = [UIColor clearColor];
        _label.font = TGSystemFontOfSize(17);
        [self addSubview:_label];
        
        _checkView = [[UIImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 14.0f, 11.0f)];
        [self addSubview:_checkView];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    
    _label.font = TGCollectionItemTitleFont();
    if ([TGPresentation classicTelegramStyle])
    {
        _checkView.image = [TGPresentation classicIOS6ThemedImage:[TGPresentation classicIOS6ResourceImage:@"ListCheck"] tintColor:presentation.pallete.collectionMenuAccentColor];
        _checkView.highlightedImage = [TGPresentation classicIOS6ResourceImage:@"ListCheck_Highlighted"];
        _label.highlightedTextColor = [UIColor whiteColor];
    }
    else
    {
        _checkView.image = presentation.images.collectionMenuCheckImage;
        _checkView.highlightedImage = nil;
        _label.highlightedTextColor = nil;
    }
    [self updateLabelColor];
}

- (void)updateLabelColor
{
    if (_isChecked && [TGPresentation classicTelegramStyle])
        _label.textColor = [TGPresentation classicTelegramArtworkStyle] ? UIColorRGB(0x516691) : self.presentation.pallete.collectionMenuAccentColor;
    else
        _label.textColor = self.presentation.pallete.collectionMenuTextColor;
}

- (void)setTitle:(NSString *)title
{
    _label.text = title;
    [self setNeedsLayout];
}

- (void)setIsChecked:(bool)isChecked
{
    _isChecked = isChecked;
    _checkView.hidden = !isChecked;
    [self updateLabelColor];
}

- (void)setDrawsFullSeparator:(bool)drawsFullSeparator
{
    _drawsFullSeparator = drawsFullSeparator;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
    self.separatorInset = drawsFullSeparator ? 0.0f : (_alignToRight ? 15.0f : 44.0f);
#endif
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    CGRect bounds = self.bounds;
    
    if (_drawsFullSeparator)
    {
        CGFloat separatorHeight = TGScreenPixel;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
        _topStripeView.frame = CGRectMake(self.separatorInset, 0.0f, self.frame.size.width - self.separatorInset, separatorHeight * 2.0f);
#endif
    }
    
    CGSize checkSize = _checkView.frame.size;
    CGFloat classicInset = TGCollectionItemDescriptionHorizontalInset();
    if ([TGPresentation classicTelegramStyle])
    {
        checkSize = _checkView.image.size;
        _label.frame = CGRectMake(15.0f + classicInset + self.safeAreaInset.left, CGFloor((bounds.size.height - 26) / 2), bounds.size.width - 44.0f - 16.0f - classicInset * 2.0f - self.safeAreaInset.left - self.safeAreaInset.right, 26);
        _checkView.frame = CGRectMake(bounds.size.width - 18.0f - checkSize.width - self.safeAreaInset.right, CGFloor((bounds.size.height - checkSize.height) / 2.0f), checkSize.width, checkSize.height);
    }
    else if (_alignToRight)
    {
        _label.frame = CGRectMake(15.0f + classicInset + self.safeAreaInset.left, CGFloor((bounds.size.height - 26) / 2), bounds.size.width - 44.0f - 16.0f - classicInset * 2.0f - self.safeAreaInset.left - self.safeAreaInset.right, 26);
        
        _checkView.frame = CGRectMake(bounds.size.width - 15.0f - classicInset - checkSize.width - self.safeAreaInset.right, 16.0f, checkSize.width, checkSize.height);
    }
    else
    {
        _label.frame = CGRectMake(44.0f + classicInset + self.safeAreaInset.left, CGFloor((bounds.size.height - 26) / 2), bounds.size.width - 44.0f - 16.0f - classicInset * 2.0f - self.safeAreaInset.left - self.safeAreaInset.right, 26);
        
        _checkView.frame = CGRectMake(15.0f + classicInset + self.safeAreaInset.left, 16.0f, checkSize.width, checkSize.height);
    }
}

@end
