#import "TGGroupInfoUserCollectionItemView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"

#import "TGDialogListCellEditingControls.h"

#import "TGCollectionMenuView.h"

#import "TGPresentation.h"
#import "TGFlatControls.h"
#import "../OnegramPlatform/OGPlatformInterfaceScale.h"
#import "../OnegramPlatform/OGPlatformText.h"

static CGFloat TGMemberAvatarDiameter(void)
{
    return floor(OGInterfaceMetric(40.0f));
}

@interface TGGroupInfoUserCollectionItemViewContent : UIView

@property (nonatomic, strong) TGPresentation *presentation;
@property (nonatomic, strong) NSString *firstName;
@property (nonatomic, strong) NSString *lastName;
@property (nonatomic, strong) NSString *status;
@property (nonatomic, strong) NSString *label;
@property (nonatomic) bool editing;
@property (nonatomic) bool statusIsActive;
@property (nonatomic) bool isSecretChat;

@end

@implementation TGGroupInfoUserCollectionItemViewContent

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.contentMode = UIViewContentModeLeft;
        self.opaque = false;
    }
    return self;
}

- (void)drawRect:(CGRect)__unused rect
{
    UIFont *regularNameFont = TGSystemFontOfSize(17.0f);
    UIFont *boldNameFont = TGMediumSystemFontOfSize(17.0f);
    UIFont *statusFont = TGSystemFontOfSize(13.0f);
    CGColorRef nameColor = self.presentation.pallete.collectionMenuTextColor.CGColor;
    CGColorRef secretNameColor = self.presentation.pallete.dialogEncryptedColor.CGColor;
    CGColorRef activeStatusColor = self.presentation.pallete.collectionMenuAccentColor.CGColor;
    CGColorRef regularStatusColor = self.presentation.pallete.collectionMenuVariantColor.CGColor;
    NSString *firstName = _firstName;
    NSString *lastName = _lastName;
    if (TGIsKorean() && lastName.length > 0)
    {
        lastName = _firstName;
        firstName = _lastName;
    }
    
    CGRect bounds = self.bounds;
    CGFloat availableWidth = MAX(0.0f, bounds.size.width - 21.0f);
    CGFloat nameHeight = ceil(MAX(OGPlatformFontLineHeight(regularNameFont), OGPlatformFontLineHeight(boldNameFont)));
    CGFloat statusHeight = _status.length == 0 ? 0 : ceil(OGPlatformFontLineHeight(statusFont));
    CGFloat gap = statusHeight > 0 ? MIN(OGInterfaceMetric(2), MAX(0.0f, bounds.size.height - nameHeight - statusHeight)) : 0;
    CGFloat nameY = MAX(0.0f, floor((bounds.size.height - nameHeight - statusHeight - gap) / 2));
    CGContextRef context = UIGraphicsGetCurrentContext();
    
    CGSize firstNameSize = [firstName sizeWithFont:regularNameFont];
    CGSize lastNameSize = [lastName sizeWithFont:boldNameFont];
    CGFloat nameSpacing = firstName.length && lastName.length ? OGInterfaceMetric(4) : 0;
    
    CGSize labelSize = [_label sizeWithFont:statusFont];
    
    if (!self.editing) {
        if (_label.length != 0) {
            CGContextSetFillColorWithColor(context, regularStatusColor);
            [_label drawAtPoint:CGPointMake(availableWidth - labelSize.width + 6.0f, floor((bounds.size.height - labelSize.height) / 2)) withFont:statusFont];
        }
    }

    availableWidth = MAX(0.0f, availableWidth - (self.editing ? 0 : labelSize.width));

    firstNameSize.width = MIN(firstNameSize.width, MAX(0.0f, availableWidth - MIN(lastNameSize.width, OGInterfaceMetric(30))));
    lastNameSize.width = MIN(lastNameSize.width, MAX(0.0f, availableWidth - nameSpacing - firstNameSize.width));
    
    CGContextSetFillColorWithColor(context, _isSecretChat ? secretNameColor : nameColor);
    [firstName drawInRect:CGRectMake(1.0f, nameY, firstNameSize.width, nameHeight) withFont:regularNameFont lineBreakMode:NSLineBreakByTruncatingTail];
    [lastName drawInRect:CGRectMake(1.0f + firstNameSize.width + nameSpacing, nameY, lastNameSize.width, nameHeight) withFont:boldNameFont lineBreakMode:NSLineBreakByTruncatingTail];
    
    CGSize statusSize = [_status sizeWithFont:statusFont];
    CGContextSetFillColorWithColor(context, _statusIsActive ? activeStatusColor : regularStatusColor);
    [_status drawInRect:CGRectMake(1.0f, nameY + nameHeight + gap, MIN(statusSize.width, availableWidth), statusHeight) withFont:statusFont lineBreakMode:NSLineBreakByTruncatingTail];
}

