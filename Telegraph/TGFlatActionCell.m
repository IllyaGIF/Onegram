#import "TGFlatActionCell.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGInterfaceAssets.h"

#import "TGPresentation.h"

@interface TGFlatActionCell ()
{
    CALayer *_separatorLayer;
    NSString *_phoneNumber;
    NSString *_postSearchTitle;
    UIImageView *_disclosureView;
    bool _telegramStyle;
    bool _telegramArtworkStyle;
}

@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIImageView *iconView;

@end

@implementation TGFlatActionCell

- (id)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier
{
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self)
    {
        UIView *selectedView = [[UIView alloc] init];
        selectedView.backgroundColor = TGSelectionColor();
        self.selectedBackgroundView = selectedView;
        
        CGFloat originX = TGIsPad() ? 74.0f : 66.0f;
        
        _titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(originX, 14 - TGRetinaPixel + (TGIsPad() ? 4.0f : 0.0f), self.contentView.frame.size.width - originX - 6, 20)];
        _titleLabel.contentMode = UIViewContentModeLeft;
        _titleLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        _titleLabel.font = TGSystemFontOfSize(17);
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.textColor = TGAccentColor();
        [self.contentView addSubview:_titleLabel];
        
        _iconView = [[UIImageView alloc] init];
        [self.contentView addSubview:_iconView];
        
        _separatorLayer = [[CALayer alloc] init];
        _separatorLayer.backgroundColor = TGSeparatorColor().CGColor;
        [self.contentView.layer addSublayer:_separatorLayer];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    
    self.backgroundColor = presentation.pallete.backgroundColor;

    _titleLabel.textColor = _presentation.pallete.accentColor;
    
    _separatorLayer.backgroundColor = presentation.pallete.separatorColor.CGColor;
    self.selectedBackgroundView.backgroundColor = presentation.pallete.selectionColor;
    [self updateTelegramAppearance];
}

- (void)updateTelegramAppearance
{
    bool telegramStyle = [TGPresentation classicTelegramStyle];
    if (_telegramStyle != telegramStyle)
    {
        _telegramStyle = telegramStyle;
        _titleLabel.font = telegramStyle ? [TGPresentation classicTelegramBoldFontOfSize:16.0f] : TGSystemFontOfSize(17.0f);
        if (!telegramStyle)
        {
            CGFloat originX = TGIsPad() ? 74.0f : 66.0f;
            _titleLabel.frame = CGRectMake(originX, 14.0f - TGRetinaPixel + (TGIsPad() ? 4.0f : 0.0f), self.contentView.frame.size.width - originX - 6.0f, 20.0f);
        }
        if (telegramStyle && _disclosureView == nil)
        {
            _disclosureView = [[UIImageView alloc] initWithImage:[TGPresentation classicIOS6ResourceImage:@"MenuDisclosureIndicator"]];
            [self.contentView addSubview:_disclosureView];
        }
        _disclosureView.hidden = !telegramStyle;
        [self setNeedsLayout];
    }
    
    bool artworkStyle = [TGPresentation classicTelegramArtworkStyle];
    if (_telegramArtworkStyle != artworkStyle)
    {
        _telegramArtworkStyle = artworkStyle;
        self.backgroundView = artworkStyle ? [[UIImageView alloc] initWithImage:[[TGPresentation classicIOS6ResourceImage:@"Cell88"] stretchableImageWithLeftCapWidth:0 topCapHeight:10]] : nil;
        self.selectedBackgroundView.layer.contents = artworkStyle ? (id)[TGPresentation classicIOS6ResourceImage:@"CellHighlighted88"].CGImage : nil;
        _separatorLayer.hidden = artworkStyle;
        _titleLabel.highlightedTextColor = artworkStyle ? [UIColor whiteColor] : nil;
        _disclosureView.highlightedImage = artworkStyle ? [TGPresentation classicIOS6ResourceImage:@"MenuDisclosureIndicator_Highlighted"] : nil;
    }
}

- (NSString *)telegramIconName
{
    switch (_mode)
    {
        case TGFlatActionCellModeInvite:
        case TGFlatActionCellModeAddPhoneNumber:
        case TGFlatActionCellModeShareApp:
            return @"ListIconInvite";
        case TGFlatActionCellModeCreateGroup:
        case TGFlatActionCellModeCreateGroupContacts:
        case TGFlatActionCellModeCreateChannelGroup:
            return @"ListIconFriends";
        case TGFlatActionCellModeCreateEncrypted:
            return @"ListIconEncrypted";
        default:
            return nil;
    }
}

