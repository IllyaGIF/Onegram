#import "TGContactCell.h"
#import "TGOnegramContactStatus.h"
#import "TGOnegramSettings.h"
#import "TGTelegraph.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"
#import "../OnegramPlatform/OGPlatformInterfaceScale.h"
#import "../OnegramPlatform/OGPlatformText.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGRemoteImageView.h"
#import "TGDateLabel.h"

#import "TGInterfaceAssets.h"

#import "TGActionTableView.h"

#import "TGContactCellContents.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGCheckButtonView.h"

#import <QuartzCore/QuartzCore.h>

#import "TGPresentation.h"
#import "../OnegramUI/Core/OGContactListAppearance.h"

@interface TGContactCell ()
{
    CALayer *_separatorLayer;
    bool _telegramStyle;
    bool _telegramArtworkStyle;
}

@property (nonatomic, strong) TGLetteredAvatarView *avatarView;
@property (nonatomic, strong) TGDateLabel *subtitleLabel;

@property (nonatomic, strong) TGCheckButtonView *checkButton;

@property (nonatomic, strong) UIView *highlightedBackgroundView;

@property (nonatomic, strong) UITapGestureRecognizer *tapRecognizer;

@property (nonatomic, strong) TGContactCellContents *contactContentsView;

@end

@implementation TGContactCell

- (id)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier
{
    return [self initWithStyle:style reuseIdentifier:reuseIdentifier selectionControls:false editingControls:false];
}

- (id)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier selectionControls:(bool)selectionControls editingControls:(bool)__unused editingControls
{
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self)
    {
        self.contentView.superview.clipsToBounds = false;
        
        _separatorLayer = [[CALayer alloc] init];
        _separatorLayer.backgroundColor = TGSeparatorColor().CGColor;
        [self.contentView.layer addSublayer:_separatorLayer];
        
        self.backgroundView = nil;
        UIView *selectedView = [[UIView alloc] init];
        selectedView.backgroundColor = TGSelectionColor();
        self.selectedBackgroundView = selectedView;
        
        if (selectionControls)
        {
            UIView *tapAreaView = [[UIView alloc] initWithFrame:self.contentView.bounds];
            tapAreaView.userInteractionEnabled = true;
            tapAreaView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            [self.contentView addSubview:tapAreaView];
            
            _tapRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(viewTapped:)];
            _tapRecognizer.cancelsTouchesInView = false;
            [tapAreaView addGestureRecognizer:_tapRecognizer];
        }
        
        _avatarView = [[TGLetteredAvatarView alloc] initWithFrame:CGRectMake(5, 5, 40, 40)];
        [_avatarView setSingleFontSize:18.0f doubleFontSize:18.0f useBoldFont:false];
        _avatarView.fadeTransition = true;
        [self.contentView addSubview:_avatarView];
        
        _contactContentsView = [[TGContactCellContents alloc] initWithFrame:self.contentView.bounds];
        _contactContentsView.userInteractionEnabled = false;
        _contactContentsView.titleFont = TGSystemFontOfSize(16.0f);
        _contactContentsView.titleBoldFont = TGMediumSystemFontOfSize(16.0f);
        _contactContentsView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self.contentView addSubview:_contactContentsView];

        _boldMode = 2;
        
        CGFloat subtitleFontSize = [TGPresentation brandedIOS6Style] ? 11.0f : (TGIsPad() ? 14.0f : 13.0f);
        CGFloat amWidth = TGIsPad() ? 23.0f : 22.0f;
        
        _subtitleLabel = [[TGDateLabel alloc] initWithFrame:CGRectZero];
        _subtitleLabel.contentMode = UIViewContentModeLeft;
        _subtitleLabel.dateFont = TGSystemFontOfSize(subtitleFontSize);
        _subtitleLabel.dateTextFont = _subtitleLabel.dateFont;
        _subtitleLabel.dateLabelFont = TGSystemFontOfSize(subtitleFontSize);
        _subtitleLabel.amWidth = amWidth;
        _subtitleLabel.pmWidth = amWidth;
        _subtitleLabel.dstOffset = 0.0f;
        _subtitleLabel.textColor = UIColorRGB(0x888888);
        _subtitleLabel.backgroundColor = [UIColor clearColor];
        
        _contactContentsView.dateLabel = _subtitleLabel;
        
        if (selectionControls)
        {
            _checkButton = [[TGCheckButtonView alloc] initWithStyle:TGCheckButtonStyleDefault];
            [_checkButton addTarget:self action:@selector(checkButtonPressed) forControlEvents:UIControlEventTouchUpInside];
            [self.contentView addSubview:_checkButton];
        }
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    
    self.backgroundColor = _contactListAppearance.rowBackgroundColor ?: presentation.pallete.backgroundColor;
    _contactContentsView.titleColor = _contactListAppearance.rowTitleColor;
    
    _contactContentsView.presentation = presentation;
    _subtitleLabel.textColor = _subtitleActive ? _presentation.pallete.accentColor : _presentation.pallete.secondaryTextColor;
    
    UIColor *brandedSeparatorColor = [TGPresentation brandedIOS6Style] ? [TGPresentation brandedIOS6ContactListAppearance].separatorColor : nil;
    _separatorLayer.backgroundColor = (brandedSeparatorColor ?: presentation.pallete.separatorColor).CGColor;
    self.selectedBackgroundView.backgroundColor = presentation.pallete.selectionColor;
    [self updateTelegramAppearance];
}

