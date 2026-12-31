#import "TGModernConversationAvatarButton.h"
#import "../OnegramPlatform/OGPlatformMaterial.h"
#import "../OnegramPlatform/OGPlatformUIKit.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"

#import "TGAppDelegate.h"

#import "TGMaterialDesign.h"
#import "TGPresentation.h"
#import "TGOnegramSettings.h"
#import "../OnegramUI/Core/OGConversationAppearance.h"

static const CGFloat TGModernConversationAvatarDefaultSize = 37.0f;
static const CGFloat TGModernConversationAvatarDefaultRightInset = 3.0f;
static const CGFloat TGModernConversationAvatarDefaultTopInset = 4.0f;

@interface TGModernConversationAvatarButton ()
{
    UIInterfaceOrientation _orientation;
    
    NSString *_avatarUrl;
    TGLetteredAvatarView *_avatarView;
    UIImageView *_iconView;
    UIImageView *_brandedOverlayView;
    UIEdgeInsets _brandedOverlayOutsets;
    
    int64_t _avatarConversationId;
    NSString *_avatarTitle;
    NSString *_avatarFirstName;
    NSString *_avatarLastName;
    UIImage *_avatarIcon;
    
    NSMutableArray *_avatarViews;
    NSArray *_avatarConversationIds;
    NSArray *_avatarTitles;
    NSArray *_avatarUrls;
    
    CGFloat _horizontalOffset;
    CGFloat _verticalOffset;
}

@end

@implementation TGModernConversationAvatarButton

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self)
    {
        _avatarView = [[TGLetteredAvatarView alloc] init];
        [_avatarView setSingleFontSize:18.0f doubleFontSize:18.0f useBoldFont:true];
        [self addSubview:_avatarView];
        
        if (iosMajorVersion() < 7) {
            _horizontalOffset = -11.0f;
        } else if (OGPlatformNavigationBarUsesConstraints()) {
            _horizontalOffset = 23.0f;
            _verticalOffset = 14.0f + 2.0f + TGScreenPixel;
            
            if (TGAppDelegateInstance.rootController.isRTL)
                _horizontalOffset = 6.0f;
        }
        
        _iconView = [[UIImageView alloc] init];
        [_avatarView addSubview:_iconView];
        
        if ([TGPresentation brandedIOS6Style])
        {
            _avatarView.layer.cornerRadius = [TGPresentation brandedIOS6ConversationAppearance].avatarCornerRadius;
            _brandedOverlayView = [[UIImageView alloc] init];
            _brandedOverlayView.userInteractionEnabled = false;
            [self addSubview:_brandedOverlayView];
        }
        else
            [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onegramSettingsChanged:) name:TGOnegramSettingsDidChangeNotification object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self name:TGOnegramSettingsDidChangeNotification object:nil];
}

- (void)onegramSettingsChanged:(NSNotification *)notification
{
    if ([notification.userInfo[TGOnegramSettingsChangedKey] isEqual:TGOnegramSettingAppearanceRoundChatAvatar])
        [self updateAvatarShape];
    else
        [self setNeedsLayout];
}

- (void)updateAvatarShape
{
    if (_avatarView == nil || [TGPresentation brandedIOS6Style])
        return;
    bool round = [TGOnegramSettings boolForKey:TGOnegramSettingAppearanceRoundChatAvatar];
    _avatarView.layer.cornerRadius = round ? _avatarView.bounds.size.width / 2.0f : 0.0f;
    _avatarView.clipsToBounds = round;
}

- (UIEdgeInsets)alignmentRectInsets
{
    if (!OGPlatformNavigationBarUsesConstraints())
        return OGPlatformSuperclassViewAlignmentRectInsets(self, [TGModernConversationAvatarButton class]);
    
    return UIEdgeInsetsMake(0.0f, -8.0f, 0.0f, 8.0f);
}

- (bool)translatesAutoresizingMaskIntoConstraints
{
    if (OGPlatformNavigationBarUsesConstraints() && !_inlineLayout)
        return false;
    
    return OGPlatformSuperclassViewTranslatesAutoresizingMaskIntoConstraints(self, [TGModernConversationAvatarButton class]);
}

- (CGSize)intrinsicContentSize
{
    return CGSizeMake(37.0f, 37.0f);
}

- (CGFloat)avatarSide
{
    if ([TGPresentation brandedIOS6Style])
        return [TGPresentation brandedIOS6ConversationAppearance].avatarSize;
    return TGModernConversationAvatarDefaultSize;
}

