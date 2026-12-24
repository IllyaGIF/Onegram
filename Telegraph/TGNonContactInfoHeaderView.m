#import "TGNonContactInfoHeaderView.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"

#import "TGNonContactInfo.h"
#import "TGBotVerification.h"
#import "TGPresentation.h"
#import "TGPresentationAssets.h"
#import "TGRichMessageInlineImageStore.h"

static const CGFloat TGNonContactInfoTopMargin = 14.0f;
static const CGFloat TGNonContactInfoBottomMargin = 6.0f;
static const CGFloat TGNonContactInfoSideMargin = 10.0f;
static const CGFloat TGNonContactInfoHorizontalInset = 16.0f;
static const CGFloat TGNonContactInfoTopInset = 17.0f;
static const CGFloat TGNonContactInfoBottomInset = 20.0f;
static const CGFloat TGNonContactInfoSubtitleSpacing = 3.0f;
static const CGFloat TGNonContactInfoTableSpacing = 15.0f;
static const CGFloat TGNonContactInfoRowSpacing = 6.0f;
static const CGFloat TGNonContactInfoDisclaimerSpacing = 9.0f;
static const CGFloat TGNonContactInfoColumnSpacing = 10.0f;
static const CGFloat TGNonContactInfoFlagSize = 16.0f;
static const CGFloat TGNonContactInfoFlagSpacing = 4.0f;
static const CGFloat TGNonContactInfoIconSpacing = 5.0f;
static const CGFloat TGNonContactInfoVerificationIconSize = 16.0f;
static const CGFloat TGNonContactInfoAvatarSize = 18.0f;
static const CGFloat TGNonContactInfoAvatarSpacing = 9.0f;
static const CGFloat TGNonContactInfoAvatarBorder = 1.0f;
static const CGFloat TGNonContactInfoAvatarOffset = 4.0f;
static const CGFloat TGNonContactInfoArrowReserve = 10.0f;

@interface TGNonContactInfoHeaderView ()
{
    TGNonContactInfo *_info;
    
    UIButton *_cardButton;
    UIImageView *_backgroundView;
    UILabel *_nameLabel;
    UILabel *_subtitleLabel;
    
    UILabel *_countryTitleLabel;
    UILabel *_countryLabel;
    UIImageView *_flagView;
    
    UILabel *_registrationTitleLabel;
    UILabel *_registrationLabel;
    
    UILabel *_groupsTitleLabel;
    UILabel *_groupsLabel;
    UIView *_groupAvatarsView;
    UIImageView *_groupsArrowView;
    UIButton *_groupsButton;
    
    UIImageView *_disclaimerIconView;
    UILabel *_disclaimerLabel;
    id<SDisposable> _verificationIconDisposable;
}

@end

@implementation TGNonContactInfoHeaderView