- (void)updateTelegramAppearance
{
    bool telegramStyle = [TGPresentation classicTelegramStyle];
    if (_telegramStyle != telegramStyle)
    {
        _telegramStyle = telegramStyle;
        CGFloat subtitleFontSize = telegramStyle ? 13.0f + TGRetinaPixel : (TGIsPad() ? 14.0f : 13.0f);
        CGFloat meridiemWidth = telegramStyle ? 19.0f : (TGIsPad() ? 23.0f : 22.0f);
        _contactContentsView.titleFont = TGSystemFontOfSize(telegramStyle ? 19.0f : 16.0f);
        _contactContentsView.titleBoldFont = telegramStyle ? TGBoldSystemFontOfSize(19.0f) : TGMediumSystemFontOfSize(16.0f);
        _subtitleLabel.dateFont = TGSystemFontOfSize(subtitleFontSize);
        _subtitleLabel.dateTextFont = _subtitleLabel.dateFont;
        _subtitleLabel.dateLabelFont = telegramStyle ? TGSystemFontOfSize(11.0f) : _subtitleLabel.dateFont;
        _subtitleLabel.amWidth = meridiemWidth;
        _subtitleLabel.pmWidth = meridiemWidth;
        _subtitleLabel.dstOffset = telegramStyle ? 3.0f : 0.0f;
        [self setNeedsLayout];
    }
    
    bool artworkStyle = [TGPresentation classicTelegramArtworkStyle];
    if (_telegramArtworkStyle != artworkStyle)
    {
        _telegramArtworkStyle = artworkStyle;
        self.backgroundView = artworkStyle ? [[UIImageView alloc] initWithImage:[[TGPresentation classicIOS6ResourceImage:@"Cell102"] stretchableImageWithLeftCapWidth:0 topCapHeight:10]] : nil;
        self.selectedBackgroundView.layer.contents = artworkStyle ? (id)[TGPresentation classicIOS6ResourceImage:@"CellHighlighted102"].CGImage : nil;
        _separatorLayer.hidden = artworkStyle || _separatorHidden;
    }
}

- (void)updateTelegramHighlight
{
    bool highlighted = _telegramArtworkStyle && self.selectionStyle != UITableViewCellSelectionStyleNone && (self.highlighted || self.selected);
    if (_contactContentsView.highlighted != highlighted)
        _contactContentsView.highlighted = highlighted;
}