- (void)setInlineLayout:(bool)inlineLayout
{
    if (_inlineLayout == inlineLayout)
        return;
    _inlineLayout = inlineLayout;
    _brandedOverlayView.hidden = inlineLayout;
    [self setNeedsLayout];
}

- (void)layoutInline
{
    CGSize size = self.bounds.size;
    CGFloat side = MIN(size.width, size.height);
    CGPoint origin = CGPointMake(CGFloor((size.width - side) / 2.0f), CGFloor((size.height - side) / 2.0f));
    _avatarView.frame = CGRectMake(origin.x, origin.y, side, side);
    [self updateAvatarShape];
    if ([TGPresentation materialStyle])
    {
        OGPlatformApplyScallopedMask(_avatarView.layer);
        OGPlatformSetScallopedMaskRotating(_avatarView.layer, [TGMaterialDesign rotatesAvatars]);
    }
    CGFloat cell = CGFloor((side - 1.0f - TGScreenPixel) / 2.0f);
    NSInteger index = 0;
    for (TGLetteredAvatarView *avatarView in _avatarViews)
    {
        if (index > 3)
            break;
        avatarView.frame = CGRectMake(origin.x + (index % 2) * (cell + 1.0f + TGScreenPixel), origin.y + (index / 2) * (cell + 1.0f + TGScreenPixel), cell, cell);
        index++;
    }
    CGSize iconSize = _iconView.image.size;
    CGFloat scaling = side / TGModernConversationAvatarDefaultSize;
    iconSize.width = CGFloor(iconSize.width * scaling);
    iconSize.height = CGFloor(iconSize.height * scaling);
    _iconView.frame = (CGRect){{CGFloor((side - iconSize.width) / 2.0f), CGFloor((side - iconSize.height) / 2.0f + scaling)}, iconSize};
}

- (void)setPreview:(bool)preview
{
    _preview = preview;
    if (OGPlatformNavigationBarUsesConstraints() && preview)
    {
        _horizontalOffset -= 18.0f;
        _verticalOffset += 2.0f;
        
        if (TGAppDelegateInstance.rootController.isRTL)
            _horizontalOffset = -15;
        
        [self setNeedsLayout];
    }
}

- (void)setOrientation:(UIInterfaceOrientation)orientation
{
    if (_orientation != orientation)
    {
        _orientation = orientation;
        
        [self setNeedsLayout];
        [_avatarView setTitleNeedsDisplay];
    }
}

- (void)setAvatarConversationId:(int64_t)avatarConversationId
{
    _avatarConversationId = avatarConversationId;
}

- (void)setAvatarConversationIds:(NSArray *)avatarConversationIds
{
    bool needsLayout = _avatarConversationIds.count == 0;
    _avatarConversationIds = avatarConversationIds;
    
    if (needsLayout)
        [self setNeedsLayout];
}

- (void)setAvatarTitle:(NSString *)avatarTitle
{
    _avatarTitle = avatarTitle;
    [_avatarView setTitle:avatarTitle];
}

- (void)setAvatarTitles:(NSArray *)avatarTitles
{
    _avatarTitles = avatarTitles;
    
    NSInteger i = 0;
    for (NSString *title in avatarTitles)
    {
        if (i == 4)
            break;
        
        TGLetteredAvatarView *avatarView = [self dequeueAvatarViewForIndex:i];
        [avatarView setTitle:title];
        
        i++;
    }
}

- (void)setAvatarIcon:(UIImage *)avatarIcon
{
    _iconView.image = avatarIcon;
    _iconView.frame = (CGRect){_iconView.frame.origin, avatarIcon.size};
    [self setNeedsLayout];
}

- (void)setAvatarFirstName:(NSString *)firstName lastName:(NSString *)lastName
{
    _avatarFirstName = firstName;
    _avatarLastName = lastName;
    [_avatarView setFirstName:firstName lastName:lastName];
}

- (NSString *)avatarUrl
{
    return _avatarUrl;
}