- (instancetype)initWithInfo:(TGNonContactInfo *)info presentation:(TGPresentation *)presentation
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _info = info;
        _presentation = presentation;
        
        UIFont *titleFont = TGSystemFontOfSize(13.0f);
        UIFont *valueFont = TGSemiboldSystemFontOfSize(13.0f);
        
        _backgroundView = [[UIImageView alloc] init];
        [self addSubview:_backgroundView];
        
        _cardButton = [[UIButton alloc] init];
        _cardButton.exclusiveTouch = true;
        _cardButton.accessibilityLabel = info.name;
        [_cardButton addTarget:self action:@selector(cardButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_cardButton];
        
        _nameLabel = [self addLabelWithText:info.name font:TGSemiboldSystemFontOfSize(15.0f) numberOfLines:3];
        _subtitleLabel = [self addLabelWithText:TGLocalized(@"Chat.NonContactUser.Subtitle") font:titleFont numberOfLines:0];
        
        NSString *countryName = [info phoneCountryName];
        if (countryName.length != 0)
        {
            _countryTitleLabel = [self addLabelWithText:TGLocalized(@"Chat.NonContactUser.PhoneNumber") font:titleFont numberOfLines:1];
            _countryLabel = [self addLabelWithText:countryName font:valueFont numberOfLines:1];
            UIImage *flagImage = TGEmojiImageOfSize([info phoneCountryFlag], TGNonContactInfoFlagSize);
            if (flagImage != nil)
            {
                _flagView = [[UIImageView alloc] initWithImage:flagImage];
                [self addSubview:_flagView];
            }
        }
        
        NSString *registrationDate = [info registrationDateText];
        if (registrationDate.length != 0)
        {
            _registrationTitleLabel = [self addLabelWithText:TGLocalized(@"Chat.NonContactUser.Registration") font:titleFont numberOfLines:1];
            _registrationLabel = [self addLabelWithText:registrationDate font:valueFont numberOfLines:1];
        }
        
        if (info.groupsInCommonCount > 0)
        {
            _groupsTitleLabel = [self addLabelWithText:TGLocalized(@"Chat.NonContactUser.Groups") font:titleFont numberOfLines:1];
            _groupsLabel = [self addLabelWithText:[effectiveLocalization() getPluralized:@"Chat.NonContactUser.GroupsCount" count:info.groupsInCommonCount] font:valueFont numberOfLines:1];
            
            _groupAvatarsView = [[UIView alloc] init];
            _groupAvatarsView.userInteractionEnabled = false;
            [self addSubview:_groupAvatarsView];
            [self addGroupAvatars];
            
            _groupsArrowView = [[UIImageView alloc] init];
            [self addSubview:_groupsArrowView];
            
            _groupsButton = [[UIButton alloc] init];
            _groupsButton.exclusiveTouch = true;
            _groupsButton.accessibilityLabel = _groupsLabel.text;
            [_groupsButton addTarget:self action:@selector(groupsButtonPressed) forControlEvents:UIControlEventTouchUpInside];
            [_groupsButton addTarget:self action:@selector(groupsButtonHighlighted) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
            [_groupsButton addTarget:self action:@selector(groupsButtonUnhighlighted) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
            [self addSubview:_groupsButton];
        }
        
        _disclaimerIconView = [[UIImageView alloc] init];
        [self addSubview:_disclaimerIconView];
        NSString *disclaimer = info.verification != nil ? info.verification.text : TGLocalized(@"Chat.NonContactUser.Disclaimer");
        _disclaimerLabel = [self addLabelWithText:disclaimer font:titleFont numberOfLines:0];
        
        [self applyPresentation];
        [self loadVerificationIcon];
        [self layoutContent];
    }
    return self;
}

- (void)dealloc
{
    [_verificationIconDisposable dispose];
}

- (UILabel *)addLabelWithText:(NSString *)text font:(UIFont *)font numberOfLines:(NSInteger)numberOfLines
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.font = font;
    label.text = text;
    label.numberOfLines = numberOfLines;
    label.textAlignment = NSTextAlignmentCenter;
    label.lineBreakMode = numberOfLines == 1 ? NSLineBreakByTruncatingTail : NSLineBreakByWordWrapping;
    [self addSubview:label];
    return label;
}

