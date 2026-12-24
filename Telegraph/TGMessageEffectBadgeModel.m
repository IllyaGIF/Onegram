#import "TGMessageEffectBadgeModel.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGMessageEffects.h"
#import "TGModernViewContext.h"
#import "../OnegramPlatform/OGPlatformText.h"

static const CGFloat TGMessageEffectBadgeFontSize = 11.0f;
static const CGFloat TGMessageEffectBadgePadding = 8.0f;
static const CGFloat TGMessageEffectBadgeOverlayHeight = 18.0f;
static const CGFloat TGMessageEffectBadgeTouchInset = 8.0f;
static const CGFloat TGMessageEffectBadgeMediaInset = 6.0f;
static const CGFloat TGMessageEffectBadgeTimestampClearance = 21.0f;

static UIImage *TGMessageEffectBadgeOverlayBackground(void)
{
    static UIImage *image = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        CGSize size = CGSizeMake(TGMessageEffectBadgeOverlayHeight, TGMessageEffectBadgeOverlayHeight);
        if (iosMajorVersion() >= 4)
            UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
        else
            UIGraphicsBeginImageContext(size);
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextSetFillColorWithColor(context, [UIColor colorWithWhite:0.0f alpha:0.4f].CGColor);
        CGContextFillEllipseInRect(context, CGRectMake(0.0f, 0.0f, size.width, size.height));
        image = [UIGraphicsGetImageFromCurrentImageContext() stretchableImageWithLeftCapWidth:(NSInteger)(size.width / 2.0f) topCapHeight:(NSInteger)(size.height / 2.0f)];
        UIGraphicsEndImageContext();
    });
    return image;
}

@interface TGMessageEffectBadgeModel ()
{
    int32_t _messageId;
    int64_t _peerId;
    bool _incoming;
    bool _autoplay;
}

@end

@implementation TGMessageEffectBadgeModel

+ (instancetype)badgeForMessage:(TGMessage *)message context:(TGModernViewContext *)context incoming:(bool)incoming overlay:(bool)overlay
{
    int64_t effectId = [TGMessageEffects effectIdForMessage:message];
    if (effectId == 0)
        return nil;
    NSString *emoticon = [TGMessageEffects effectWithId:effectId].emoticon;
    if (emoticon.length == 0)
        return nil;
    return [[TGMessageEffectBadgeModel alloc] initWithMessage:message effectId:effectId emoticon:emoticon context:context incoming:incoming overlay:overlay];
}

+ (CGFloat)horizontalPadding
{
    return TGMessageEffectBadgePadding;
}

- (instancetype)initWithMessage:(TGMessage *)message effectId:(int64_t)effectId emoticon:(NSString *)emoticon context:(TGModernViewContext *)context incoming:(bool)incoming overlay:(bool)overlay
{
    self = [super init];
    if (self != nil)
    {
        _effectId = effectId;
        _messageId = message.mid;
        _peerId = message.cid;
        _incoming = incoming;
        _autoplay = !message.outgoing && ([context.conversationForUnreadCalculations isMessageUnread:message] || [TGMessageEffects isRecentMessageDate:message.date]);
        
        UIFont *font = TGSystemFontOfSize(TGMessageEffectBadgeFontSize);
        CGSize emoticonSize = OGPlatformSingleLineTextSize(emoticon, font);
        _contentWidth = CGCeil(emoticonSize.width);
        self.title = emoticon;
        self.font = font;
        self.extendedEdgeInsets = UIEdgeInsetsMake(TGMessageEffectBadgeTouchInset, TGMessageEffectBadgeTouchInset, TGMessageEffectBadgeTouchInset, TGMessageEffectBadgeTouchInset);
        if (overlay)
            self.backgroundImage = TGMessageEffectBadgeOverlayBackground();
        self.frame = CGRectMake(0.0f, 0.0f, _contentWidth + TGMessageEffectBadgePadding, overlay ? TGMessageEffectBadgeOverlayHeight : CGCeil(emoticonSize.height));
        
        __weak TGMessageEffectBadgeModel *weakSelf = self;
        self.pressed = ^
        {
            __strong TGMessageEffectBadgeModel *strongSelf = weakSelf;
            if (strongSelf != nil)
                [TGMessageEffects playEffectWithId:strongSelf->_effectId fromView:[strongSelf boundView] mirrored:strongSelf->_incoming];
        };
    }
    return self;
}

- (void)updateMessage:(TGMessage *)message
{
    _messageId = message.mid;
    _peerId = message.cid;
}

- (void)playForDelivery
{
    [TGMessageEffects playAutomaticallyForMessageId:_messageId peerId:_peerId effectId:_effectId fromView:[self boundView] mirrored:_incoming];
}

- (void)layoutOverMediaFrame:(CGRect)mediaFrame aboveTimestamp:(bool)aboveTimestamp
{
    CGSize size = self.frame.size;
    self.frame = CGRectMake(CGFloor(CGRectGetMaxX(mediaFrame) - TGMessageEffectBadgeMediaInset - size.width), CGFloor(CGRectGetMaxY(mediaFrame) - TGMessageEffectBadgeMediaInset - size.height - (aboveTimestamp ? TGMessageEffectBadgeTimestampClearance : 0.0f)), size.width, size.height);
}

- (void)bindViewToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage
{
    [super bindViewToContainer:container viewStorage:viewStorage];
    
    UIView *view = [self boundView];
    [view.superview bringSubviewToFront:view];
    
    if (_autoplay)
        [TGMessageEffects playAutomaticallyForMessageId:_messageId peerId:_peerId effectId:_effectId fromView:[self boundView] mirrored:_incoming];
}

- (void)unbindView:(TGModernViewStorage *)viewStorage
{
    [TGMessageEffects cancelEffectsFromView:[self boundView]];
    
    [super unbindView:viewStorage];
}

@end
