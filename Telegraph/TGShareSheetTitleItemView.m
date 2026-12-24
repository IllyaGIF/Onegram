#import "TGShareSheetTitleItemView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "TGPresentation.h"

@interface TGShareSheetTitleItemView () {
    UILabel *_titleLabel;
}

@end

@implementation TGShareSheetTitleItemView

- (instancetype)initWithTitle:(NSString *)title {
    self = [super init];
    if (self != nil) {
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = nil;
        _titleLabel.opaque = false;
        _titleLabel.textColor = TGPresentation.current.pallete.menuSecondaryTextColor;
        _titleLabel.font = TGSystemFontOfSize(13.0f);
        _titleLabel.text = title;
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        [self addSubview:_titleLabel];
    }
    return self;
}

- (CGFloat)preferredHeightForMaximumHeight:(CGFloat)__unused maximumHeight {
    return 40.0f;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    _titleLabel.frame = self.bounds;
}

@end