- (void)setContactListAppearance:(OGContactListAppearance *)contactListAppearance
{
    _contactListAppearance = contactListAppearance;
    self.backgroundColor = contactListAppearance.rowBackgroundColor ?: _presentation.pallete.backgroundColor;
    _contactContentsView.titleColor = contactListAppearance.rowTitleColor;
    _contactContentsView.titleRightInset = contactListAppearance.rowTitleRightInset;
    [_contactContentsView setNeedsDisplay];
    [self setNeedsLayout];
}

- (void)setSeparatorHidden:(bool)separatorHidden
{
    _separatorHidden = separatorHidden;
    _separatorLayer.hidden = separatorHidden || _telegramArtworkStyle;
}

- (void)setSubtitleText:(NSString *)subtitleText
{
    _subtitleAttributedText = nil;
    _subtitleText = subtitleText;
}

- (void)setSubtitleAttributedText:(NSAttributedString *)subtitleAttributedText
{
    _subtitleAttributedText = subtitleAttributedText;
    _subtitleText = nil;
}

- (void)viewTapped:(UITapGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateEnded)
    {
        [self checkButtonPressed];
    }
}

- (void)checkButtonPressed
{
    [_actionHandle requestAction:@"/contactlist/toggleItem" options:[NSDictionary dictionaryWithObjectsAndKeys:[NSNumber numberWithLongLong:_itemId], @"itemId", [NSNumber numberWithBool:_contactSelected], @"selected", self, @"cell", nil]];
}

- (void)actionButtonPressed
{
    [_actionHandle requestAction:@"contactCellAction" options:[NSDictionary dictionaryWithObjectsAndKeys:[NSNumber numberWithLongLong:_itemId], @"itemId", nil]];
}

- (void)setBoldMode:(int)index
{
    if (_boldMode != index)
        _boldMode = index;
}

- (void)setIsDisabled:(bool)isDisabled
{
    if (_isDisabled != isDisabled)
    {
        _isDisabled = isDisabled;
        
        _subtitleLabel.isDisabled = isDisabled;
        
        [self setSelectionStyle:isDisabled ? UITableViewCellSelectionStyleNone : UITableViewCellSelectionStyleBlue];
        _contactContentsView.isDisabled = isDisabled;
        [_contactContentsView setNeedsDisplay];
    }
}

