#import "TGClassicPresentationPallete.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGImageUtils.h"

@implementation TGClassicPresentationPallete

+ (bool)isDefaultThemePallete:(TGPresentationPallete *)pallete
{
    return [pallete isMemberOfClass:[TGDefaultPresentationPallete class]] || [pallete isMemberOfClass:[TGClassicPresentationPallete class]];
}

- (UIColor *)textColor
{
    return UIColorRGB(0x111111);
}

- (UIColor *)secondaryTextColor
{
    return UIColorRGB(0x888888);
}

- (UIColor *)accentColor
{
    return UIColorRGB(0x0779d0);
}

- (UIColor *)linkColor
{
    return UIColorRGB(0x0e7acd);
}

- (UIColor *)dialogTitleColor
{
    return UIColorRGB(0x111111);
}

- (UIColor *)dialogNameColor
{
    return UIColorRGB(0x345f8f);
}

- (UIColor *)dialogTextColor
{
    return UIColorRGB(0x888888);
}

- (UIColor *)dialogDateColor
{
    return UIColorRGB(0x337acc);
}

- (UIColor *)dialogChecksColor
{
    return UIColorRGB(0x2fb40c);
}

- (UIColor *)dialogEncryptedColor
{
    return UIColorRGB(0x229a0a);
}

- (UIColor *)dialogBadgeColor
{
    return UIColorRGB(0x929fb3);
}

- (UIColor *)dialogBadgeMutedColor
{
    return UIColorRGB(0x929fb3);
}

- (UIColor *)navigationSubtitleColor
{
    return UIColorRGB(0xc9dcf2);
}

- (UIColor *)navigationActiveSubtitleColor
{
    return UIColorRGB(0xe0eefd);
}

- (UIColor *)searchBarPlaceholderColor
{
    return UIColorRGB(0x8d9298);
}

- (UIColor *)chatIncomingTextColor
{
    return UIColorRGB(0x141617);
}

- (UIColor *)chatOutgoingTextColor
{
    return UIColorRGB(0x141617);
}

- (UIColor *)chatIncomingAccentColor
{
    return UIColorRGB(0x0e7acd);
}

- (UIColor *)chatOutgoingAccentColor
{
    return UIColorRGB(0x169600);
}

- (UIColor *)chatIncomingLinkColor
{
    return UIColorRGB(0x0e7acd);
}

- (UIColor *)chatOutgoingLinkColor
{
    return UIColorRGB(0x0e7acd);
}

- (UIColor *)chatIncomingSubtextColor
{
    return UIColorRGB(0x72879b);
}

- (UIColor *)chatOutgoingSubtextColor
{
    return UIColorRGB(0x3a8e26);
}

- (UIColor *)chatIncomingDateColor
{
    return UIColorRGB(0x999999);
}

- (UIColor *)chatOutgoingDateColor
{
    return UIColorRGB(0x3a8e26);
}

- (UIColor *)chatUnreadTextColor
{
    return UIColorRGB(0x506e8d);
}

- (UIColor *)chatInputPlaceholderColor
{
    return UIColorRGB(0x9da7b3);
}

- (UIColor *)collectionMenuVariantColor
{
    return UIColorRGB(0x356596);
}

- (UIColor *)collectionMenuCommentColor
{
    return UIColorRGB(0x697487);
}

@end
