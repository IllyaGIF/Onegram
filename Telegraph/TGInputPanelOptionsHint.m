#import "TGInputPanelOptionsHint.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

static const NSInteger TGInputPanelOptionsHintLimit = 3;
static const NSTimeInterval TGInputPanelOptionsHintDelay = 3.0;
static const CGFloat TGInputPanelOptionsHintCompactWidth = 320.0f;

@implementation TGInputPanelOptionsHint

+ (NSString *)counterKeyForKind:(TGInputPanelOptionsHintKind)kind
{
    return kind == TGInputPanelOptionsHintForward ? @"TG_displayedForwardOptionsTip_v0" : @"TG_displayedReplyOptionsTip_v0";
}

+ (NSString *)textForKind:(TGInputPanelOptionsHintKind)kind
{
    CGSize screenSize = [UIScreen mainScreen].bounds.size;
    bool compact = MIN(screenSize.width, screenSize.height) <= TGInputPanelOptionsHintCompactWidth;
    if (kind == TGInputPanelOptionsHintForward)
        return compact ? TGLocalized(@"Conversation.ForwardOptions.TapForOptionsShort") : TGLocalized(@"Conversation.ForwardOptions.TapForOptions");
    return compact ? TGLocalized(@"Chat.ReplyPanel.HintReplyOptionsShort") : TGLocalized(@"Chat.ReplyPanel.HintReplyOptions");
}

+ (void)scheduleForKind:(TGInputPanelOptionsHintKind)kind present:(bool (^)(void))present
{
    NSString *counterKey = [self counterKeyForKind:kind];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults integerForKey:counterKey] >= TGInputPanelOptionsHintLimit)
        return;
    
    TGDispatchAfter(TGInputPanelOptionsHintDelay, dispatch_get_main_queue(), ^
    {
        if (present())
            [defaults setInteger:[defaults integerForKey:counterKey] + 1 forKey:counterKey];
    });
}

+ (void)fadeLabel:(UILabel *)label changes:(void (^)(void))changes
{
    CATransition *transition = [CATransition animation];
    transition.type = kCATransitionFade;
    transition.duration = 0.3;
    [label.layer addAnimation:transition forKey:@"optionsHint"];
    changes();
}

@end