- (void)resetView:(bool)animateState
{
    _contactContentsView.mutualContact = _user != nil && _user.uid != TGTelegraphInstance.clientUserId && [TGOnegramSettings boolForKey:TGOnegramSettingContactsMutualBadge] && [TGOnegramContactStatusStore statusForUserId:_user.uid] == TGOnegramContactStatusMutual;

    NSString *displayFirstName = _titleTextFirst;
    NSString *displayLastName = _titleTextSecond;
    if (TGIsKorean())
    {
        displayFirstName = _titleTextSecond;
        displayLastName = _titleTextFirst;
    }
    
    if (displayLastName.length == 0)
    {
        _contactContentsView.titleBoldMode = 1;
        _contactContentsView.titleFirst = displayFirstName;
        _contactContentsView.titleSecond = nil;
    }
    else
    {
        _contactContentsView.titleBoldMode = _boldMode;
        _contactContentsView.titleFirst = displayFirstName;
        _contactContentsView.titleSecond = displayLastName;
    }
    if (_subtitleAttributedText != nil)
    {
        _subtitleLabel.attributedText = _subtitleAttributedText;
        [_subtitleLabel measureTextSize];
        
        if ([TGPresentation brandedIOS6Style])
        {
            _subtitleLabel.dateText = nil;
        }
        
        _subtitleLabel.hidden = _subtitleAttributedText.length == 0;
    }
    else
    {
        _subtitleLabel.dateText = _subtitleText;
        [_subtitleLabel measureTextSize];
        
        if ([TGPresentation brandedIOS6Style])
        {
            _subtitleLabel.dateText = nil;
        }
        
        _subtitleLabel.hidden = _subtitleText == nil || _subtitleText.length == 0;
    }
    
    bool brandedIOS6Style = [TGPresentation brandedIOS6Style];
    _avatarView.hidden = _hideAvatar;

    CGFloat diameter = OGInterfaceMetric(brandedIOS6Style ? 34.0f : (TGIsPad() ? 45.0f : 40.0f));
    UIImage *placeholder = [self.presentation.images avatarPlaceholderWithDiameter:diameter];
    NSString *filter = [NSString stringWithFormat:brandedIOS6Style ? @"scale:%dx%d" : @"circle:%dx%d", (int)diameter, (int)diameter];
    if (_avatarUrl.length != 0)
    {
        _avatarView.fadeTransitionDuration = animateState ? 0.14 : 0.3;
        if (![_avatarUrl isEqualToString:_avatarView.currentUrl])
        {
            if (animateState)
            {
                UIImage *currentImage = [_avatarView currentImage];
                [_avatarView loadImage:_avatarUrl filter:filter placeholder:(currentImage != nil ? currentImage : placeholder) forceFade:true];
            }
            else
                [_avatarView loadImage:_avatarUrl filter:filter placeholder:placeholder];
        }
    }
    else
    {
        [_avatarView loadUserPlaceholderWithSize:CGSizeMake(diameter, diameter) uid:_hideAvatar ? 0 : _itemId firstName:_user.firstName lastName:_user.lastName placeholder:placeholder];
    }

    if (brandedIOS6Style)
    {
        _avatarView.clipsToBounds = false;
        _avatarView.layer.cornerRadius = 8.0f;
        OGPlatformApplyViewShadow(_avatarView, [UIColor blackColor], 0.18f, 2.0f, CGSizeMake(0.0f, 1.0f));
    }
    
    if (_checkButton != nil)
        [self updateFlags:_contactSelected];
    
    if (!_subtitleLabel.hidden)
    {
        _subtitleLabel.textColor = _subtitleActive ? _presentation.pallete.accentColor : _presentation.pallete.secondaryTextColor;
        [_contactContentsView setNeedsDisplay];
    }
    
    [self setNeedsLayout];
    [_contactContentsView setNeedsDisplay];
}

- (void)updateFlags:(bool)contactSelected
{
    [self updateFlags:contactSelected force:false];
}

- (void)updateFlags:(bool)contactSelected force:(bool)force
{
    [self updateFlags:contactSelected animated:true force:force];
}

- (void)updateFlags:(bool)contactSelected animated:(bool)animated force:(bool)force
{
    if (_contactSelected != contactSelected || force)
    {
        _contactSelected = contactSelected;
        [_checkButton setSelected:_contactSelected animated:animated];
    }
}