- (void)addGroupAvatars
{
    CGSize size = CGSizeMake(TGNonContactInfoAvatarSize, TGNonContactInfoAvatarSize);
    NSString *filter = [[NSString alloc] initWithFormat:@"circle:%dx%d", (int)size.width, (int)size.height];
    UIImage *placeholder = [_presentation.images avatarPlaceholderWithDiameter:size.width];
    
    for (NSUInteger index = 0; index < _info.groupsInCommon.count; index++)
    {
        TGConversation *group = _info.groupsInCommon[index];
        TGLetteredAvatarView *avatarView = [[TGLetteredAvatarView alloc] initWithFrame:CGRectMake(index * TGNonContactInfoAvatarSpacing, 0.0f, size.width, size.height)];
        [avatarView setSingleFontSize:9.0f doubleFontSize:9.0f useBoldFont:false];
        if (group.chatPhotoSmall.length != 0)
            [avatarView loadImage:group.chatPhotoFullSmall filter:filter placeholder:placeholder];
        else
            [avatarView loadGroupPlaceholderWithSize:size conversationId:group.conversationId title:group.chatTitle placeholder:placeholder];
        
        if (index != 0)
        {
            CGRect previousAvatarFrame = CGRectMake(-TGNonContactInfoAvatarSpacing, 0.0f, size.width, size.height);
            UIBezierPath *visiblePath = [UIBezierPath bezierPathWithRect:avatarView.bounds];
            [visiblePath appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectInset(previousAvatarFrame, -TGNonContactInfoAvatarBorder, -TGNonContactInfoAvatarBorder)]];
            CAShapeLayer *maskLayer = [[CAShapeLayer alloc] init];
            maskLayer.frame = avatarView.bounds;
            maskLayer.fillRule = kCAFillRuleEvenOdd;
            maskLayer.path = visiblePath.CGPath;
            avatarView.layer.mask = maskLayer;
        }
        [_groupAvatarsView addSubview:avatarView];
    }
}

- (void)loadVerificationIcon
{
    int64_t iconId = _info.verification.iconId;
    if (iconId == 0)
        return;
    
    UIImage *cachedImage = [TGRichMessageInlineImageStore imageForKey:[TGRichMessageInlineImageStore customEmojiKey:iconId]];
    if (cachedImage != nil)
    {
        _disclaimerIconView.image = cachedImage;
        return;
    }
    
    __weak TGNonContactInfoHeaderView *weakSelf = self;
    _verificationIconDisposable = [[[TGRichMessageInlineImageStore customEmojiImageSignal:iconId] deliverOn:[SQueue mainQueue]] startWithNext:^(UIImage *image)
    {
        __strong TGNonContactInfoHeaderView *strongSelf = weakSelf;
        if (strongSelf != nil && [image isKindOfClass:[UIImage class]])
            strongSelf->_disclaimerIconView.image = image;
    }];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    if (_presentation != presentation)
    {
        _presentation = presentation;
        [self applyPresentation];
    }
}

- (void)applyPresentation
{
    UIColor *primaryColor = _presentation.pallete.chatSystemTextColor;
    UIColor *secondaryColor = [primaryColor colorWithAlphaComponent:_presentation.pallete.isDark ? 0.7f : 0.8f];
    
    _backgroundView.image = _presentation.images.chatPlaceholderBackground;
    
    _nameLabel.textColor = primaryColor;
    _countryLabel.textColor = primaryColor;
    _registrationLabel.textColor = primaryColor;
    _groupsLabel.textColor = primaryColor;
    
    _subtitleLabel.textColor = secondaryColor;
    _countryTitleLabel.textColor = secondaryColor;
    _registrationTitleLabel.textColor = secondaryColor;
    _groupsTitleLabel.textColor = secondaryColor;
    _disclaimerLabel.textColor = secondaryColor;
    
    if (_groupsArrowView != nil)
        _groupsArrowView.image = [TGPresentationAssets chatNonContactGroupsArrowIcon:primaryColor];
    if (_info.verification == nil)
        _disclaimerIconView.image = [TGPresentationAssets chatNonContactWarningIcon:secondaryColor];
}

- (CGSize)sizeOfLabel:(UILabel *)label maximumWidth:(CGFloat)maximumWidth
{
    if (label == nil)
        return CGSizeZero;
    CGSize size = [label sizeThatFits:CGSizeMake(maximumWidth, CGFLOAT_MAX)];
    return CGSizeMake(MIN(maximumWidth, CGCeil(size.width)), CGCeil(size.height));
}

- (CGFloat)groupAvatarsWidth
{
    return TGNonContactInfoAvatarSize + MIN(2, MAX(0, _info.groupsInCommonCount - 1)) * TGNonContactInfoAvatarSpacing;
}