@end

@interface TGGroupInfoUserCollectionItemView ()
{
    int64_t _uidForPlaceholderCalculation;
    TGLetteredAvatarView *_avatarView;
    TGGroupInfoUserCollectionItemViewContent *_content;
    UIControl<TGSwitchControl> *_switchView;
    UIImageView *_checkView;
    
    UIView *_disabledOverlayView;
    bool _requiresFullSeparator;
    
    TGDialogListCellEditingControls *_wrapView;
}

@end

@implementation TGGroupInfoUserCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _wrapView = [[TGDialogListCellEditingControls alloc] init];
        
        _wrapView.clipsToBounds = true;
        [_wrapView setLabelOnly:true];
        [_wrapView setOffsetLabels:true];
        [self.contentView addSubview:_wrapView];
        
        _avatarView = [[TGLetteredAvatarView alloc] init];
        [_avatarView setSingleFontSize:18.0f doubleFontSize:18.0f useBoldFont:true];
        _avatarView.fadeTransition = true;
        [_wrapView addSubview:_avatarView];
        
        _content = [[TGGroupInfoUserCollectionItemViewContent alloc] init];
        
        [self.editingContentView removeFromSuperview];
        
        [_wrapView addSubview:_content];
        [_wrapView addSubview:self.editingContentView];
        
        self.disableControls = true;
        __weak TGGroupInfoUserCollectionItemView *weakSelf = self;
        self.customOpenControls = ^{
            __strong TGGroupInfoUserCollectionItemView *strongSelf = weakSelf;
            if (strongSelf != nil) {
                [strongSelf->_wrapView setExpanded:true animated:true];
            }
        };
        
        _wrapView.requestDelete = ^{
            __strong TGGroupInfoUserCollectionItemView *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf->_requestDelete) {
                [strongSelf setShowsEditingOptions:false animated:true];
                strongSelf->_requestDelete();
            }
        };
        
        _wrapView.requestPromote = ^{
            __strong TGGroupInfoUserCollectionItemView *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf->_requestPromote) {
                [strongSelf setShowsEditingOptions:false animated:true];
                strongSelf->_requestPromote();
            }
        };
        
        _wrapView.requestRestrict = ^{
            __strong TGGroupInfoUserCollectionItemView *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf->_requestRestrict) {
                [strongSelf setShowsEditingOptions:false animated:true];
                strongSelf->_requestRestrict();
            }
        };
        
        _wrapView.expandedUpdated = ^(bool value) {
            __strong TGGroupInfoUserCollectionItemView *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf->_requestRestrict) {
                [[strongSelf _collectionMenuView] _setEditingCell:strongSelf editing:value];
            }
        };
    }
    return self;
}

- (void)prepareForReuse
{
    [_wrapView setExpanded:false animated:false];
    
    [super prepareForReuse];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    
    _content.presentation = presentation;
    [_content setNeedsDisplay];
    
    _checkView.image = presentation.images.collectionMenuCheckImage;
    
    _wrapView.presentation = presentation;
}

- (void)setFirstName:(NSString *)firstName lastName:(NSString *)lastName uidForPlaceholderCalculation:(int64_t)uidForPlaceholderCalculation canPromote:(bool)canPromote canRestrict:(bool)canRestrict canBan:(bool)canBan canDelete:(bool)canDelete
{
    if (firstName.length != 0)
    {
        _content.firstName = firstName;
        _content.lastName = lastName;
    }
    else
    {
        _content.firstName = lastName;
        _content.lastName = nil;
    }
    
    _uidForPlaceholderCalculation = uidForPlaceholderCalculation;
    
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    if (canPromote) {
        [actions addObject:@(TGDialogListCellEditingControlsPromote)];
    }
    if (canRestrict) {
        [actions addObject:@(TGDialogListCellEditingControlsRestrict)];
    }
    if (canBan) {
        [actions addObject:@(TGDialogListCellEditingControlsBan)];
    }
    if (canDelete) {
        [actions addObject:@(TGDialogListCellEditingControlsDelete)];
    }
    [_wrapView setSmallLabels:actions.count > 1];
    [_wrapView setLeftButtonTypes:@[] rightButtonTypes:actions];
    
    [_content setNeedsDisplay];
}

