#import "TGGlossyMessagesPresentationPallete.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGImageUtils.h"

#import "TGGlossyMessagesStyle.h"

@implementation TGGlossyMessagesPresentationPallete

- (UIColor *)accentColor
{
    return UIColorRGB(0x2470d8);
}

- (UIColor *)separatorColor
{
    return UIColorRGB(0xe0e0e0);
}

- (UIColor *)barBackgroundColor
{
    return UIColorRGB(0xdfe1e4);
}

- (UIColor *)barSeparatorColor
{
    return UIColorRGB(0xa6a6a6);
}

- (UIColor *)navigationPanelBackgroundColor
{
    return [TGGlossyMessagesStyle navigationPanelColor];
}

- (UIColor *)navigationTitleColor
{
    return [TGGlossyMessagesStyle navigationTextColor];
}

- (UIColor *)navigationSubtitleColor
{
    return UIColorRGBA(0xffffff, 0.85f);
}

- (UIColor *)navigationActiveSubtitleColor
{
    return [TGGlossyMessagesStyle navigationTextColor];
}

- (UIColor *)navigationButtonColor
{
    return [TGGlossyMessagesStyle navigationTextColor];
}

- (UIColor *)navigationDisabledButtonColor
{
    return UIColorRGBA(0xffffff, 0.5f);
}

- (UIColor *)navigationSpinnerColor
{
    return [TGGlossyMessagesStyle navigationTextColor];
}

- (UIColor *)tabIconColor
{
    return UIColorRGB(0x8e8e8e);
}

- (UIColor *)tabTextColor
{
    return UIColorRGB(0x9a9a9a);
}

- (UIColor *)tabActiveIconColor
{
    return UIColorRGB(0x5fb4f7);
}

- (UIColor *)sectionHeaderBackgroundColor
{
    return UIColorRGB(0xb4bfc8);
}

- (UIColor *)sectionHeaderTextColor
{
    return [UIColor whiteColor];
}

- (UIColor *)dialogTextColor
{
    return [TGGlossyMessagesStyle conversationSummaryColor];
}

- (UIColor *)dialogDateColor
{
    return [TGGlossyMessagesStyle conversationDateColor];
}

- (UIColor *)dialogPinnedBackgroundColor
{
    return [self backgroundColor];
}

- (UIColor *)chatIncomingBubbleColor
{
    return UIColorRGB(0xdcdcdc);
}

- (UIColor *)chatIncomingHighlightedBubbleColor
{
    return UIColorRGB(0x4a96ff);
}

- (UIColor *)chatIncomingLinkColor
{
    return [self accentColor];
}

- (UIColor *)chatOutgoingBubbleColor
{
    return UIColorRGB(0x9ac8ff);
}

- (UIColor *)chatOutgoingHighlightedBubbleColor
{
    return UIColorRGB(0x4a96ff);
}

- (UIColor *)chatOutgoingTextColor
{
    return [UIColor blackColor];
}

- (UIColor *)chatOutgoingSubtextColor
{
    return UIColorRGB(0x4c6f9c);
}

- (UIColor *)chatOutgoingAccentColor
{
    return UIColorRGB(0x1b4f9c);
}

- (UIColor *)chatOutgoingLinkColor
{
    return UIColorRGB(0x1b4f9c);
}

- (UIColor *)chatOutgoingDateColor
{
    return [self chatOutgoingSubtextColor];
}

- (UIColor *)chatOutgoingButtonColor
{
    return UIColorRGB(0x2d62b3);
}

- (UIColor *)chatOutgoingButtonIconColor
{
    return [UIColor whiteColor];
}

- (UIColor *)chatOutgoingLineColor
{
    return UIColorRGB(0x2d62b3);
}

- (UIColor *)chatOutgoingAudioBackgroundColor
{
    return UIColorRGBA(0x1b4f9c, 0.35f);
}

- (UIColor *)chatOutgoingAudioForegroundColor
{
    return UIColorRGB(0x1b4f9c);
}

- (UIColor *)chatOutgoingAudioDotColor
{
    return UIColorRGB(0x1b4f9c);
}

- (UIColor *)chatOutgoingCallSuccessfulColor
{
    return UIColorRGB(0x1b4f9c);
}

- (UIColor *)chatOutgoingCallFailedColor
{
    return [self destructiveColor];
}

- (UIColor *)chatUnreadBackgroundColor
{
    return [TGGlossyMessagesStyle transcriptBackgroundColor];
}

- (UIColor *)chatUnreadTextColor
{
    return [TGGlossyMessagesStyle transcriptCaptionColor];
}

- (UIColor *)chatSystemBackgroundColor
{
    return [TGGlossyMessagesStyle transcriptBackgroundColor];
}

- (UIColor *)chatSystemTextColor
{
    return [TGGlossyMessagesStyle transcriptCaptionColor];
}

- (UIColor *)chatActionBackgroundColor
{
    return [TGGlossyMessagesStyle transcriptBackgroundColor];
}

- (UIColor *)chatActionBorderColor
{
    return UIColorRGB(0xa9b4c6);
}

- (UIColor *)chatReplyButtonBackgroundColor
{
    return [TGGlossyMessagesStyle transcriptBackgroundColor];
}

- (UIColor *)chatReplyButtonHighlightedBackgroundColor
{
    return UIColorRGB(0xc5cedd);
}

- (UIColor *)chatImageBorderColor
{
    return [TGGlossyMessagesStyle transcriptBackgroundColor];
}

- (UIColor *)chatInputBackgroundColor
{
    return [UIColor whiteColor];
}

- (UIColor *)chatInputBorderColor
{
    return UIColorRGB(0x8c8c8c);
}

- (UIColor *)chatInputPlaceholderColor
{
    return UIColorRGB(0xb3b3b3);
}

- (UIColor *)chatInputButtonColor
{
    return UIColorRGB(0x5d6774);
}

@end