- (void)layoutContent
{
    CGSize screenSize = [TGViewController screenSizeForInterfaceOrientation:UIInterfaceOrientationPortrait];
    CGFloat availableWidth = MIN(screenSize.width, screenSize.height) - (TGNonContactInfoSideMargin + TGNonContactInfoHorizontalInset) * 2.0f;
    CGFloat maximumColumnWidth = CGFloor(availableWidth * 0.7f);
    
    CGSize countryTitleSize = [self sizeOfLabel:_countryTitleLabel maximumWidth:maximumColumnWidth];
    CGSize registrationTitleSize = [self sizeOfLabel:_registrationTitleLabel maximumWidth:maximumColumnWidth];
    CGSize groupsTitleSize = [self sizeOfLabel:_groupsTitleLabel maximumWidth:maximumColumnWidth];
    CGFloat titleColumnWidth = MAX(countryTitleSize.width, MAX(registrationTitleSize.width, groupsTitleSize.width));
    
    CGFloat maximumValueWidth = MIN(maximumColumnWidth, availableWidth - titleColumnWidth - TGNonContactInfoColumnSpacing);
    CGFloat flagWidth = _flagView != nil ? _flagView.image.size.width + TGNonContactInfoFlagSpacing : 0.0f;
    CGFloat groupsAccessoryWidth = _groupsLabel != nil ? TGNonContactInfoAvatarOffset + [self groupAvatarsWidth] + TGNonContactInfoArrowReserve : 0.0f;
    CGSize countrySize = [self sizeOfLabel:_countryLabel maximumWidth:maximumValueWidth - flagWidth];
    CGSize registrationSize = [self sizeOfLabel:_registrationLabel maximumWidth:maximumValueWidth];
    CGSize groupsSize = [self sizeOfLabel:_groupsLabel maximumWidth:maximumValueWidth - groupsAccessoryWidth];
    CGFloat valueColumnWidth = MAX(flagWidth + countrySize.width, MAX(registrationSize.width, groupsSize.width + groupsAccessoryWidth));
    
    CGFloat contentWidth = titleColumnWidth + TGNonContactInfoColumnSpacing + valueColumnWidth;
    CGFloat cardWidth = contentWidth + TGNonContactInfoHorizontalInset * 2.0f;
    CGFloat titleMaxX = TGNonContactInfoHorizontalInset + titleColumnWidth;
    CGFloat valueMinX = titleMaxX + TGNonContactInfoColumnSpacing;
    CGFloat currentY = TGNonContactInfoTopMargin + TGNonContactInfoTopInset;
    
    CGSize nameSize = [self sizeOfLabel:_nameLabel maximumWidth:contentWidth];
    _nameLabel.frame = CGRectMake(CGFloor((cardWidth - nameSize.width) / 2.0f), currentY, nameSize.width, nameSize.height);
    currentY += nameSize.height + TGNonContactInfoSubtitleSpacing;
    
    CGSize subtitleSize = [self sizeOfLabel:_subtitleLabel maximumWidth:contentWidth];
    _subtitleLabel.frame = CGRectMake(CGFloor((cardWidth - subtitleSize.width) / 2.0f), currentY, subtitleSize.width, subtitleSize.height);
    currentY += subtitleSize.height + TGNonContactInfoTableSpacing;
    
    if (_countryLabel != nil)
    {
        _countryTitleLabel.frame = CGRectMake(titleMaxX - countryTitleSize.width, currentY, countryTitleSize.width, countryTitleSize.height);
        _countryLabel.frame = CGRectMake(valueMinX + flagWidth, currentY, countrySize.width, countrySize.height);
        CGSize flagSize = _flagView.image.size;
        _flagView.frame = CGRectMake(valueMinX, currentY + CGFloor((countrySize.height - flagSize.height) / 2.0f), flagSize.width, flagSize.height);
        currentY += countrySize.height + TGNonContactInfoRowSpacing;
    }
    
    if (_registrationLabel != nil)
    {
        _registrationTitleLabel.frame = CGRectMake(titleMaxX - registrationTitleSize.width, currentY, registrationTitleSize.width, registrationTitleSize.height);
        _registrationLabel.frame = CGRectMake(valueMinX, currentY, registrationSize.width, registrationSize.height);
        currentY += registrationSize.height + TGNonContactInfoRowSpacing;
    }
    
    if (_groupsLabel != nil)
    {
        _groupsTitleLabel.frame = CGRectMake(titleMaxX - groupsTitleSize.width, currentY, groupsTitleSize.width, groupsTitleSize.height);
        _groupsLabel.frame = CGRectMake(valueMinX, currentY, groupsSize.width, groupsSize.height);
        _groupAvatarsView.frame = CGRectMake(CGRectGetMaxX(_groupsLabel.frame) + TGNonContactInfoAvatarOffset, currentY + CGFloor((groupsSize.height - TGNonContactInfoAvatarSize) / 2.0f), [self groupAvatarsWidth], TGNonContactInfoAvatarSize);
        CGSize arrowSize = _groupsArrowView.image.size;
        _groupsArrowView.frame = CGRectMake(CGRectGetMaxX(_groupAvatarsView.frame) + TGNonContactInfoAvatarOffset, currentY + CGFloor((groupsSize.height - arrowSize.height) / 2.0f), arrowSize.width, arrowSize.height);
        _groupsButton.frame = CGRectMake(valueMinX, currentY - TGNonContactInfoRowSpacing, groupsSize.width + groupsAccessoryWidth, groupsSize.height + TGNonContactInfoRowSpacing * 2.0f);
        currentY += groupsSize.height + TGNonContactInfoRowSpacing;
    }
    
    currentY += TGNonContactInfoDisclaimerSpacing;
    CGSize iconSize = _info.verification == nil ? _disclaimerIconView.image.size : CGSizeMake(TGNonContactInfoVerificationIconSize, TGNonContactInfoVerificationIconSize);
    CGFloat iconWidth = iconSize.width + TGNonContactInfoIconSpacing;
    CGSize disclaimerSize = [self sizeOfLabel:_disclaimerLabel maximumWidth:contentWidth - iconWidth];
    CGFloat disclaimerX = CGFloor((cardWidth - iconWidth - disclaimerSize.width) / 2.0f);
    CGFloat disclaimerLineHeight = CGCeil(_disclaimerLabel.font.ascender - _disclaimerLabel.font.descender);
    _disclaimerIconView.frame = CGRectMake(disclaimerX, currentY + CGFloor((disclaimerLineHeight - iconSize.height) / 2.0f), iconSize.width, iconSize.height);
    _disclaimerLabel.frame = CGRectMake(disclaimerX + iconWidth, currentY, disclaimerSize.width, disclaimerSize.height);
    currentY += disclaimerSize.height + TGNonContactInfoBottomInset;
    
    CGRect cardFrame = CGRectMake(0.0f, TGNonContactInfoTopMargin, cardWidth, currentY - TGNonContactInfoTopMargin);
    _backgroundView.frame = cardFrame;
    _cardButton.frame = cardFrame;
    self.frame = CGRectMake(0.0f, 0.0f, cardWidth, currentY + TGNonContactInfoBottomMargin);
}

- (void)setGroupsAlpha:(CGFloat)alpha
{
    _groupsLabel.alpha = alpha;
    _groupAvatarsView.alpha = alpha;
    _groupsArrowView.alpha = alpha;
}

- (void)groupsButtonHighlighted
{
    [self setGroupsAlpha:0.4f];
}

- (void)groupsButtonUnhighlighted
{
    [UIView animateWithDuration:0.2 animations:^
    {
        [self setGroupsAlpha:1.0f];
    }];
}

- (void)groupsButtonPressed
{
    if (_groupsPressed)
        _groupsPressed();
}

- (void)cardButtonPressed
{
    if (_pressed)
        _pressed();
}

@end
