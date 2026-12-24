#import "TGUserSubtitleCollectionItemView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"

#import "TGSimpleImageView.h"
#import "TGPresentation.h"

@interface TGUserSubtitleCollectionItemView () {
    TGLetteredAvatarView *_avatarView;
    UILabel *_titleLabel;
    UILabel *_subtitleLabel;
    UILabel *_commentLabel;
    TGSimpleImageView *_disclosureIndicator;
}

@end

@implementation TGUserSubtitleCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        _avatarView = [[TGLetteredAvatarView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 40.0f, 40.0f)];
        [_avatarView setSingleFontSize:18.0f doubleFontSize:18.0f useBoldFont:false];
        [self.contentView addSubview:_avatarView];
        
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGMediumSystemFontOfSize(16.0f);
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_titleLabel];
        
        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.backgroundColor = [UIColor clearColor];
        _subtitleLabel.font = TGSystemFontOfSize(13.0f);
        _subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_subtitleLabel];
        
        _commentLabel = [[UILabel alloc] init];
        _commentLabel.backgroundColor = [UIColor clearColor];
        _commentLabel.font = TGSystemFontOfSize(14.0f);
        _commentLabel.numberOfLines = 3;
        _commentLabel.lineBreakMode = NSLineBreakByWordWrapping;
        [self.contentView addSubview:_commentLabel];
        
        _disclosureIndicator = [[TGSimpleImageView alloc] init];
        [self.contentView addSubview:_disclosureIndicator];
        
        self.separatorInset = 69.0f;
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation {
    [super setPresentation:presentation];
    
    _titleLabel.textColor = presentation.pallete.collectionMenuTextColor;
    _subtitleLabel.textColor = presentation.pallete.collectionMenuVariantColor;
    _commentLabel.textColor = presentation.pallete.collectionMenuTextColor;
    _disclosureIndicator.image = [TGPresentation classicThemeStyle] ? [TGPresentation classicIOS6ResourceImage:@"MenuDisclosureIndicator"] : presentation.images.collectionMenuDisclosureIcon;
}

- (void)setUser:(TGUser *)user subtitle:(NSString *)subtitle comment:(NSString *)comment showsDisclosure:(bool)showsDisclosure {
    _titleLabel.text = user.displayName;
    _subtitleLabel.text = subtitle;
    _commentLabel.text = comment;
    _commentLabel.hidden = comment.length == 0;
    _disclosureIndicator.hidden = !showsDisclosure;
    
    UIImage *placeholder = [self.presentation.images avatarPlaceholderWithDiameter:40.0f];
    if (user.photoFullUrlSmall.length == 0)
        [_avatarView loadUserPlaceholderWithSize:CGSizeMake(40.0f, 40.0f) uid:user.uid firstName:user.firstName lastName:user.lastName placeholder:placeholder];
    else if (!TGStringCompare([_avatarView currentUrl], user.photoFullUrlSmall))
        [_avatarView loadImage:user.photoFullUrlSmall filter:@"circle:40x40" placeholder:placeholder];
    
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    
    CGRect bounds = self.bounds;
    CGFloat classicInset = [TGPresentation classicThemeStyle] ? 10.0f : 0.0f;
    CGFloat left = 15.0f + classicInset + self.safeAreaInset.left;
    _avatarView.frame = CGRectMake(left, 9.0f, 40.0f, 40.0f);
    
    CGFloat right = bounds.size.width - 15.0f - classicInset - self.safeAreaInset.right;
    if (!_disclosureIndicator.hidden) {
        CGSize disclosureSize = _disclosureIndicator.image.size;
        _disclosureIndicator.frame = CGRectMake(right - disclosureSize.width, CGFloor((58.0f - disclosureSize.height) / 2.0f), disclosureSize.width, disclosureSize.height);
        right = CGRectGetMinX(_disclosureIndicator.frame) - 8.0f;
    }
    
    CGFloat textLeft = left + 40.0f + 14.0f;
    CGFloat textWidth = right - textLeft;
    _titleLabel.frame = CGRectMake(textLeft, 9.0f, textWidth, 20.0f);
    _subtitleLabel.frame = CGRectMake(textLeft, 30.0f, textWidth, 17.0f);
    if (!_commentLabel.hidden) {
        CGSize commentSize = [_commentLabel sizeThatFits:CGSizeMake(textWidth, 60.0f)];
        _commentLabel.frame = CGRectMake(textLeft, 52.0f, textWidth, MIN(60.0f, CGCeil(commentSize.height)));
    }
}

@end