- (void)setAvatarUrl:(NSString *)uri
{
    CGFloat side = [self avatarSide];
    UIImage *placeholder = [TGPresentation.current.images avatarPlaceholderWithDiameter:side];
    if (uri.length == 0)
    {
        _avatarUrl = nil;
        
        if (_avatarConversationId < 0)
        {
            [_avatarView loadGroupPlaceholderWithSize:CGSizeMake(side, side) conversationId:_avatarConversationId title:_avatarTitle placeholder:placeholder];
        }
        else
        {
            [_avatarView loadUserPlaceholderWithSize:CGSizeMake(side, side) uid:_avatarConversationId firstName:_avatarFirstName lastName:_avatarLastName placeholder:placeholder];
        }
    }
    else
    {
        if (!TGStringCompare(_avatarUrl, uri))
        {
            _avatarUrl = uri;
            
            UIImage *currentPlaceholder = placeholder;
            UIImage *currentImage = [_avatarView currentImage];
            if (currentImage != nil)
                currentPlaceholder = currentImage;
            
            [_avatarView loadImage:uri filter:nil placeholder:currentPlaceholder];
        }
    }
}

- (void)setAvatarUrls:(NSArray *)urls
{
    if (_avatarView != nil)
    {
        [_avatarView removeFromSuperview];
        _avatarView = nil;
        
        [_iconView removeFromSuperview];
        _iconView = nil;
        
        [_brandedOverlayView removeFromSuperview];
        _brandedOverlayView = nil;
    }
    
    UIImage *placeholder = [TGPresentation.current.images avatarPlaceholderWithDiameter:17.0f];
    
    NSInteger i = 0;
    for (NSString *uri in urls)
    {
        if (i == 4)
            break;
        
        TGLetteredAvatarView *avatarView = [self dequeueAvatarViewForIndex:i];
        
        if (uri.length == 0)
        {
            [avatarView loadGroupPlaceholderWithSize:CGSizeMake(17.0f, 17.0f) conversationId:[_avatarConversationIds[i] longLongValue] title:_avatarTitles[i] placeholder:placeholder];
        }
        else
        {
            if (i >= (NSInteger)_avatarUrls.count || !TGStringCompare(_avatarUrls[i], uri))
            {
                UIImage *currentPlaceholder = placeholder;
                UIImage *currentImage = [avatarView currentImage];
                if (currentImage != nil)
                    currentPlaceholder = currentImage;
                
                [avatarView loadImage:uri filter:nil placeholder:nil];
            }
        }
        i++;
    }
    
    _avatarUrls = urls;
}

- (TGLetteredAvatarView *)dequeueAvatarViewForIndex:(NSInteger)index
{
    if (_avatarViews == nil)
        _avatarViews = [[NSMutableArray alloc] init];
    
    if ((NSInteger)_avatarViews.count < index + 1)
    {
        TGLetteredAvatarView *avatarView = [[TGLetteredAvatarView alloc] init];
        [avatarView setSingleFontSize:10.0f doubleFontSize:10.0f useBoldFont:true];
        [_avatarViews addObject:avatarView];
        [self addSubview:avatarView];
        
        return avatarView;
    }
    
    return _avatarViews[index];
}

