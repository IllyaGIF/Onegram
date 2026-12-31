#import "TGDiceMessageViewModel.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGDiceAnimationView.h"
#import "TGDiceMediaAttachment.h"
#import "TGModernViewContext.h"
#import "TGTelegramNetworking.h"

static const CGFloat TGDiceMessageSide = 368.0f;
static const NSTimeInterval TGDiceArrivalInterval = 10.0;

@interface TGDiceMessageViewModel ()
{
    TGDiceAnimationViewModel *_diceModel;
    TGDiceMediaAttachment *_dice;
}

@end

@implementation TGDiceMessageViewModel

- (instancetype)initWithMessage:(TGMessage *)message dice:(TGDiceMediaAttachment *)dice authorPeer:(id)authorPeer context:(TGModernViewContext *)context replyHeader:(TGMessage *)replyHeader replyPeer:(id)replyPeer viaUser:(TGUser *)viaUser
{
    self = [super initWithMessage:message document:nil size:CGSizeMake(TGDiceMessageSide, TGDiceMessageSide) authorPeer:authorPeer context:context replyHeader:replyHeader replyPeer:replyPeer viaUser:viaUser];
    if (self != nil)
    {
        _dice = dice;
        _diceModel = [[TGDiceAnimationViewModel alloc] initWithEmoji:dice.emoji value:dice.value rollsOnAppearance:[TGDiceMessageViewModel arrivedInOpenChat:message context:context]];
        if (message.outgoing)
        {
            __weak TGModernViewContext *weakContext = context;
            _diceModel.succeeded = ^(bool showsConfetti)
            {
                __strong TGModernViewContext *strongContext = weakContext;
                [strongContext.companionHandle requestAction:@"diceSucceeded" options:@{@"confetti": @(showsConfetti)}];
            };
        }
        self.customContentModel = _diceModel;
    }
    return self;
}

+ (bool)arrivedInOpenChat:(TGMessage *)message context:(TGModernViewContext *)context
{
    if (message.outgoing)
        return false;
    static NSMutableSet *animatedMessageKeys = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        animatedMessageKeys = [[NSMutableSet alloc] init];
    });
    NSTimeInterval messageAge = [[TGTelegramNetworking instance] approximateRemoteTime] - message.date;
    NSTimeInterval chatAge = CACurrentMediaTime() - context.creationTime;
    if (messageAge > TGDiceArrivalInterval || messageAge > chatAge)
        return false;
    NSString *messageKey = [[NSString alloc] initWithFormat:@"%lld_%d", (long long)message.cid, message.mid];
    @synchronized (animatedMessageKeys)
    {
        if ([animatedMessageKeys containsObject:messageKey])
            return false;
        [animatedMessageKeys addObject:messageKey];
    }
    return true;
}

- (void)updateMessage:(TGMessage *)message viewStorage:(TGModernViewStorage *)viewStorage sizeUpdated:(bool *)sizeUpdated
{
    [super updateMessage:message viewStorage:viewStorage sizeUpdated:sizeUpdated];
    TGDiceMediaAttachment *dice = [TGDiceMediaAttachment attachmentInMessage:message];
    if (dice != nil)
    {
        _dice = dice;
        [_diceModel setValue:dice.value];
    }
}

- (void)contentTapped
{
    if (_dice.value != 0)
        [_context.companionHandle requestAction:@"diceTapped" options:@{@"emoji": _dice.emoji}];
}

@end