- (void)updateTelegramIcon
{
    NSString *iconName = [self telegramIconName];
    if (iconName != nil)
    {
        _iconView.image = [TGPresentation classicIOS6ThemedImage:[TGPresentation classicIOS6ResourceImage:iconName] tintColor:_presentation.pallete.accentColor];
        _iconView.highlightedImage = !_telegramArtworkStyle ? nil : [TGPresentation classicIOS6ResourceImage:[iconName stringByAppendingString:@"_Highlighted"]];
    }
    _iconView.contentMode = iconName != nil ? UIViewContentModeScaleToFill : UIViewContentModeScaleAspectFit;
    _disclosureView.hidden = _mode != TGFlatActionCellModeInvite && _mode != TGFlatActionCellModeCreateGroupContacts;
    [self setNeedsLayout];
}

- (void)layoutTelegramStyle
{
    CGFloat verticalOffset = CGFloor((self.contentView.frame.size.height - 44.0f) / 2.0f);
    CGFloat contentWidth = self.contentView.frame.size.width;
    CGSize iconSize = _iconView.image.size;
    if ([self telegramIconName] == nil)
        _iconView.frame = CGRectMake(9.0f, 7.0f + verticalOffset, 30.0f, 30.0f);
    else if (_mode == TGFlatActionCellModeCreateEncrypted)
        _iconView.frame = CGRectMake(10.0f, 9.0f + verticalOffset, iconSize.width, iconSize.height);
    else
        _iconView.frame = CGRectMake([[self telegramIconName] isEqualToString:@"ListIconInvite"] ? 13.0f : 10.0f, 12.0f + verticalOffset, iconSize.width, iconSize.height);
    CGSize disclosureSize = _disclosureView.image.size;
    _disclosureView.frame = CGRectMake(contentWidth - disclosureSize.width - 12.0f, 14.0f + verticalOffset, disclosureSize.width, disclosureSize.height);
    _titleLabel.frame = CGRectMake(53.0f, 12.0f + verticalOffset, contentWidth - 53.0f - 30.0f, 20.0f);
    _separatorLayer.frame = CGRectMake(0.0f, self.frame.size.height - 1.0f, self.frame.size.width, 1.0f);
}