- (void)setSelectionEnabled:(bool)selectionEnabled animated:(bool)animated
{
    if (_selectionEnabled != selectionEnabled)
    {
        _selectionEnabled = selectionEnabled;
        
        if (_selectionEnabled)
        {
            _checkButton.hidden = false;
            
            [_checkButton setSelected:_contactSelected animated:false];
            
            if (animated)
            {
                [UIView animateWithDuration:0.3 animations:^
                {
                    _checkButton.alpha = 1.0f;
                    [self layoutSubviews];
                }];
            }
            else
            {
                _checkButton.alpha = 1.0f;
                [self layoutSubviews];
            }
        }
        else if (_checkButton != nil)
        {
            if (animated)
            {
                [UIView animateWithDuration:0.3 animations:^
                {
                    _checkButton.alpha = 0.0f;
                    [self layoutSubviews];
                } completion:^(BOOL finished)
                {
                    if (finished)
                    {
                        _checkButton.hidden = true;
                    }
                }];
            }
            else
            {
                _checkButton.alpha = 0.0f;
                _checkButton.hidden = true;
                [self layoutSubviews];
            }
        }
        
        if (animated)
            [self layoutSubviews];
        else
            [self setNeedsLayout];
    }
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    if ([TGPresentation brandedIOS6Style])
    {
        CGFloat brandedSeparatorHeight = [TGPresentation brandedIOS6ContactListAppearance].separatorHeight;
        CGFloat separatorHeight = brandedSeparatorHeight > FLT_EPSILON ? brandedSeparatorHeight : TGScreenPixel;
        CGFloat avatarLeft = _selectionEnabled ? 44.0f : 8.0f;
        CGFloat avatarSize = OGInterfaceMetric(34.0f);
        bool compactListStyle = _hideAvatar && _subtitleLabel.hidden;
        _separatorLayer.frame = CGRectMake(0.0f, self.frame.size.height - separatorHeight, self.frame.size.width, separatorHeight);
        _contactContentsView.titleFont = compactListStyle && _contactListAppearance != nil ? _contactListAppearance.rowTitleFont : TGSystemFontOfSize(compactListStyle ? 20.0f : 16.0f);
        _contactContentsView.titleBoldFont = compactListStyle && _contactListAppearance != nil ? _contactListAppearance.rowTitleBoldFont : TGBoldSystemFontOfSize(compactListStyle ? 20.0f : 16.0f);
        _subtitleLabel.dateFont = TGSystemFontOfSize(11.0f);
        _subtitleLabel.dateTextFont = _subtitleLabel.dateFont;
        _subtitleLabel.dateLabelFont = _subtitleLabel.dateFont;
        _avatarView.hidden = _hideAvatar;
        _avatarView.frame = CGRectMake(avatarLeft, OGInterfaceMetric(5.0f), avatarSize, avatarSize);
        _avatarView.clipsToBounds = false;
        _avatarView.layer.cornerRadius = 8.0f;
        CGSize viewSize = self.contentView.frame.size;
        CGFloat textLeft = _hideAvatar ? (_selectionEnabled ? 42.0f : (compactListStyle ? 10.0f : 16.0f)) : (CGRectGetMaxX(_avatarView.frame) + 10.0f);
        CGFloat titleY = OGInterfaceMetric(_subtitleLabel.hidden ? 10.0f : 5.0f);
        _contactContentsView.titleOffset = CGPointMake(textLeft, titleY);
        if (!_subtitleLabel.hidden)
        {
            [_subtitleLabel measureTextSize];
            _subtitleLabel.frame = CGRectMake(textLeft, OGInterfaceMetric(23.0f), MAX(0.0f, viewSize.width - textLeft - 8.0f), OGInterfaceMetric(13.0f));
        }
        if (_checkButton != nil)
            _checkButton.frame = CGRectMake(_selectionEnabled ? 6.0f : (-12.0f - _checkButton.frame.size.width), CGFloor((self.frame.size.height - 32.0f) / 2.0f), 32.0f, 32.0f);
        return;
    }
    
    if (_telegramStyle)
    {
        [self layoutTelegramStyle];
        return;
    }
    
    CGFloat separatorHeight = TGScreenPixel;
    CGFloat separatorInset = _selectionEnabled ? 98 : (TGIsPad() ? 74.0f : 65.0f);
    if (TGIsPad() && _selectionEnabled)
        separatorInset += 21.0f;
    _separatorLayer.frame = CGRectMake(separatorInset, self.frame.size.height - separatorHeight, self.frame.size.width - separatorInset, separatorHeight);
    
    CGRect frame = self.selectedBackgroundView.frame;
    frame.origin.y = -1;
    frame.size.height = self.frame.size.height + 1;
    self.selectedBackgroundView.frame = frame;
    
    CGSize viewSize = self.contentView.frame.size;
    
    int leftPadding = _selectionEnabled ? (TGIsPad() ? 45.0f : 34.0f) : 0;
    if (self.editing)
        leftPadding += 2;
    
    int avatarWidth = 5 + (int)OGInterfaceMetric(40.0f);
    if (TGIsPad())
        avatarWidth += (int)OGInterfaceMetric(8.0f);
    
    CGSize titleSizeGeneric = CGSizeMake(viewSize.width - avatarWidth - 9 - 5 - leftPadding, OGPlatformFontLineHeight(_contactContentsView.titleFont));
    
    CGSize subtitleSize = CGSizeMake(viewSize.width - avatarWidth - 9 - 5 - leftPadding, OGPlatformFontLineHeight(_subtitleLabel.font));
    
    CGFloat avatarSide = OGInterfaceMetric(TGIsPad() ? 45.0f : 40.0f);
    CGRect avatarFrame = CGRectMake(leftPadding + (TGIsPad() ? 19 : 14), CGFloor((viewSize.height - avatarSide) / 2.0f), avatarSide, avatarSide);
    
    if (!CGRectEqualToRect(_avatarView.frame, avatarFrame))
    {
        _avatarView.frame = avatarFrame;
    }
    
    if (_checkButton != nil)
    {
        _checkButton.frame = CGRectMake(_selectionEnabled ? (7 + (TGIsPad() ? 14.0f : 0.0f)) : (-12 - _checkButton.frame.size.width), CGFloor((self.frame.size.height - 32) / 2.0f), 32, 32);
    }
    
    int titleLabelsY = 0;
    
    if (_subtitleLabel.hidden)
    {
        titleLabelsY = (int)((int)((viewSize.height - titleSizeGeneric.height) / 2) - (_hideAvatar ? 0 : 1));
        if (TGIsPad())
            titleLabelsY += 1;
    }
    else
    {
        titleLabelsY = (int)((viewSize.height - titleSizeGeneric.height - subtitleSize.height - 1) / 2);
        if (TGIsPad())
            titleLabelsY += 1;
        
        [_subtitleLabel measureTextSize];
        
        if ([TGPresentation brandedIOS6Style])
        {
            _subtitleLabel.dateText = nil;
        }
        _subtitleLabel.frame = CGRectMake(avatarWidth + 21 + leftPadding, titleLabelsY + titleSizeGeneric.height + 1.0f + (TGIsPad() ? 1.0f : TGRetinaPixel), subtitleSize.width, subtitleSize.height);
    }
    
    _contactContentsView.titleOffset = CGPointMake(avatarWidth + 21 + leftPadding, titleLabelsY);

}