- (void)layoutSubviews
{
    if (_inlineLayout)
    {
        [self layoutInline];
        return;
    }
    CGFloat scaling = 1.0f;
    CGPoint origin = CGPointZero;
    if (UIInterfaceOrientationIsPortrait(_orientation) || TGIsPad())
    {
        CGFloat rtlOffset = -23.0f;
        if (iosMajorVersion() >= 7 && !OGPlatformNavigationBarUsesConstraints())
            rtlOffset = -27.0f;
        if (TGAppDelegateInstance.rootController.isRTL) {
            rtlOffset = 10.0f;
        }
        
        origin = CGPointMake(rtlOffset + _horizontalOffset, -17 + _verticalOffset);
        
        if ([TGPresentation brandedIOS6Style])
        {
            OGConversationAppearance *appearance = [TGPresentation brandedIOS6ConversationAppearance];
            origin.x += TGModernConversationAvatarDefaultSize + TGModernConversationAvatarDefaultRightInset - appearance.avatarRightInset - appearance.avatarSize;
            origin.y += appearance.avatarTopInset - TGModernConversationAvatarDefaultTopInset;
            _avatarView.frame = CGRectMake(origin.x, origin.y, appearance.avatarSize, appearance.avatarSize);
        }
        else
            _avatarView.frame = CGRectMake(origin.x, origin.y, TGModernConversationAvatarDefaultSize, TGModernConversationAvatarDefaultSize);
        
        if (TGAppDelegateInstance.rootController.isRTL) {
            CGRect frame = _avatarView.frame;
            frame.origin.x = -frame.origin.x;
            origin = frame.origin;
            _avatarView.frame = frame;
        }
    }
    else
    {
        CGFloat rtlOffset = -10.0f;
        if (TGAppDelegateInstance.rootController.isRTL) {
            rtlOffset = -12.0f;
        }
        scaling = 0.7f;
        
        CGFloat verticalOffset = OGPlatformNavigationBarUsesConstraints() ? -1.0f - TGScreenPixel : 0.0f;
        
        origin = CGPointMake(rtlOffset + _horizontalOffset, -12 + _verticalOffset + verticalOffset);
        _avatarView.frame = CGRectMake(origin.x, origin.y, 26, 26);
    }
    [self updateAvatarShape];
    
    NSInteger i = 0;
    if (_avatarViews.count > 0)
    {
        origin = CGPointMake(origin.x + 2.0f, origin.y + 2.0f);
        
        for (TGLetteredAvatarView *avatarView in _avatarViews)
        {
            switch (i)
            {
                case 0:
                    avatarView.frame = CGRectMake(origin.x, origin.y, 17.0f, 17.0f);
                    break;
                    
                case 1:
                    avatarView.frame = CGRectMake(origin.x + 17.0f + 1.0f + TGScreenPixel, origin.y, 17.0f, 17.0f);
                    break;
                    
                case 2:
                    avatarView.frame = CGRectMake(origin.x, origin.y + 17.0f + 1.0f + TGScreenPixel, 17.0f, 17.0f);
                    break;
                    
                case 3:
                    avatarView.frame = CGRectMake(origin.x + 17.0f + 1.0f + TGScreenPixel, origin.y + 17.0f + 1.0f + TGScreenPixel, 17.0f, 17.0f);
                    break;
                    
                default:
                    break;
            }
            
            i++;
        }
    }
    
    if (_brandedOverlayView != nil)
    {
        CGSize avatarSize = _avatarView.frame.size;
        if (!CGSizeEqualToSize(_brandedOverlayView.image.size, CGSizeMake(_brandedOverlayOutsets.left + avatarSize.width + _brandedOverlayOutsets.right, _brandedOverlayOutsets.top + avatarSize.height + _brandedOverlayOutsets.bottom)))
            _brandedOverlayView.image = [TGPresentation brandedIOS6ConversationAvatarOverlayImageForSize:avatarSize outsets:&_brandedOverlayOutsets];
        _brandedOverlayView.frame = CGRectMake(_avatarView.frame.origin.x - _brandedOverlayOutsets.left, _avatarView.frame.origin.y - _brandedOverlayOutsets.top, _brandedOverlayOutsets.left + avatarSize.width + _brandedOverlayOutsets.right, _brandedOverlayOutsets.top + avatarSize.height + _brandedOverlayOutsets.bottom);
    }
    
    CGSize iconSize = _iconView.image.size;
    iconSize.width = CGFloor(iconSize.width * scaling);
    iconSize.height = CGFloor(iconSize.height * scaling);
    
    _iconView.frame = (CGRect){{CGFloor((_avatarView.frame.size.width - iconSize.width) / 2.0f), CGFloor((_avatarView.frame.size.height - iconSize.height) / 2.0f + 1.0f * scaling)}, iconSize};
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)__unused event
{
    if (_inlineLayout)
        return !self.hidden && self.alpha > 0.01f && CGRectContainsPoint(CGRectInset(self.bounds, -4.0f, -4.0f), point) ? self : nil;
    if (CGRectContainsPoint(_avatarView.frame, point))
        return self;
    
    if (_avatarViews.count > 0)
    {
        CGRect unionRect = CGRectZero;
        for (TGLetteredAvatarView *avatarView in _avatarViews)
        {
            unionRect = CGRectUnion(unionRect, avatarView.frame);
        }
        
        if (CGRectContainsPoint(unionRect, point))
            return self;
    }
        
    
    return nil;
}

- (UIView *)snapshotViewAfterScreenUpdates:(BOOL)afterUpdates
{
    return [super snapshotViewAfterScreenUpdates:afterUpdates];
}

- (BOOL)drawViewHierarchyInRect:(CGRect)rect afterScreenUpdates:(BOOL)afterUpdates
{
    return [super drawViewHierarchyInRect:rect afterScreenUpdates:afterUpdates];
}

@end