- (void)setStatus:(NSString *)status active:(bool)active
{
    if (!TGStringCompare(_content.status, status) || _content.statusIsActive != active)
    {
        _content.status = status;
        _content.statusIsActive = active;
        [_content setNeedsDisplay];
    }
}

- (void)setAvatarUri:(NSString *)avatarUri
{
    CGFloat diameter = TGMemberAvatarDiameter();
    UIImage *placeholder = [self.presentation.images avatarPlaceholderWithDiameter:diameter];
    
    if (avatarUri.length == 0)
        [_avatarView loadUserPlaceholderWithSize:CGSizeMake(diameter, diameter) uid:_uidForPlaceholderCalculation firstName:_content.firstName lastName:_content.lastName placeholder:placeholder];
    else if (!TGStringCompare([_avatarView currentUrl], avatarUri))
        [_avatarView loadImage:avatarUri filter:[NSString stringWithFormat:@"circle:%.0fx%.0f", diameter, diameter] placeholder:placeholder];
}

- (void)setIsSecretChat:(bool)isSecretChat
{
    if (_content.isSecretChat != isSecretChat)
    {
        _content.isSecretChat = isSecretChat;
        [_content setNeedsDisplay];
    }
}

- (void)setCustomLabel:(NSString *)customLabel {
    if (!TGStringCompare(customLabel, _content.label)) {
        _content.label = customLabel;
        [_content setNeedsDisplay];
    }
}

- (void)setDisplaySwitch:(bool)displaySwitch {
    if (displaySwitch && _switchView == nil) {
        _switchView = TGSwitchControlCreate();
        [_switchView addTarget:self action:@selector(switchValueChanged) forControlEvents:UIControlEventValueChanged];
    }
    
    if (displaySwitch) {
        if (_switchView.superview == nil) {
            [self addSubview:_switchView];
            [self setNeedsLayout];
        }
    } else {
        if (_switchView.superview != nil) {
            [_switchView removeFromSuperview];
        }
    }
}

- (void)switchValueChanged {
    id<TGGroupInfoUserCollectionItemViewDelegate> delegate = _delegate;
    if ([delegate respondsToSelector:@selector(switchValueChanged:)]) {
        [delegate switchValueChanged:_switchView.on];
    }
}

- (void)setEnableSwitch:(bool)enableSwitch animated:(bool)animated {
    _switchView.userInteractionEnabled = enableSwitch;
    if (animated) {
         [UIView animateWithDuration:0.3 animations:^{
            _switchView.alpha = enableSwitch ? 1.0f : 0.4f;
         }];
    } else {
        _switchView.alpha = enableSwitch ? 1.0f : 0.4f;
    }
}

- (void)setSwitchIsOn:(bool)switchIsOn animated:(bool)animated {
    if (switchIsOn != _switchView.isOn) {
        [_switchView setOn:switchIsOn animated:animated];
    }
}

- (void)setDisplayCheck:(bool)displayCheck {
    if (displayCheck && _checkView == nil) {
        _checkView = [[UIImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 14.0f, 11.0f)];
        _checkView.image = self.presentation.images.collectionMenuCheckImage;
    }
    if (displayCheck) {
        if (_checkView.superview == nil) {
            [self addSubview:_checkView];
            [self setNeedsLayout];
        }
    } else {
        if (_checkView.superview != nil) {
            [_checkView removeFromSuperview];
        }
    }
}

- (void)setCheckIsOn:(bool)checkIsOn {
    _checkView.hidden = !checkIsOn;
}

- (void)setRequiresFullSeparator:(bool)requiresFullSeparator {
    _requiresFullSeparator = requiresFullSeparator;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
    self.separatorInset = requiresFullSeparator ? 0.0f : 65.0f;
#endif
}