- (void)layoutTelegramStyle
{
    CGSize viewSize = self.contentView.frame.size;
    CGRect selectedFrame = self.selectedBackgroundView.frame;
    selectedFrame.origin.y = -1.0f;
    selectedFrame.size.height = self.frame.size.height + 1.0f;
    self.selectedBackgroundView.frame = selectedFrame;
    _separatorLayer.frame = CGRectMake(0.0f, self.frame.size.height - 1.0f, self.frame.size.width, 1.0f);
    
    CGFloat leftPadding = _selectionEnabled ? (_hideAvatar ? 34.0f : 40.0f) : 0.0f;
    if (self.editing)
        leftPadding += 2.0f;
    CGFloat avatarSide = OGInterfaceMetric(40.0f);
    CGFloat textLeft = leftPadding + 9.0f + (_hideAvatar ? 0.0f : 5.0f + avatarSide);
    CGFloat textWidth = MAX(0.0f, viewSize.width - textLeft - 5.0f);
    CGFloat titleHeight = OGPlatformFontLineHeight(_contactContentsView.titleFont);
    CGFloat subtitleHeight = OGPlatformFontLineHeight(_subtitleLabel.font);
    
    _avatarView.frame = CGRectMake(leftPadding + 5.0f, CGFloor((viewSize.height - avatarSide) / 2.0f), avatarSide, avatarSide);
    CGSize checkSize = _checkButton.frame.size;
    _checkButton.frame = CGRectMake(_selectionEnabled ? 6.0f : (-7.0f - checkSize.width), CGFloor((viewSize.height - checkSize.height) / 2.0f), checkSize.width, checkSize.height);
    
    CGFloat titleTop = CGFloor((viewSize.height - titleHeight) / 2.0f) - (_hideAvatar ? 0.0f : 1.0f);
    if (!_subtitleLabel.hidden)
    {
        titleTop = CGFloor((viewSize.height - titleHeight - subtitleHeight - 1.0f) / 2.0f);
        [_subtitleLabel measureTextSize];
        _subtitleLabel.frame = CGRectMake(textLeft + 1.0f, titleTop + CGFloor(titleHeight) + TGRetinaPixel, textWidth, subtitleHeight);
    }
    _contactContentsView.titleOffset = CGPointMake(textLeft, titleTop);
}

