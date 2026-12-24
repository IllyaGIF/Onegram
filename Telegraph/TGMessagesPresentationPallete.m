#import "TGMessagesPresentationPallete.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGImageUtils.h"

@implementation TGMessagesPresentationPallete

+ (UIColor *)gradientTopColor
{
    return UIColorRGB(0x5ac8fa);
}

+ (UIColor *)gradientBottomColor
{
    return UIColorRGB(0x007aff);
}

+ (UIColor *)highlightColorOutgoing:(bool)outgoing
{
    return UIColorRGBA(0x0a0a78, outgoing ? 0.2f : 0.1f);
}

- (UIColor *)accentColor
{
    return [TGMessagesPresentationPallete gradientBottomColor];
}

- (UIColor *)maybeAccentColor
{
    return [self accentColor];
}

- (UIColor *)linkColor
{
    return [self accentColor];
}

- (UIColor *)separatorColor
{
    return UIColorRGB(0xc8c8c8);
}

- (UIColor *)dialogChecksColor
{
    return [self accentColor];
}

- (UIColor *)dialogBadgeColor
{
    return [self accentColor];
}

- (UIColor *)tabBadgeBorderColor
{
    return [self barBackgroundColor];
}

- (UIColor *)navigationBadgeBorderColor
{
    return [self barBackgroundColor];
}

- (UIColor *)chatIncomingBubbleColor
{
    return UIColorRGB(0xe5e5ea);
}

- (UIColor *)chatIncomingBubbleBorderColor
{
    return nil;
}

- (UIColor *)chatIncomingHighlightedBubbleColor
{
    return UIColorRGB(0xcfcfdf);
}

- (UIColor *)chatIncomingHighlightedBubbleBorderColor
{
    return nil;
}

- (UIColor *)chatIncomingTextColor
{
    return [UIColor blackColor];
}

- (UIColor *)chatIncomingSubtextColor
{
    return [self secondaryTextColor];
}

- (UIColor *)chatIncomingDateColor
{
    return [self secondaryTextColor];
}

- (UIColor *)chatIncomingLineColor
{
    return [self accentColor];
}

- (UIColor *)chatOutgoingBubbleColor
{
    return [self accentColor];
}

- (UIColor *)chatOutgoingBubbleBorderColor
{
    return nil;
}

- (UIColor *)chatOutgoingHighlightedBubbleColor
{
    return UIColorRGB(0x0264e4);
}

- (UIColor *)chatOutgoingHighlightedBubbleBorderColor
{
    return nil;
}

- (UIColor *)chatOutgoingTextColor
{
    return [UIColor whiteColor];
}

- (UIColor *)chatOutgoingSubtextColor
{
    return UIColorRGBA(0xffffff, 0.7f);
}

- (UIColor *)chatOutgoingAccentColor
{
    return [self chatOutgoingTextColor];
}

- (UIColor *)chatOutgoingLinkColor
{
    return [self chatOutgoingTextColor];
}

- (UIColor *)chatOutgoingDateColor
{
    return [self chatOutgoingSubtextColor];
}

- (UIColor *)chatOutgoingButtonColor
{
    return [self chatOutgoingTextColor];
}

- (UIColor *)chatOutgoingButtonIconColor
{
    return [self accentColor];
}

- (UIColor *)chatOutgoingLineColor
{
    return [self chatOutgoingTextColor];
}

- (UIColor *)chatOutgoingAudioBackgroundColor
{
    return [self chatOutgoingSubtextColor];
}

- (UIColor *)chatOutgoingAudioForegroundColor
{
    return [self chatOutgoingTextColor];
}

- (UIColor *)chatOutgoingAudioDotColor
{
    return [self chatOutgoingTextColor];
}

- (UIColor *)chatOutgoingCallSuccessfulColor
{
    return [self chatOutgoingTextColor];
}

- (UIColor *)chatOutgoingCallFailedColor
{
    return [self chatOutgoingSubtextColor];
}

- (UIColor *)chatChecksColor
{
    return [self chatOutgoingDateColor];
}

- (UIColor *)chatUnreadBackgroundColor
{
    return [self backgroundColor];
}

- (UIColor *)chatUnreadBorderColor
{
    return nil;
}

- (UIColor *)chatSystemBackgroundColor
{
    return [self backgroundColor];
}

- (UIColor *)chatSystemTextColor
{
    return [self secondaryTextColor];
}

- (UIColor *)chatActionBackgroundColor
{
    return [self backgroundColor];
}

- (UIColor *)chatActionIconColor
{
    return [self accentColor];
}

- (UIColor *)chatActionBorderColor
{
    return UIColorRGB(0xe5e5ea);
}

- (UIColor *)chatReplyButtonBackgroundColor
{
    return [self backgroundColor];
}

- (UIColor *)chatReplyButtonHighlightedBackgroundColor
{
    return UIColorRGB(0xe5e5ea);
}

- (UIColor *)chatReplyButtonBorderColor
{
    return [self accentColor];
}

- (UIColor *)chatReplyButtonHighlightedBorderColor
{
    return [self accentColor];
}

- (UIColor *)chatReplyButtonIconColor
{
    return [self accentColor];
}

- (UIColor *)chatImageBorderShadowColor
{
    return [self chatImageBorderColor];
}

- (UIColor *)chatRoundMessageBorderColor
{
    return [self chatImageBorderColor];
}

- (UIColor *)chatInputBackgroundColor
{
    return UIColorRGB(0xfafafa);
}

- (UIColor *)chatInputBorderColor
{
    return UIColorRGB(0xc7c7cc);
}

- (UIColor *)chatInputPlaceholderColor
{
    return UIColorRGB(0xc7c7cc);
}

- (UIColor *)collectionMenuBadgeColor
{
    return [self accentColor];
}

- (UIColor *)checkButtonBackgroundColor
{
    return [self accentColor];
}

- (UIColor *)checkButtonChatBorderColor
{
    return UIColorRGB(0xc8c8c8);
}

@end