- (void)setDisabled:(bool)disabled animated:(bool)animated
{
    if (disabled)
    {
        if (_disabledOverlayView == nil)
        {
            _disabledOverlayView = [[UIView alloc] init];
            _disabledOverlayView.backgroundColor = [(self.presentation.pallete.collectionMenuCellBackgroundColor ?: TGPresentation.current.pallete.collectionMenuCellBackgroundColor) colorWithAlphaComponent:0.7f];
            _disabledOverlayView.alpha = 0.0f;
            _disabledOverlayView.userInteractionEnabled = false;
            [self addSubview:_disabledOverlayView];
            [self setNeedsLayout];
        }
        
        if (animated)
        {
            [UIView animateWithDuration:0.3 animations:^
            {
                _disabledOverlayView.alpha = 1.0f;
            }];
        }
        else
            _disabledOverlayView.alpha = 1.0f;
    }
    else if (_disabledOverlayView != nil)
    {
        if (animated)
        {
            UIView *view = _disabledOverlayView;
            _disabledOverlayView = nil;
            
            [UIView animateWithDuration:0.3 animations:^
            {
                view.alpha = 0.0f;
            } completion:^(__unused BOOL finished)
            {
                [view removeFromSuperview];
            }];
        }
        else
        {
            [_disabledOverlayView removeFromSuperview];
            _disabledOverlayView = nil;
        }
    }
}

- (void)layoutSubviews
{
    CGFloat contentOffset = self.contentView.frame.origin.x;
    [_wrapView setExpandable:contentOffset <= FLT_EPSILON];
    
    CGSize size = self.bounds.size;
    
    _wrapView.frame = CGRectMake(contentOffset, 0.0f, size.width, size.height);
    
    CGFloat leftInset = 0.0f;
    
    if (self.showsDeleteIndicator) {
        leftInset = 38.0f;
    }
    
    if (self.showsDeleteIndicator != _content.editing) {
        _content.editing = self.showsDeleteIndicator;
        [_content setNeedsDisplay];
    }
    
    CGFloat diameter = TGMemberAvatarDiameter();
    CGFloat textX = leftInset + 14.0f + diameter + OGInterfaceMetric(11);
    if (_requiresFullSeparator) {
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
        self.separatorInset = 0.0f;
#endif
    } else {
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
        self.separatorInset = textX;
#endif
    }
    
    CGFloat rightInset = 0.0f;
    if (_switchView != nil && _switchView.superview != nil) {
        rightInset = _switchView.frame.size.width + 20.0f;
        
        CGSize switchSize = _switchView.bounds.size;
        _switchView.frame = CGRectMake(self.bounds.size.width - switchSize.width - 15.0f - self.safeAreaInset.right, floor((self.bounds.size.height - switchSize.height) / 2), switchSize.width, switchSize.height);
    }
    
    if (_checkView != nil && _checkView.superview != nil) {
        rightInset = _checkView.frame.size.width + 22.0f;
        
        CGSize checkSize = _checkView.frame.size;
        _checkView.frame = CGRectMake(self.bounds.size.width - 15.0f - checkSize.width - self.safeAreaInset.right, floor((self.bounds.size.height - checkSize.height) / 2), checkSize.width, checkSize.height);
    }
    
    [super layoutSubviews];
    
    CGRect bounds = self.bounds;
    
    if (_disabledOverlayView != nil)
        [_disabledOverlayView setFrame:CGRectInset(bounds, 0.0f, 1.0f)];
    
    _avatarView.frame = CGRectMake(leftInset + 14.0f + self.safeAreaInset.left, floor((bounds.size.height - diameter) / 2), diameter, diameter);

    textX += self.safeAreaInset.left;
    CGRect contentFrame = CGRectMake(textX, 0, MAX(0.0f, bounds.size.width - textX - rightInset - self.safeAreaInset.right), bounds.size.height);
    if (!CGSizeEqualToSize(_content.frame.size, contentFrame.size))
        [_content setNeedsDisplay];
    _content.frame = contentFrame;
}

#pragma mark -

- (void)deleteAction
{
    
    id<TGGroupInfoUserCollectionItemViewDelegate> delegate = _delegate;
    if ([delegate respondsToSelector:@selector(groupInfoUserItemViewRequestedDeleteAction:)])
        [delegate groupInfoUserItemViewRequestedDeleteAction:self];
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *indicator = [(TGEditableCollectionItemView *)self hitTestDeleteIndicator:point];
    if (indicator != nil) {
        return indicator;
    }
    return [super hitTest:point withEvent:event];
}

- (void)setShowsEditingOptions:(bool)showsEditingOptions animated:(bool)animated {
    [super setShowsEditingOptions:showsEditingOptions animated:animated];
    
    [_wrapView setExpanded:showsEditingOptions animated:animated];
}

@end
