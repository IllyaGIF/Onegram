#import "TGScreenshotProtection.h"

#import <objc/runtime.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"

#import "TGCopyProtection.h"
#import "TGDatabase.h"
#import "TGMusicPlayer.h"
#import "TGMusicPlayerItem.h"
#import "TGTLDynamic.h"
#import "TGTelegraph.h"

static const void *TGScreenshotProtectionKey = &TGScreenshotProtectionKey;

@implementation TGScreenshotProtection

+ (bool)isActiveInPeerId:(int64_t)peerId
{
    if (TGPeerIdIsSecretChat(peerId))
        return true;
    if (TGPeerIdIsUser(peerId))
        return [TGCopyProtection isActiveInPeerId:peerId];
    return [TGDatabaseInstance() loadConversationWithId:peerId].noForwards;
}

+ (UIView *)secureCanvasOfTextField:(UITextField *)textField
{
    for (UIView *subview in textField.subviews)
    {
        if ([NSStringFromClass([subview class]) rangeOfString:@"TextLayoutCanvasView"].location != NSNotFound)
            return subview;
    }
    return nil;
}

+ (void)setProtected:(bool)isProtected layer:(CALayer *)layer
{
    if (iosMajorVersion() < 13 || layer == nil || [objc_getAssociatedObject(layer, TGScreenshotProtectionKey) boolValue] == isProtected)
        return;
    
    static UITextField *textField = nil;
    static UIView *secureCanvas = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        textField = [[UITextField alloc] init];
        secureCanvas = [self secureCanvasOfTextField:textField];
    });
    if (secureCanvas == nil)
        return;
    
    CALayer *canvasLayer = secureCanvas.layer;
    [secureCanvas setValue:layer forKey:@"layer"];
    textField.secureTextEntry = !isProtected;
    textField.secureTextEntry = isProtected;
    [secureCanvas setValue:canvasLayer forKey:@"layer"];
    objc_setAssociatedObject(layer, TGScreenshotProtectionKey, @(isProtected), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

+ (void)invalidateLoginCodesInTexts:(NSArray *)texts
{
    NSRegularExpression *expression = [NSClassFromString(@"NSRegularExpression") regularExpressionWithPattern:@"\\b\\d{5,7}\\b" options:0 error:nil];
    if (expression == nil)
        return;
    NSMutableArray *codes = [[NSMutableArray alloc] init];
    for (NSString *text in texts)
    {
        NSTextCheckingResult *match = [expression firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
        if (match != nil)
            [codes addObject:[text substringWithRange:match.range]];
    }
    if (codes.count != 0)
        [[TGTLDynamicRpc requestSignalWithMethod:@"account.invalidateSignInCodes" parameters:@{@"codes": codes}] startWithNext:nil];
}

+ (void)pauseViewOncePlayback
{
    TGMusicPlayer *player = TGTelegraphInstance.musicPlayer;
    [[[player.playingStatus take:1] deliverOn:[SQueue mainQueue]] startWithNext:^(TGMusicPlayerStatus *status)
    {
        TGMusicPlayerItem *item = status.item;
        if (item == nil || ![(id)item.key isKindOfClass:[NSNumber class]])
            return;
        TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:[(NSNumber *)item.key intValue] peerId:item.conversationId];
        if ([message isViewOnceMedia])
            [player controlPause];
    }];
}

@end