- (void)setSelected:(BOOL)selected animated:(BOOL)animated
{
    bool wasSelected = self.selected;
    [super setSelected:selected animated:animated];
    [self updateTelegramHighlight];
    
    if (selected || wasSelected)
    {
        CGRect frame = self.selectedBackgroundView.frame;
        frame.origin.y = -1;
        frame.size.height = self.frame.size.height + 1;
        self.selectedBackgroundView.frame = frame;
        
        [self adjustOrdering];
    }
}

- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated
{
    bool wasHighlighted = self.highlighted;
    [super setHighlighted:highlighted animated:animated];
    [self updateTelegramHighlight];
    
    if (highlighted || wasHighlighted)
    {
        CGRect frame = self.selectedBackgroundView.frame;
        frame.origin.y = -1;
        frame.size.height = self.frame.size.height + 1;
        self.selectedBackgroundView.frame = frame;
        
        [self adjustOrdering];
    }
    
    if (_selectionEnabled)
    {
        if (highlighted)
        {
            if (_highlightedBackgroundView == nil)
            {
                _highlightedBackgroundView = [[UIView alloc] initWithFrame:CGRectMake(0, -1, self.frame.size.width, self.contentView.frame.size.height + 1)];
                _highlightedBackgroundView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
                TGPresentationPallete *pallete = _presentation.pallete ?: TGPresentation.current.pallete;
                _highlightedBackgroundView.backgroundColor = pallete.selectionColor;
                
                UIView *topStripe = [[UIView alloc] initWithFrame:CGRectMake(0, 0, _highlightedBackgroundView.frame.size.width, 1)];
                topStripe.backgroundColor = pallete.separatorColor;
                [_highlightedBackgroundView addSubview:topStripe];
                
                UIView *bottomStripe = [[UIView alloc] initWithFrame:CGRectMake(0, _highlightedBackgroundView.frame.size.height - 1, _highlightedBackgroundView.frame.size.width, 1)];
                bottomStripe.backgroundColor = pallete.separatorColor;
                [_highlightedBackgroundView addSubview:bottomStripe];
                
            }
            
            _highlightedBackgroundView.hidden = false;
        }
        else
        {
            if (_highlightedBackgroundView != nil)
                _highlightedBackgroundView.hidden = true;
        }
    }
}

- (void)adjustOrdering
{
    if ([self.superview isKindOfClass:[UITableView class]])
    {
        Class UITableViewCellClass = [UITableViewCell class];
        Class UISearchBarClass = [UISearchBar class];
        int maxCellIndex = 0;
        int index = -1;
        int selfIndex = 0;
        for (UIView *view in self.superview.subviews)
        {
            index++;
            if ([view isKindOfClass:UITableViewCellClass] || [view isKindOfClass:UISearchBarClass])
            {
                maxCellIndex = index;
                
                if (view == self)
                    selfIndex = index;
            }
        }
        
        if (selfIndex < maxCellIndex)
        {
            [self.superview insertSubview:self atIndex:maxCellIndex];
        }
    }
}

@end