- (void)setMode:(TGFlatActionCellMode)mode
{
    _mode = mode;
    
    if (mode == TGFlatActionCellModeInvite)
        _titleLabel.text = TGLocalized(@"Contacts.InviteFriends");
    else if (mode == TGFlatActionCellModeCreateGroup || mode == TGFlatActionCellModeCreateGroupContacts)
        _titleLabel.text = TGLocalized(@"Compose.NewGroup");
    else if (mode == TGFlatActionCellModeCreateEncrypted)
        _titleLabel.text = TGLocalized(@"Compose.NewEncryptedChat");
    else if (mode == TGFlatActionCellModeCreateChannel)
        _titleLabel.text = TGLocalized(@"Compose.NewChannel");
    else if (mode == TGFlatActionCellModeCreateChannelGroup)
        _titleLabel.text = TGLocalized(@"Compose.NewChannelGroupButton");
    else if (mode == TGFlatActionCellModeAddPhoneNumber)
        _titleLabel.text = [NSString stringWithFormat:TGLocalized(@"Contacts.AddPhoneNumber"), _phoneNumber];
    else if (mode == TGFlatActionCellModeShareApp)
        _titleLabel.text = TGLocalized(@"Contacts.ShareTelegram");
    else if (mode == TGFlatActionCellModePostSearch)
        _titleLabel.text = _postSearchTitle;

    CGFloat verticalOffset = TGIsPad() ? 4.0f : 0.0f;
    CGFloat horizontalOffset = TGIsPad() ? 8.0f : 0.0f;
    
    if (mode == TGFlatActionCellModeInvite)
    {
        _iconView.image = self.presentation.images.contactsInviteIcon;
        [_iconView sizeToFit];
        
        CGRect iconFrame = _iconView.frame;
        iconFrame.origin = CGPointMake(14.0f + horizontalOffset, 5.0f + verticalOffset);
        _iconView.frame = iconFrame;
    }
    else if (mode == TGFlatActionCellModeCreateGroup || mode == TGFlatActionCellModeCreateGroupContacts || mode == TGFlatActionCellModeCreateChannelGroup)
    {
        _iconView.image = self.presentation.images.contactsNewGroupIcon;
        [_iconView sizeToFit];
        
        CGRect iconFrame = _iconView.frame;
        iconFrame.origin = CGPointMake(14 + horizontalOffset, 5 + verticalOffset);
        _iconView.frame = iconFrame;
    }
    else if (mode == TGFlatActionCellModeCreateEncrypted)
    {
        _iconView.image = self.presentation.images.contactsNewEncryptedIcon;
        [_iconView sizeToFit];
        
        CGRect iconFrame = _iconView.frame;
        iconFrame.origin = CGPointMake(14 + horizontalOffset - 1, 4 + verticalOffset);
        _iconView.frame = iconFrame;
    }
    else if (mode == TGFlatActionCellModeChannels || mode == TGFlatActionCellModeCreateChannel)
    {
        _iconView.image = self.presentation.images.contactsNewChannelIcon;
        [_iconView sizeToFit];
        
        CGRect iconFrame = _iconView.frame;
        iconFrame.origin = CGPointMake(14 + horizontalOffset, 1 + verticalOffset + 3);
        _iconView.frame = iconFrame;
    }
    else if (mode == TGFlatActionCellModeAddPhoneNumber)
    {
        _iconView.image = self.presentation.images.contactsInviteIcon;
        [_iconView sizeToFit];
        
        CGRect iconFrame = _iconView.frame;
        iconFrame.origin = CGPointMake(14.0f + horizontalOffset, 5.0f + verticalOffset);
        _iconView.frame = iconFrame;
    }
    else if (mode == TGFlatActionCellModeShareApp)
    {
        _iconView.image = self.presentation.images.contactsShareIcon;
        [_iconView sizeToFit];
        
        CGRect iconFrame = _iconView.frame;
        iconFrame.origin = CGPointMake(14.0f + horizontalOffset, 5.0f + verticalOffset);
        _iconView.frame = iconFrame;
    }
    else if (mode == TGFlatActionCellModePostSearch)
    {
        _iconView.image = TGTintedImage(self.presentation.images.chatTitleSearchIcon, self.presentation.pallete.accentColor);
        [_iconView sizeToFit];
        
        CGRect iconFrame = _iconView.frame;
        iconFrame.origin = CGPointMake(CGFloor((66.0f + horizontalOffset - iconFrame.size.width) / 2.0f), CGFloor((48.0f - iconFrame.size.height) / 2.0f));
        _iconView.frame = iconFrame;
    }
    
    _iconView.highlightedImage = nil;
    if (_telegramStyle)
        [self updateTelegramIcon];
}

- (void)setPhoneNumber:(NSString *)phoneNumber
{
    _phoneNumber = [TGPhoneUtils formatPhone:phoneNumber forceInternational:true];
    [self setMode:TGFlatActionCellModeAddPhoneNumber];
}

- (void)setPostSearchTitle:(NSString *)title
{
    _postSearchTitle = title;
    [self setMode:TGFlatActionCellModePostSearch];
}

- (void)setSelected:(BOOL)selected animated:(BOOL)animated
{
    [super setSelected:selected animated:animated];
    
    if (selected)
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
    [super setHighlighted:highlighted animated:animated];
    
    if (highlighted)
    {
        CGRect frame = self.selectedBackgroundView.frame;
        frame.origin.y = -1;
        frame.size.height = self.frame.size.height + 1;
        self.selectedBackgroundView.frame = frame;
        
        [self adjustOrdering];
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

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    CGFloat separatorHeight = TGScreenPixel;
    
    CGRect frame = self.selectedBackgroundView.frame;
    frame.origin.y = -1;
    frame.size.height = self.frame.size.height + 1;
    self.selectedBackgroundView.frame = frame;
    
    if (_telegramStyle)
    {
        [self layoutTelegramStyle];
        return;
    }
    
    CGFloat separatorOrigin = (TGIsPad() ? 74.0f : 65.0f);
    _separatorLayer.frame = CGRectMake(separatorOrigin, self.frame.size.height - separatorHeight, self.frame.size.width - separatorOrigin, separatorHeight);
}

@end
