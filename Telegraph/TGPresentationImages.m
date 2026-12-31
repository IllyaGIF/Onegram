#import "TGPresentationImages.h"
#import "TGPresentationPallete.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"
#import "TGPresentationAssets.h"
#import "TGPresentation.h"
#import "TGGlossyMessagesStyle.h"
#import "TGMessagesPresentationPallete.h"

#import "TGWallpaperManager.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGWallpaperInfo.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGNavigationBar.h"
#import "TGTelegraphConversationMessageAssetsSource.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGCheckButtonView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGStickerKeyboardTabPanel.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGImageUtils.h"

@interface TGPresentationImages ()
{
    NSCache *_cache;
}

@property (nonatomic, readonly) TGPresentationPallete *pallete;

@end

static UIImage *TGPresentationClassicDialogImage(NSString *name, UIColor *tintColor)
{
    if (![TGPresentation classicTelegramStyle])
        return nil;
    return [TGPresentation classicIOS6ThemedImage:[TGPresentation classicIOS6ResourceImage:name] tintColor:tintColor];
}

static UIImage *TGPresentationClassicDialogBadge(UIColor *tintColor)
{
    UIImage *image = TGPresentationClassicDialogImage(@"DialogListUnreadBadge", tintColor);
    return [image stretchableImageWithLeftCapWidth:(int)(image.size.width / 2.0f) topCapHeight:(int)(image.size.height / 2.0f)];
}

static UIImage *TGPresentationClassicUnsentBadge(UIColor *tintColor)
{
    UIImage *image = TGPresentationClassicDialogImage(@"MessageTimestampErrorBackground", tintColor);
    if (image == nil)
        return nil;
    
    UIImage *background = [image stretchableImageWithLeftCapWidth:(int)(image.size.width / 2.0f) topCapHeight:0];
    UIFont *font = [UIFont boldSystemFontOfSize:11.0f + TGRetinaPixel];
    NSString *title = TGLocalized(@"Conversation.Unsent");
    CGSize size = CGSizeMake(CGFloor([title sizeWithFont:font].width) + 15.0f, background.size.height);
    
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    OGPlatformDrawStretchableImage(background, CGRectMake(0.0f, 0.0f, size.width, size.height), kCGBlendModeCopy);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetShadowWithColor(context, CGSizeMake(0.0f, -1.0f), 0.0f, UIColorRGB(0xcc1e2c).CGColor);
    CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
    [title drawInRect:CGRectMake(6.0f, 3.0f, size.width, size.height) withFont:font];
    UIImage *badge = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return badge;
}

@implementation TGPresentationImages

#pragma mark - Tabs

- (UIImage *)tabBarContactsIcon
{
    return [self imageWithKey:@"tabContacts" generator:^UIImage *{
        return [TGPresentationAssets tabBarContactsIcon:self.pallete.tabIconColor];
    }];
}

- (UIImage *)tabBarCallsIcon
{
    return [self imageWithKey:@"tabCalls" generator:^UIImage *{
        return [TGPresentationAssets tabBarCallsIcon:self.pallete.tabIconColor];
    }];
}

- (UIImage *)tabBarChatsIcon
{
    return [self imageWithKey:@"tabChats" generator:^UIImage *{
        return [TGPresentationAssets tabBarChatsIcon:self.pallete.tabIconColor downArrow:nil];
    }];
}

- (UIImage *)tabBarChatsUpIcon
{
    return [self imageWithKey:@"tabChatsUp" generator:^UIImage *{
        return [TGPresentationAssets tabBarChatsIcon:self.pallete.tabIconColor downArrow:@false];
    }];
}

- (UIImage *)tabBarChatsDownIcon
{
    return [self imageWithKey:@"tabChatsDown" generator:^UIImage *{
        return [TGPresentationAssets tabBarChatsIcon:self.pallete.tabIconColor downArrow:@true];
    }];
}

- (UIImage *)tabBarSettingsIcon
{
    return [self imageWithKey:@"tabSettings" generator:^UIImage *{
        return [TGPresentationAssets tabBarSettingsIcon:self.pallete.tabIconColor];
    }];
}

- (UIImage *)tabBarProfileIcon
{
    return [self imageWithKey:@"tabProfile" generator:^UIImage *{
        return [TGPresentationAssets tabBarProfileIcon:self.pallete.tabIconColor];
    }];
}

- (UIImage *)tabBarMusicIcon
{
    return [self imageWithKey:@"tabMusic" generator:^UIImage *{
        return [TGPresentationAssets tabBarMusicIcon:self.pallete.tabIconColor];
    }];
}

- (UIImage *)tabBarBadgeImage
{
    if ([TGPresentation glossyMessagesStyle])
        return [TGGlossyMessagesStyle badgeImage];
    return [self imageWithKey:@"tabBadge" generator:^UIImage *{
        return [TGPresentationAssets badgeWithDiameter:18.0f color:self.pallete.tabBadgeColor border:1.0f borderColor:self.pallete.tabBadgeBorderColor];
    }];
}

- (UIImage *)contactsInviteIcon
{
    return [self imageWithKey:@"contactsInvite" generator:^UIImage *{
        return [TGPresentationAssets contactsInviteIcon:self.pallete.accentColor];
    }];
}

- (UIImage *)contactsShareIcon
{
    return [self imageWithKey:@"contactsShare" generator:^UIImage *{
        return [TGPresentationAssets contactsShareIcon:self.pallete.accentColor];
    }];
}

- (UIImage *)contactsNewGroupIcon
{
    return [self imageWithKey:@"contactsGroup" generator:^UIImage *{
        return [TGPresentationAssets contactsNewGroupIcon:self.pallete.accentColor];
    }];
}

- (UIImage *)contactsNewEncryptedIcon
{
    return [self imageWithKey:@"contactsEncrypted" generator:^UIImage *{
        return [TGPresentationAssets contactsNewEncryptedIcon:self.pallete.accentColor];
    }];
}

- (UIImage *)contactsNewChannelIcon
{
    return [self imageWithKey:@"contactsChannel" generator:^UIImage *{
        return [TGPresentationAssets contactsNewChannelIcon:self.pallete.accentColor];
    }];
}

- (UIImage *)contactsUpgradeIcon
{
    return [self imageWithKey:@"contactsUpgrade" generator:^UIImage *{
        return [TGPresentationAssets contactsUpgradeIcon:self.pallete.accentColor];
    }];
}

- (UIImage *)contactsInviteLinkIcon
{
    return [self imageWithKey:@"contactsInviteLink" generator:^UIImage *{
        return [TGPresentationAssets contactsInviteLinkIcon:self.pallete.accentColor];
    }];
}

- (UIImage *)searchClearIcon
{
    return [self imageWithKey:@"searchClear" generator:^UIImage *{
        return [TGPresentationAssets searchClearIcon:self.pallete.searchBarPlaceholderColor color:self.pallete.searchBarClearIconColor];
    }];
}

- (UIImage *)dialogMutedIcon
{
    return [self imageWithKey:@"dialogMuted" generator:^UIImage *{
        return TGPresentationClassicDialogImage(@"DialogList_Muted", self.pallete.dialogBadgeMutedColor) ?: [TGPresentationAssets chatMutedIcon:self.pallete.dialogBadgeMutedColor];
    }];
}

- (UIImage *)dialogVerifiedIcon
{
    return [self imageWithKey:@"dialogVerified" generator:^UIImage *{
        return [TGPresentationAssets chatVerifiedIcon:self.pallete.dialogVerifiedBackgroundColor color:self.pallete.dialogVerifiedIconColor];
    }];
}

- (UIImage *)dialogEncryptedIcon
{
    return [self imageWithKey:@"dialogEncrypted" generator:^UIImage *{
        return TGPresentationClassicDialogImage(@"DialogListEncryptedChatIcon", self.pallete.dialogEncryptedColor) ?: [TGPresentationAssets chatEncryptedIcon:self.pallete.dialogEncryptedColor];
    }];
}

- (UIImage *)dialogDeliveredIcon
{
    return [self imageWithKey:@"dialogDelivered" generator:^UIImage *{
        return TGPresentationClassicDialogImage(@"DialogListSent", self.pallete.dialogChecksColor) ?: [TGPresentationAssets chatDeliveredIcon:self.pallete.dialogChecksColor];
    }];
}

- (UIImage *)dialogReadIcon
{
    return [self imageWithKey:@"dialogRead" generator:^UIImage *{
        return TGPresentationClassicDialogImage(@"DialogListRead", self.pallete.dialogChecksColor) ?: [TGPresentationAssets chatReadIcon:self.pallete.dialogChecksColor];
    }];
}

- (UIImage *)dialogPendingIcon
{
    return [self imageWithKey:@"dialogPending" generator:^UIImage *{
        return TGPresentationClassicDialogImage(@"DialogListPending", self.pallete.dialogDateColor) ?: [TGPresentationAssets chatPendingIcon:self.pallete.dialogDateColor];
    }];
}

- (UIImage *)dialogUnsentIcon
{
    return [self imageWithKey:@"dialogUnsent" generator:^UIImage *{
        return TGPresentationClassicDialogImage(@"DialogErrorBadge", self.pallete.dialogUnsentColor) ?: [TGPresentationAssets chatUnsentIcon:self.pallete.dialogUnsentColor];
    }];
}

- (UIImage *)dialogBrandedPinIcon
{
    return [self imageWithKey:@"dialogBrandedPin" generator:^UIImage *{
        return [TGPresentation brandedIOS6DialogPinImage];
    }];
}

- (UIImage *)dialogBrandedMentionIcon
{
    return [self imageWithKey:@"dialogBrandedMention" generator:^UIImage *{
        return [TGPresentation brandedIOS6DialogMentionImage];
    }];
}

- (UIImage *)dialogBrandedDisclosureIcon
{
    return [self imageWithKey:@"dialogBrandedDisclosure" generator:^UIImage *{
        return [TGPresentation brandedIOS6DialogDisclosureImageUnread:false];
    }];
}

- (UIImage *)dialogClassicDisclosureIcon
{
    return [self imageWithKey:@"dialogClassicDisclosure" generator:^UIImage *{
        return [TGPresentation classicIOS6ThemedImage:[TGPresentation classicIOS6ResourceImage:@"DialogListArrow"] tintColor:self.pallete.secondaryTextColor];
    }];
}

- (UIImage *)dialogClassicGroupIcon
{
    return [self imageWithKey:@"dialogClassicGroup" generator:^UIImage *{
        return [TGPresentation classicIOS6ThemedImage:[TGPresentation classicIOS6ResourceImage:@"DialogListGroupChatIcon"] tintColor:self.pallete.dialogTitleColor];
    }];
}

- (UIImage *)dialogClassicBackgroundImage
{
    return [self imageWithKey:@"dialogClassicBackground" generator:^UIImage *{
        return [TGPresentation classicIOS6ResourceImage:@"DialogListCell"];
    }];
}

- (UIImage *)dialogBrandedDisclosureUnreadIcon
{
    return [self imageWithKey:@"dialogBrandedDisclosureUnread" generator:^UIImage *{
        return [TGPresentation brandedIOS6DialogDisclosureImageUnread:true];
    }];
}

- (UIImage *)dialogBrandedBackgroundImage
{
    return [self imageWithKey:@"dialogBrandedBackground" generator:^UIImage *{
        return [TGPresentation brandedIOS6DialogCellBackgroundImage];
    }];
}

- (UIImage *)contactBrandedSectionHeaderImage
{
    return [self imageWithKey:@"contactBrandedSectionHeader" generator:^UIImage *{
        return [TGPresentation brandedIOS6ContactSectionHeaderImage];
    }];
}

- (UIImage *)dialogPinnedIcon
{
    return [self imageWithKey:@"dialogPinned" generator:^UIImage *{
        return [TGPresentationAssets chatPinnedIcon:self.pallete.dialogPinnedIconColor];
    }];
}

- (UIImage *)dialogMentionedIcon
{
    return [self imageWithKey:@"dialogMentioned" generator:^UIImage *{
        return [TGPresentationAssets chatMentionedIcon:self.pallete.dialogBadgeColor color:self.pallete.dialogBadgeTextColor];
    }];
}

- (UIImage *)dialogBadgeImage
{
    return [self imageWithKey:@"dialogBadge" generator:^UIImage *{
        return TGPresentationClassicDialogBadge(self.pallete.dialogBadgeColor) ?: [TGPresentationAssets badgeWithDiameter:20.0f color:self.pallete.dialogBadgeColor border:0.0f borderColor:nil];
    }];
}

- (UIImage *)dialogMutedBadgeImage
{
    return [self imageWithKey:@"dialogMutedBadge" generator:^UIImage *{
        return TGPresentationClassicDialogBadge(self.pallete.dialogBadgeMutedColor) ?: [TGPresentationAssets badgeWithDiameter:20.0f color:self.pallete.dialogBadgeMutedColor border:0.0f borderColor:nil];
    }];
}

- (UIImage *)dialogCardImageWithColor:(UIColor *)color sideInset:(CGFloat)sideInset gap:(CGFloat)gap first:(bool)first last:(bool)last
{
    NSString *key = [NSString stringWithFormat:@"dialogCard%06x_%.1f_%.1f_%d%d", TGColorHexCode(color), sideInset, gap, first ? 1 : 0, last ? 1 : 0];
    return [self imageWithKey:key generator:^UIImage *{
        static const CGFloat outerRadius = 28.0f;
        static const CGFloat innerRadius = 14.0f;
        return [TGPresentationAssets cardImageWithColor:color pageColor:self.pallete.collectionMenuBackgroundColor sideInset:sideInset gap:gap topRadius:first ? outerRadius : innerRadius bottomRadius:last ? outerRadius : innerRadius];
    }];
}

- (UIImage *)dialogRecentBadgeImage
{
    return [self imageWithKey:@"dialogRecentBadge" generator:^UIImage *{
        return [TGPresentationAssets badgeWithDiameter:22.0f color:self.pallete.dialogBadgeColor border:0.0f borderColor:nil];
    }];
}

- (UIImage *)dialogEditingDeleteImage
{
    return [self imageWithKey:@"dialogEditingDelete" generator:^UIImage *{
        return [TGPresentationAssets badgeWithDiameter:20.0f color:self.pallete.dialogBadgeColor border:0.0f borderColor:nil];
    }];
}

- (UIImage *)dialogEditingReorderImage
{
    return [self imageWithKey:@"dialogEditingReorder" generator:^UIImage *{
        return [TGPresentationAssets badgeWithDiameter:20.0f color:self.pallete.dialogBadgeMutedColor border:0.0f borderColor:nil];
    }];
}

- (UIImage *)dialogEditDeleteIcon
{
    return [self imageWithKey:@"dialogDelete" generator:^UIImage *{
        return [TGPresentationAssets chatEditDeleteIcon:self.pallete.dialogEditTextColor];
    }];
}

- (UIImage *)dialogEditMuteIcon
{
    return [self imageWithKey:@"dialogMute" generator:^UIImage *{
        return [TGPresentationAssets chatEditMuteIcon:self.pallete.dialogEditTextColor];
    }];
}

- (UIImage *)dialogEditUnmuteIcon
{
    return [self imageWithKey:@"dialogUnmute" generator:^UIImage *{
        return [TGPresentationAssets chatEditUnmuteIcon:self.pallete.dialogEditTextColor];
    }];
}

- (UIImage *)dialogEditPinIcon
{
    return [self imageWithKey:@"dialogPin" generator:^UIImage *{
        return [TGPresentationAssets chatEditPinIcon:self.pallete.dialogEditTextColor];
    }];
}

- (UIImage *)dialogEditUnpinIcon
{
    return [self imageWithKey:@"dialogUnpin" generator:^UIImage *{
        return [TGPresentationAssets chatEditUnpinIcon:self.pallete.dialogEditTextColor];
    }];
}

- (UIImage *)dialogEditGroupIcon
{
    return [self imageWithKey:@"dialogGroup" generator:^UIImage *{
        return [TGPresentationAssets chatEditGroupIcon:self.pallete.dialogEditTextColor];
    }];
}

- (UIImage *)dialogEditUngroupIcon
{
    return [self imageWithKey:@"dialogUngroup" generator:^UIImage *{
        return [TGPresentationAssets chatEditUngroupIcon:self.pallete.dialogEditTextColor];
    }];
}

- (UIImage *)dialogEditCommunityIcon
{
    return [self imageWithKey:@"dialogCommunity" generator:^UIImage *{
        return [TGPresentationAssets chatEditCommunityIcon:self.pallete.dialogEditTextColor];
    }];
}

- (UIImage *)dialogLockBaseIcon
{
    return [self imageWithKey:@"dialogLockBase" generator:^UIImage *{
        return [TGPresentationAssets chatsLockBaseIcon:[TGPresentation navigationBarPalleteForPallete:self.pallete].titleColor];
    }];
}

- (UIImage *)dialogLockBaseActiveIcon
{
    return [self imageWithKey:@"dialogLockBaseActive" generator:^UIImage *{
        return [TGPresentationAssets chatsLockBaseIcon:[TGPresentation navigationBarPalleteForPallete:self.pallete].tintColor];
    }];
}

- (UIImage *)dialogLockTopIcon
{
    return [self imageWithKey:@"dialogLockTop" generator:^UIImage *{
        return [TGPresentationAssets chatsLockTopIcon:[TGPresentation navigationBarPalleteForPallete:self.pallete].titleColor active:false];
    }];
}

- (UIImage *)dialogLockTopActiveIcon
{
    return [self imageWithKey:@"dialogLockTopActve" generator:^UIImage *{
        return [TGPresentationAssets chatsLockTopIcon:[TGPresentation navigationBarPalleteForPallete:self.pallete].tintColor active:true];
    }];
}

- (UIImage *)dialogProxyShieldIcon
{
    return [self imageWithKey:@"proxyShield" generator:^UIImage *{
        return [TGPresentationAssets chatsProxyIcon:self.pallete.navigationButtonColor connected:false onlyShield:true];
    }];
}

- (UIImage *)dialogProxyConnectIcon
{
    return [self imageWithKey:@"proxyConnect" generator:^UIImage *{
        return [TGPresentationAssets chatsProxyIcon:self.pallete.navigationButtonColor connected:false onlyShield:false];
    }];
}

- (UIImage *)dialogProxyConnectedIcon
{
    return [self imageWithKey:@"proxyConnected" generator:^UIImage *{
        return [TGPresentationAssets chatsProxyIcon:self.pallete.navigationButtonColor connected:true onlyShield:false];
    }];
}

- (UIImage *)dialogProxySpinner
{
    return [self imageWithKey:@"proxySpinner" generator:^UIImage *{
        return [TGPresentationAssets chatsProxySpinner:self.pallete.navigationButtonColor];
    }];
}

- (UIImage *)callsNewIcon
{
    return [self imageWithKey:@"callsNew" generator:^UIImage *{
        return [TGPresentationAssets callsNewIcon:[TGPresentation navigationBarPalleteForPallete:self.pallete].tintColor];
    }];
}

- (UIImage *)callsInfoIcon
{
    return [self imageWithKey:@"callsInfo" generator:^UIImage *{
        return [TGPresentationAssets callsInfoIcon:self.pallete.accentColor];
    }];
}

- (UIImage *)callsOutgoingIcon
{
    return [self imageWithKey:@"callsOutgoing" generator:^UIImage *{
        return [TGPresentationAssets callsOutgoingIcon:self.pallete.callsOutgoingIconColor];
    }];
}

- (UIImage *)chatNavBadgeImage
{
    if ([TGPresentation glossyMessagesStyle])
        return [TGGlossyMessagesStyle badgeImage];
    if ([TGPresentation classicTelegramStyle])
        return [self classicButtonImageNamed:@"ConversationUnreadBadge" tintColor:self.pallete.navigationBadgeColor];
    return [self imageWithKey:@"chatNavBadge" generator:^UIImage *{
        return [TGPresentationAssets badgeWithDiameter:17.0f color:self.pallete.navigationBadgeColor border:1.0f borderColor:self.pallete.navigationBadgeBorderColor];
    }];
}

- (UIImage *)chatTitleMutedIcon
{
    return [self imageWithKey:@"chatTitleMuted" generator:^UIImage *{
        return [TGPresentationAssets chatTitleMutedIcon:self.pallete.dialogBadgeMutedColor];
    }];
}

- (UIImage *)chatTitleEncryptedIcon
{
    return [self imageWithKey:@"chatTitleEncrypted" generator:^UIImage *{
        return [TGPresentationAssets chatTitleEncryptedIcon:[TGPresentation navigationBarPalleteForPallete:self.pallete].titleColor];
    }];
}

- (UIImage *)chatLiveLocationIcon
{
    return [self imageWithKey:@"chatLiveLocation" generator:^UIImage *{
        return [TGPresentationAssets chatTitleLiveLocationIcon:self.pallete.navigationButtonColor active:false];
    }];
}

- (UIImage *)chatLiveLocationActiveIcon
{
    return [self imageWithKey:@"chatLiveLocationActive" generator:^UIImage *{
        return [TGPresentationAssets chatTitleLiveLocationIcon:self.pallete.navigationButtonColor active:true];
    }];
}

- (UIImage *)chatTitleMuteIcon
{
    return [self imageWithKey:@"chatTitleMute" generator:^UIImage *{
        return [TGPresentationAssets chatTitleMuteIcon:self.pallete.navigationButtonColor];
    }];
}

- (UIImage *)chatTitleUnmuteIcon
{
    return [self imageWithKey:@"chatTitleUnmute" generator:^UIImage *{
        return [TGPresentationAssets chatTitleUnmuteIcon:self.pallete.navigationButtonColor];
    }];
}

- (UIImage *)chatTitleSearchIcon
{
    return [self imageWithKey:@"chatTitleSearch" generator:^UIImage *{
        return [TGPresentationAssets chatTitleSearchIcon:self.pallete.navigationButtonColor];
    }];
}

- (UIImage *)chatTitleReportIcon
{
    return [self imageWithKey:@"chatTitleReport" generator:^UIImage *{
        return [TGPresentationAssets chatTitleReportIcon:self.pallete.navigationButtonColor];
    }];
}

- (UIImage *)chatTitleInfoIcon
{
    return [self imageWithKey:@"chatTitleInfo" generator:^UIImage *{
        return [TGPresentationAssets chatTitleInfoIcon:self.pallete.navigationButtonColor];
    }];
}

- (UIImage *)chatTitleCallIcon
{
    return [self imageWithKey:@"chatTitleCall" generator:^UIImage *{
        return [TGPresentationAssets chatTitleCallIcon:self.pallete.navigationButtonColor];
    }];
}

- (UIImage *)chatTitleGroupIcon
{
    return [self imageWithKey:@"chatTitleGroup" generator:^UIImage *{
        return [TGPresentationAssets chatTitleGroupIcon:self.pallete.navigationButtonColor];
    }];
}

- (UIImage *)chatTitleMoreIcon
{
    return [self imageWithKey:@"chatTitleMore" generator:^UIImage *{
        return [TGPresentationAssets chatTitleMoreIcon:self.pallete.navigationButtonColor];
    }];
}

- (UIImage *)chatSearchNextIcon
{
    return [self imageWithKey:@"chatSearchNext" generator:^UIImage *{
        return [TGPresentationAssets chatSearchNextIcon:self.pallete.navigationButtonColor];
    }];
}

- (UIImage *)chatSearchNextDisabledIcon
{
    return [self imageWithKey:@"chatSearchNextDisabled" generator:^UIImage *{
        return [TGPresentationAssets chatSearchNextIcon:self.pallete.navigationDisabledButtonColor];
    }];
}

- (UIImage *)chatSearchPreviousIcon
{
    return [self imageWithKey:@"chatSearchPrev" generator:^UIImage *{
        return [TGPresentationAssets chatSearchPreviousIcon:self.pallete.navigationButtonColor];
    }];
}

- (UIImage *)chatSearchPreviousDisabledIcon
{
    return [self imageWithKey:@"chatSearchPrevDisabled" generator:^UIImage *{
        return [TGPresentationAssets chatSearchPreviousIcon:self.pallete.navigationDisabledButtonColor];
    }];
}

- (UIImage *)chatSearchCalendarIcon
{
    return [self imageWithKey:@"chatSearchCalendar" generator:^UIImage *{
        return [TGPresentationAssets chatSearchCalendarIcon:self.pallete.navigationButtonColor];
    }];
}

- (UIImage *)chatSearchNameIcon
{
    return [self imageWithKey:@"chatSearchName" generator:^UIImage *{
        return [TGPresentationAssets chatSearchNameIcon:self.pallete.navigationButtonColor];
    }];
}

- (UIImage *)chatReactionsImage
{
    return [self imageWithKey:@"chatReactions" generator:^UIImage *{
        if ([TGPresentation classicTelegramStyle])
        {
            CGSize size = CGSizeMake(36.0f, 36.0f);
            UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
            [[UIColor colorWithWhite:0.0f alpha:0.4f] setFill];
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0.0f, 0.0f, size.width, size.height) cornerRadius:5.0f] fill];
            [TGPresentationAssets drawReactionsGlyphInContext:UIGraphicsGetCurrentContext() size:size color:[UIColor whiteColor]];
            UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
            UIGraphicsEndImageContext();
            return image;
        }
        UIImage *brandedImage = [TGPresentation brandedIOS6Style] ? [TGPresentation brandedIOS6ReactionsButtonImage] : nil;
        if (brandedImage != nil)
            return brandedImage;
        return [TGPresentationAssets chatReactionsButton:self.pallete.chatInputButtonColor backgroundColor:self.pallete.barBackgroundColor borderColor:self.pallete.barSeparatorColor];
    }];
}

- (UIImage *)chatMentionsImage
{
    return [self imageWithKey:@"chatMentions" generator:^UIImage *{
        if ([TGPresentation classicTelegramStyle])
        {
            CGSize size = CGSizeMake(36.0f, 36.0f);
            UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
            [[UIColor colorWithWhite:0.0f alpha:0.4f] setFill];
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0.0f, 0.0f, size.width, size.height) cornerRadius:5.0f] fill];
            UIImage *icon = TGTintedImage(TGImageNamed(@"ChatNavigateToUnseenMentionsIcon.png"), [UIColor whiteColor]);
            [icon drawAtPoint:CGPointMake(CGFloor((size.width - icon.size.width) / 2.0f), CGFloor((size.height - icon.size.height) / 2.0f))];
            UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
            UIGraphicsEndImageContext();
            return image;
        }
        UIImage *brandedImage = [TGPresentation brandedIOS6Style] ? [TGPresentation brandedIOS6ScrollButtonImageMentions:true] : nil;
        if (brandedImage != nil)
            return brandedImage;
        return [TGPresentationAssets chatMentionsButton:self.pallete.chatInputButtonColor backgroundColor:self.pallete.barBackgroundColor borderColor:self.pallete.barSeparatorColor];
    }];
}

- (UIImage *)chatDownImage
{
    return [self imageWithKey:@"chatDown" generator:^UIImage *{
        if ([TGPresentation classicTelegramStyle])
            return [TGPresentation classicIOS6ResourceImage:@"ConversationScrollDown"];
        UIImage *brandedImage = [TGPresentation brandedIOS6Style] ? [TGPresentation brandedIOS6ScrollButtonImageMentions:false] : nil;
        if (brandedImage != nil)
            return brandedImage;
        return [TGPresentationAssets chatDownButton:self.pallete.chatInputButtonColor backgroundColor:self.pallete.barBackgroundColor borderColor:self.pallete.barSeparatorColor];
    }];
}

- (UIImage *)chatBadgeImage
{
    return [self imageWithKey:@"chatBadge" generator:^UIImage *{
        UIImage *classicImage = TGPresentationClassicDialogBadge(self.pallete.accentColor);
        if (classicImage != nil)
            return classicImage;
        return [TGPresentationAssets badgeWithDiameter:22.0f color:self.pallete.accentColor border:0.0f borderColor:nil];
    }];
}

- (UIImage *)classicBubbleImageOutgoing:(bool)outgoing highlighted:(bool)highlighted tall:(bool)tall
{
    bool stretchesTallImage = tall && [UIImage instancesRespondToSelector:@selector(resizableImageWithCapInsets:resizingMode:)];
    NSString *name = [[NSString alloc] initWithFormat:@"Msg_%@%@%@", outgoing ? @"Out" : @"In", stretchesTallImage ? @"_High" : @"", highlighted ? @"_Selected" : @""];
    return [self imageWithKey:name generator:^UIImage *{
        UIColor *color = nil;
        if (outgoing)
            color = highlighted ? self.pallete.chatOutgoingHighlightedBubbleColor : self.pallete.chatOutgoingBubbleColor;
        else
            color = highlighted ? self.pallete.chatIncomingHighlightedBubbleColor : self.pallete.chatIncomingBubbleColor;
        UIImage *image = [TGPresentation classicIOS6ThemedImage:[TGPresentation classicIOS6ResourceImage:name] tintColor:color alpha:0.85f];
        if (!stretchesTallImage)
            return [image stretchableImageWithLeftCapWidth:outgoing ? 15 : 20 topCapHeight:15];
        CGFloat leftCap = outgoing ? 17.0f : 23.0f;
        return [image resizableImageWithCapInsets:UIEdgeInsetsMake(15.0f, leftCap, 15.0f, image.size.width - leftCap - 1.0f) resizingMode:UIImageResizingModeStretch];
    }];
}

- (UIImage *)classicMessageInfoBackgroundImageOutgoing:(bool)outgoing
{
    NSString *name = outgoing ? @"MessageTimestampBackground" : @"MessageTimestampBackgroundIncoming";
    return [self imageWithKey:name generator:^UIImage *{
        UIImage *image = TGPresentationClassicDialogImage(name, self.pallete.chatIncomingBubbleColor);
        return [image stretchableImageWithLeftCapWidth:(int)(image.size.width / 2.0f) topCapHeight:0];
    }];
}

- (UIImage *)classicButtonImageNamed:(NSString *)name tintColor:(UIColor *)tintColor
{
    return [self imageWithKey:name generator:^UIImage *{
        UIImage *image = TGPresentationClassicDialogImage(name, tintColor);
        return [image stretchableImageWithLeftCapWidth:(int)(image.size.width / 2.0f) topCapHeight:(int)(image.size.height / 2.0f)];
    }];
}

- (UIImage *)classicMenuRedButtonImageHighlighted:(bool)highlighted
{
    return [self classicButtonImageNamed:highlighted ? @"MenuRedButton_Highlighted" : @"MenuRedButton" tintColor:self.pallete.collectionMenuDestructiveColor];
}

- (UIImage *)classicActionButtonImageHighlighted:(bool)highlighted
{
    return [self classicButtonImageNamed:highlighted ? @"GroupedActionButton_Highlighted" : @"GroupedActionButton" tintColor:highlighted ? self.pallete.collectionMenuCellSelectionColor : self.pallete.collectionMenuCellBackgroundColor];
}

- (UIImage *)classicDeleteButtonImageHighlighted:(bool)highlighted
{
    return [self classicButtonImageNamed:highlighted ? @"ListDeleteButton_Highlighted" : @"ListDeleteButton" tintColor:self.pallete.collectionMenuDestructiveColor];
}

- (UIImage *)classicProfileAvatarOverlayImage
{
    return [self classicButtonImageNamed:@"ProfileAvatarOverlay" tintColor:nil];
}

- (UIImage *)classicProfileAvatarMaskImage
{
    return [self classicButtonImageNamed:@"AddPhotoMask" tintColor:nil];
}

- (UIImage *)classicProfileFieldBackgroundImage
{
    return [self classicButtonImageNamed:@"GroupedCellSingle" tintColor:self.pallete.isDark ? self.pallete.collectionMenuCellBackgroundColor : nil];
}

- (UIImage *)classicEditingMinusImage
{
    return [self imageWithKey:@"classicEditingMinus" generator:^UIImage *{
        UIImage *background = [TGPresentation classicIOS6ResourceImage:@"ListEditingSwitch"];
        UIImage *minus = [TGPresentation classicIOS6ResourceImage:@"ListEditingSwitchMinus"];
        if (background == nil || minus == nil)
            return [self collectionMenuMinusImage];
        UIGraphicsBeginImageContextWithOptions(background.size, false, 0.0f);
        [background drawAtPoint:CGPointZero];
        [minus drawAtPoint:CGPointMake(CGFloor((background.size.width - minus.size.width) / 2.0f), CGFloor((background.size.height - minus.size.height) / 2.0f) - 1.0f)];
        UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        return image;
    }];
}

- (UIImage *)classicBarArtworkNamed:(NSString *)name
{
    UIImage *image = [TGPresentation classicIOS6ResourceImage:name];
    return self.pallete.isDark ? [TGPresentation classicIOS6ThemedImage:image tintColor:self.pallete.barBackgroundColor alpha:0.85f] : image;
}

- (UIImage *)classicNavigationBarImageForHeight:(CGFloat)height overflow:(CGFloat)overflow
{
    overflow = CGCeil(MAX(0.0f, overflow));
    NSString *key = [[NSString alloc] initWithFormat:@"classicNavigationBar%d/%d", (int)height, (int)overflow];
    return [self imageWithKey:key generator:^UIImage *{
        UIImage *artwork = [self classicBarArtworkNamed:height < 40.0f ? @"Header_Corners_Landscape" : @"Header_Corners"];
        UIImage *shadow = [TGPresentation classicIOS6ResourceImage:@"HeaderShadow"];
        CGSize size = CGSizeMake(artwork.size.width, overflow + height + shadow.size.height);
        UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
        [[UIColor blackColor] setFill];
        UIRectFill(CGRectMake(0.0f, 0.0f, size.width, overflow + height));
        [artwork drawInRect:CGRectMake(0.0f, overflow, size.width, height)];
        [shadow drawInRect:CGRectMake(0.0f, overflow + height, size.width, shadow.size.height)];
        UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        return [image stretchableImageWithLeftCapWidth:(int)(size.width / 2.0f) topCapHeight:0];
    }];
}

- (UIImage *)classicNavigationDoneButtonImageHighlighted:(bool)highlighted landscape:(bool)landscape
{
    NSString *name = [[NSString alloc] initWithFormat:@"HeaderButton_Blue%@%@", landscape ? @"_Landscape" : @"", highlighted ? @"_Pressed" : @""];
    return [self imageWithKey:name generator:^UIImage *{
        UIImage *image = [TGPresentation classicIOS6ResourceImage:name];
        return [image stretchableImageWithLeftCapWidth:(int)(image.size.width / 2.0f) topCapHeight:0];
    }];
}

- (UIImage *)classicSearchBarImageForHeight:(CGFloat)height
{
    NSString *key = [[NSString alloc] initWithFormat:@"classicSearchBar%d", (int)height];
    return [self imageWithKey:key generator:^UIImage *{
        const CGFloat barHeight = 44.0f;
        const CGFloat statusBarHeight = 20.0f;
        UIImage *artwork = [self classicBarArtworkNamed:@"SearchBarBackground"];
        CGFloat artworkHeight = height;
        if (height >= barHeight * 2.0f + statusBarHeight)
            artworkHeight = barHeight * 2.0f;
        else if (height >= barHeight + statusBarHeight)
            artworkHeight = barHeight;
        CGSize size = CGSizeMake(artwork.size.width, height);
        UIGraphicsBeginImageContextWithOptions(size, true, 0.0f);
        [[UIColor blackColor] setFill];
        UIRectFill(CGRectMake(0.0f, 0.0f, size.width, size.height));
        [artwork drawInRect:CGRectMake(0.0f, size.height - artworkHeight, size.width, artworkHeight)];
        UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        return image;
    }];
}

- (UIImage *)classicSearchFieldImageForWidth:(CGFloat)width
{
    NSString *key = [[NSString alloc] initWithFormat:@"classicSearchField%d", (int)CGCeil(width * 2.0f)];
    return [self imageWithKey:key generator:^UIImage *{
        UIImage *artwork = [self classicBarArtworkNamed:@"SearchInputField"];
        CGSize size = CGSizeMake(MAX(width, artwork.size.width), artwork.size.height);
        UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
        OGPlatformDrawStretchableImage([artwork stretchableImageWithLeftCapWidth:(int)(artwork.size.width / 2.0f) topCapHeight:0], CGRectMake(0.0f, 0.0f, size.width, size.height), kCGBlendModeNormal);
        UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        return image;
    }];
}

- (UIImage *)classicSearchCancelImageHighlighted:(bool)highlighted
{
    NSString *name = highlighted ? @"SearchCancelButton_Pressed" : @"SearchCancelButton";
    return [self imageWithKey:name generator:^UIImage *{
        UIImage *image = [self classicBarArtworkNamed:name];
        return [image stretchableImageWithLeftCapWidth:(int)(image.size.width / 2.0f) topCapHeight:0];
    }];
}

- (UIImage *)classicEditingButtonImageDestructive:(bool)destructive highlighted:(bool)highlighted
{
    NSString *name = destructive ? @"ActionDelete_Button" : @"ActionForward_Button";
    return [self classicButtonImageNamed:highlighted ? [name stringByAppendingString:@"_Pressed"] : name tintColor:destructive ? self.pallete.destructiveColor : self.pallete.accentColor];
}

- (UIImage *)classicEditingIconImageDestructive:(bool)destructive
{
    return [TGPresentation classicIOS6ResourceImage:destructive ? @"ActionDeleteIcon" : @"ActionForwardIcon"];
}

- (UIImage *)classicRequestButtonImageDestructive:(bool)destructive highlighted:(bool)highlighted
{
    NSString *name = destructive ? @"RequestRedButton" : @"RequestGreenButton";
    return [self classicButtonImageNamed:highlighted ? [name stringByAppendingString:@"_Highlighted"] : name tintColor:destructive ? self.pallete.destructiveColor : self.pallete.accentColor];
}

- (UIImage *)classicUnreadDividerImage
{
    return [self imageWithKey:@"ConversationNewMessagesDivider" generator:^UIImage *{
        return [TGPresentationClassicDialogImage(@"ConversationNewMessagesDivider", self.pallete.chatUnreadBackgroundColor) stretchableImageWithLeftCapWidth:1 topCapHeight:0];
    }];
}

- (UIImage *)classicUnreadDividerArrowImage
{
    return [self imageWithKey:@"ConversationNewMessagesDividerArrow" generator:^UIImage *{
        return TGPresentationClassicDialogImage(@"ConversationNewMessagesDividerArrow", self.pallete.chatUnreadTextColor);
    }];
}

- (UIImage *)classicInputPanelImage
{
    return [self imageWithKey:@"ConversationInputPanel" generator:^UIImage *{
        return [TGPresentationClassicDialogImage(@"ConversationInputPanel", self.pallete.barBackgroundColor) stretchableImageWithLeftCapWidth:55 topCapHeight:21];
    }];
}

- (UIImage *)classicInputPanelBackgroundImage
{
    return [self imageWithKey:@"ConversationInputPanel_Background" generator:^UIImage *{
        return [TGPresentationClassicDialogImage(@"ConversationInputPanel_Background", self.pallete.barBackgroundColor) stretchableImageWithLeftCapWidth:0 topCapHeight:21];
    }];
}

- (UIImage *)classicInputPanelShadowImage
{
    return [self imageWithKey:@"ChatInputContainer_Shadow" generator:^UIImage *{
        return [TGPresentationClassicDialogImage(@"ChatInputContainer_Shadow", self.pallete.barSeparatorColor) stretchableImageWithLeftCapWidth:1 topCapHeight:0];
    }];
}

- (UIImage *)classicInputAttachHighlightedImage
{
    return [self imageWithKey:@"AttachBtn_Pressed" generator:^UIImage *{
        return TGPresentationClassicDialogImage(@"AttachBtn_Pressed", self.pallete.accentColor);
    }];
}

- (UIImage *)classicInputButtonImageNamed:(NSString *)name
{
    return [self imageWithKey:name generator:^UIImage *{
        UIImage *image = TGPresentationClassicDialogImage(name, self.pallete.chatInputSendButtonColor);
        return [image stretchableImageWithLeftCapWidth:(int)(image.size.width / 2.0f) topCapHeight:0];
    }];
}

- (UIImage *)classicInputSendImage
{
    return [self classicInputButtonImageNamed:@"SendButton"];
}

- (UIImage *)classicInputSendHighlightedImage
{
    return [self classicInputButtonImageNamed:@"SendButton_Pressed"];
}

- (UIImage *)classicInputButtonImageWithGlyph:(UIImage *)glyph
{
    UIImage *background = [self classicInputSendImage];
    CGSize size = CGSizeMake(62.0f, background.size.height);
    CGFloat factor = MIN(1.0f, (size.height - 6.0f) / MAX(1.0f, glyph.size.height));
    CGSize glyphSize = CGSizeMake(CGFloor(glyph.size.width * factor), CGFloor(glyph.size.height * factor));
    CGRect glyphFrame = CGRectMake(CGFloor((size.width - glyphSize.width) / 2.0f), CGFloor((size.height - glyphSize.height) / 2.0f), glyphSize.width, glyphSize.height);
    
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    OGPlatformDrawStretchableImage(background, CGRectMake(0.0f, 0.0f, size.width, size.height), kCGBlendModeNormal);
    CGContextSetShadowWithColor(UIGraphicsGetCurrentContext(), CGSizeMake(0.0f, -1.0f), 0.0f, [UIColor colorWithWhite:0.0f alpha:0.2f].CGColor);
    [TGTintedImage(glyph, [UIColor whiteColor]) drawInRect:glyphFrame];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (UIImage *)classicInputMicrophoneImage
{
    return [self imageWithKey:@"classicInputMicrophone" generator:^UIImage *{
        return [self classicInputButtonImageWithGlyph:[self chatInputMicrophoneIcon]];
    }];
}

- (UIImage *)classicInputVideoMessageImage
{
    return [self imageWithKey:@"classicInputVideoMessage" generator:^UIImage *{
        return [self classicInputButtonImageWithGlyph:[self chatInputVideoMessageIcon]];
    }];
}

- (UIImage *)classicPhotoFrameImage
{
    return [self imageWithKey:@"AttachmentPhotoBubble" generator:^UIImage *{
        UIImage *image = [TGPresentation classicIOS6ResourceImage:@"AttachmentPhotoBubble"];
        return [image stretchableImageWithLeftCapWidth:(int)(image.size.width / 2.0f) topCapHeight:(int)(image.size.height / 2.0f)];
    }];
}

- (UIImage *)chatBubbleIncomingFullImage
{
    return [self imageWithKey:@"chatBubbleIncomingFull" generator:^UIImage *{
        if ([TGPresentation brandedIOS6Style])
            return [TGPresentation brandedIOS6BubbleImageOutgoing:false highlighted:false];
        return [TGPresentationAssets chatBubbleImage:self.pallete.chatIncomingBubbleColor borderColor:self.pallete.chatIncomingBubbleBorderColor outgoing:false hasTail:true radius:_bubbleRadius];
    }];
}

- (UIImage *)chatBubbleIncomingFullHighlightedImage
{
    if ([TGPresentation brandedIOS6Style])
        return [TGPresentation brandedIOS6BubbleImageOutgoing:false highlighted:true];
    return [self imageWithKey:@"chatBubbleIncomingFullHighlighted" generator:^UIImage *{
        return [TGPresentationAssets chatBubbleImage:self.pallete.chatIncomingHighlightedBubbleColor borderColor:self.pallete.chatIncomingHighlightedBubbleBorderColor outgoing:false hasTail:true radius:_bubbleRadius];
    }];
}

- (UIImage *)chatBubbleIncomingPartialImage
{
    return [self imageWithKey:@"chatBubbleIncomingPartial" generator:^UIImage *{
        if ([TGPresentation brandedIOS6Style])
            return [TGPresentation brandedIOS6BubbleImageOutgoing:false highlighted:false];
        return [TGPresentationAssets chatBubbleImage:self.pallete.chatIncomingBubbleColor borderColor:self.pallete.chatIncomingBubbleBorderColor outgoing:false hasTail:false radius:_bubbleRadius];
    }];
}

- (UIImage *)chatBubbleIncomingPartialHighlightedImage
{
    if ([TGPresentation brandedIOS6Style])
        return [TGPresentation brandedIOS6BubbleImageOutgoing:false highlighted:true];
    return [self imageWithKey:@"chatBubbleIncomingPartialHighlighted" generator:^UIImage *{
        return [TGPresentationAssets chatBubbleImage:self.pallete.chatIncomingHighlightedBubbleColor borderColor:self.pallete.chatIncomingHighlightedBubbleBorderColor outgoing:false hasTail:false radius:_bubbleRadius];
    }];
}

- (UIImage *)chatBubbleOutgoingFullImage
{
    return [self imageWithKey:@"chatBubbleOutgoingFull" generator:^UIImage *{
        if ([TGPresentation brandedIOS6Style])
            return [TGPresentation brandedIOS6BubbleImageOutgoing:true highlighted:false];
        return [TGPresentationAssets chatBubbleImage:self.pallete.chatOutgoingBubbleColor borderColor:self.pallete.chatOutgoingBubbleBorderColor outgoing:true hasTail:true radius:_bubbleRadius];
    }];
}

- (UIImage *)chatBubbleOutgoingFullHighlightedImage
{
    if ([TGPresentation brandedIOS6Style])
        return [TGPresentation brandedIOS6BubbleImageOutgoing:true highlighted:true];
    return [self imageWithKey:@"chatBubbleOutgoingFullHighlighted" generator:^UIImage *{
        return [TGPresentationAssets chatBubbleImage:self.pallete.chatOutgoingHighlightedBubbleColor borderColor:self.pallete.chatOutgoingHighlightedBubbleBorderColor outgoing:true hasTail:true radius:_bubbleRadius];
    }];
}

- (UIImage *)chatBubbleOutgoingPartialImage
{
    return [self imageWithKey:@"chatBubbleOutgoingPartial" generator:^UIImage *{
        if ([TGPresentation brandedIOS6Style])
            return [TGPresentation brandedIOS6BubbleImageOutgoing:true highlighted:false];
        return [TGPresentationAssets chatBubbleImage:self.pallete.chatOutgoingBubbleColor borderColor:self.pallete.chatOutgoingBubbleBorderColor outgoing:true hasTail:false radius:_bubbleRadius];
    }];
}

- (UIImage *)chatBubbleOutgoingPartialHighlightedImage
{
    if ([TGPresentation brandedIOS6Style])
        return [TGPresentation brandedIOS6BubbleImageOutgoing:true highlighted:true];
    return [self imageWithKey:@"chatBubbleOutgoingPartialHighlighted" generator:^UIImage *{
        return [TGPresentationAssets chatBubbleImage:self.pallete.chatOutgoingHighlightedBubbleColor borderColor:self.pallete.chatOutgoingHighlightedBubbleBorderColor outgoing:true hasTail:false radius:_bubbleRadius];
    }];
}

- (UIImage *)chatPlaceholderBackground
{
    if (self.pallete.chatSystemBackgroundColor == nil) {
        static UIImage *backgroundImage = nil;
        static int backgroundColor = -1;
        
        if (backgroundColor == -1 || backgroundColor != [[TGWallpaperManager instance] currentWallpaperInfo].tintColor)
        {
            backgroundColor = [[TGWallpaperManager instance] currentWallpaperInfo].tintColor;
            
            UIGraphicsBeginImageContextWithOptions(CGSizeMake(30.0f, 30.0f), false, 0.0f);
            CGContextRef context = UIGraphicsGetCurrentContext();
            CGContextSetFillColorWithColor(context, UIColorRGBA(backgroundColor, 0.35f).CGColor);
            CGContextFillEllipseInRect(context, CGRectMake(0.0f, 0.0f, 30.0f, 30.0f));
            backgroundImage = [UIGraphicsGetImageFromCurrentImageContext() stretchableImageWithLeftCapWidth:15 topCapHeight:15];
            UIGraphicsEndImageContext();
        }
        return backgroundImage;
    } else {
        return [self imageWithKey:@"chatPlaceholderBackground" generator:^UIImage *{
            return [TGPresentationAssets chatPlaceholderBackgroundImage:self.pallete.chatSystemBackgroundColor];
        }];
    }
}

- (UIImage *)chatUnreadBackground
{
    return [self imageWithKey:@"chatUnreadBackground" generator:^UIImage *{
        return [TGPresentationAssets chatUnreadBackgroundImage:self.pallete.chatUnreadBackgroundColor borderColor:self.pallete.chatUnreadBorderColor];
    }];
}

- (UIImage *)chatSystemBackground
{
    if ([TGPresentation classicTelegramArtworkStyle])
    {
        return [self imageWithKey:@"SystemMessageBackground" generator:^UIImage *{
            UIImage *image = [TGPresentation classicIOS6ResourceImage:@"SystemMessageBackground"];
            return [image stretchableImageWithLeftCapWidth:(int)(image.size.width / 2.0f) topCapHeight:(int)(image.size.height / 2.0f)];
        }];
    }
    if (self.pallete.chatSystemBackgroundColor == nil) {
        return [[TGTelegraphConversationMessageAssetsSource instance] systemMessageBackground];
    } else {
        return [self imageWithKey:@"chatSystemBackground" generator:^UIImage *{
            return [TGPresentationAssets chatSystemBackgroundImage:self.pallete.chatSystemBackgroundColor];
        }];
    }
}

- (UIImage *)chatReplyBackground
{
    if (self.pallete.chatSystemBackgroundColor == nil) {
        return [[TGTelegraphConversationMessageAssetsSource instance] systemReplyBackground];
    } else {
        return [self imageWithKey:@"chatReplyBackground" generator:^UIImage *{
            return [TGPresentationAssets chatReplyBackgroundImage:[TGPresentation messagesStyle] ? self.pallete.chatIncomingBubbleColor : self.pallete.chatSystemBackgroundColor];
        }];
    }
}

- (UIImage *)chatActionShareImage
{
    if (self.pallete.chatActionBackgroundColor == nil) {
        return [[TGTelegraphConversationMessageAssetsSource instance] systemShareButton];
    } else {
        return [self imageWithKey:@"chatActionShare" generator:^UIImage *{
            return [TGPresentationAssets chatActionShareImage:self.pallete.chatActionIconColor backgroundColor:self.pallete.chatActionBackgroundColor borderColor:self.pallete.chatActionBorderColor];
        }];
    }
}

- (UIImage *)chatActionReplyImage
{
    if (self.pallete.chatActionBackgroundColor == nil) {
        return [[TGTelegraphConversationMessageAssetsSource instance] systemSwipeReplyIcon];
    } else {
        return [self imageWithKey:@"chatActionReply" generator:^UIImage *{
            return [TGPresentationAssets chatActionReplyImage:self.pallete.chatActionIconColor backgroundColor:self.pallete.chatActionBackgroundColor borderColor:self.pallete.chatActionBorderColor];
        }];
    }
}

- (UIImage *)chatActionGoToImage
{
    if (self.pallete.chatActionBackgroundColor == nil) {
        return [[TGTelegraphConversationMessageAssetsSource instance] systemGoToButton];
    } else {
        return [self imageWithKey:@"chatActionGoTo" generator:^UIImage *{
            return [TGPresentationAssets chatActionGoToImage:self.pallete.chatActionIconColor backgroundColor:self.pallete.chatActionBackgroundColor borderColor:self.pallete.chatActionBorderColor];
        }];
    }
}

- (UIImage *)chatReplyButtonBackgroundImage
{
    if (self.pallete.chatReplyButtonBackgroundColor == nil) {
        return [[TGTelegraphConversationMessageAssetsSource instance] systemReplyButton];
    } else {
        return [self imageWithKey:@"chatReplyButtonBackground" generator:^UIImage *{
            return [TGPresentationAssets chatReplyButtonImage:self.pallete.chatReplyButtonBackgroundColor borderColor:self.pallete.chatReplyButtonBorderColor];
        }];
    }
}

- (UIImage *)chatReplyButtonHighlightedBackgroundImage
{
    if (self.pallete.chatReplyButtonBackgroundColor == nil) {
        return [[TGTelegraphConversationMessageAssetsSource instance] systemReplyHighlightedButton];
    } else {
        return [self imageWithKey:@"chatReplyButtonHighlightedBackground" generator:^UIImage *{
            return [TGPresentationAssets chatReplyButtonImage:self.pallete.chatReplyButtonHighlightedBackgroundColor borderColor:self.pallete.chatReplyButtonHighlightedBorderColor];
        }];
    }
}

- (UIImage *)chatReplyButtonBackgroundImageRoundingBottomLeft:(bool)bottomLeft bottomRight:(bool)bottomRight highlighted:(bool)highlighted
{
    UIColor *color = highlighted ? self.pallete.chatReplyButtonHighlightedBackgroundColor : self.pallete.chatReplyButtonBackgroundColor;
    UIColor *borderColor = highlighted ? self.pallete.chatReplyButtonHighlightedBorderColor : self.pallete.chatReplyButtonBorderColor;
    NSString *key = [NSString stringWithFormat:@"chatReplyButton/%d/%d/%d", bottomLeft, bottomRight, highlighted];
    if (self.pallete.chatReplyButtonBackgroundColor == nil)
    {
        TGTelegraphConversationMessageAssetsSource *source = [TGTelegraphConversationMessageAssetsSource instance];
        color = UIColorRGBA(source.monochromeColor, source.systemAlpha * (highlighted ? 0.8f : 1.0f));
        borderColor = nil;
        key = [key stringByAppendingFormat:@"/%x/%f", source.monochromeColor, source.systemAlpha];
    }
    CGFloat bubbleRadius = [TGPresentationAssets defaultChatBubbleRadius];
    if (_bubbleRadius >= 0)
        bubbleRadius = MIN(bubbleRadius, (CGFloat)_bubbleRadius);
    CGFloat buttonRadius = MIN(6.0f, bubbleRadius);
    return [self imageWithKey:key generator:^UIImage *{
        return [TGPresentationAssets chatReplyButtonImage:color borderColor:borderColor radius:buttonRadius bottomLeftRadius:bottomLeft ? bubbleRadius : buttonRadius bottomRightRadius:bottomRight ? bubbleRadius : buttonRadius];
    }];
}

- (UIImage *)chatReplyButtonUrlIcon
{
    return [self imageWithKey:@"chatReplyUrl" generator:^UIImage *{
        return [TGPresentationAssets chatReplyButtonUrlIcon:self.pallete.chatReplyButtonIconColor];
    }];
}

- (UIImage *)chatReplyButtonWebAppIcon
{
    return [self imageWithKey:@"chatReplyWebApp" generator:^UIImage *{
        return [TGPresentationAssets chatReplyButtonWebAppIcon:self.pallete.chatReplyButtonIconColor];
    }];
}

- (UIImage *)chatReplyButtonCopyIcon
{
    return [self imageWithKey:@"chatReplyCopy" generator:^UIImage *{
        return [TGPresentationAssets chatReplyButtonCopyIcon:self.pallete.chatReplyButtonIconColor];
    }];
}

- (UIImage *)chatReplyButtonPhoneIcon
{
    return [self imageWithKey:@"chatReplyPhone" generator:^UIImage *{
        return [TGPresentationAssets chatReplyButtonPhoneIcon:self.pallete.chatReplyButtonIconColor];
    }];
}

- (UIImage *)chatReplyButtonLocationIcon
{
    return [self imageWithKey:@"chatReplyLocation" generator:^UIImage *{
        return [TGPresentationAssets chatReplyButtonLocationIcon:self.pallete.chatReplyButtonIconColor];
    }];
}

- (UIImage *)chatReplyButtonSwitchInlineIcon
{
    return [self imageWithKey:@"chatReplySwitchInline" generator:^UIImage *{
        return [TGPresentationAssets chatReplyButtonSwitchInlineIcon:self.pallete.chatReplyButtonIconColor];
    }];
}

- (UIImage *)chatReplyButtonActionIcon
{
    return [self imageWithKey:@"chatReplyAction" generator:^UIImage *{
        return [TGPresentationAssets chatReplyButtonActionIcon:self.pallete.chatReplyButtonIconColor];
    }];
}

- (UIImage *)chatRoundMessageBackgroundImage
{
    return [self imageWithKey:@"chatRoundMessage" generator:^UIImage *{
        return [TGPresentationAssets chatRoundMessageBackgroundImage:self.pallete.chatRoundMessageBackgroundColor borderColor:self.pallete.chatRoundMessageBorderColor];
    }];
}

- (UIImage *)chatClockFrameIconIncoming
{
    return [self imageWithKey:@"chatClockFrameIncoming" generator:^UIImage *{
        return TGPresentationClassicDialogImage(@"ClockFrame", self.pallete.chatIncomingSubtextColor) ?: [TGPresentationAssets chatClockFrameIcon:self.pallete.chatIncomingSubtextColor];
    }];
}

- (UIImage *)chatClockFrameIconOutgoing
{
    return [self imageWithKey:@"chatClockFrameOutgoing" generator:^UIImage *{
        return TGPresentationClassicDialogImage(@"ClockFrame", self.pallete.chatChecksColor) ?: [TGPresentationAssets chatClockFrameIcon:self.pallete.chatChecksColor];
    }];
}

- (UIImage *)chatClockFrameIconMedia
{
    return [self imageWithKey:@"chatClockFrameMedia" generator:^UIImage *{
        return TGPresentationClassicDialogImage(@"ClockWhiteFrame", self.pallete.chatChecksMediaColor) ?: [TGPresentationAssets chatClockFrameIcon:self.pallete.chatChecksMediaColor];
    }];
}

- (UIImage *)chatClockHourIconIncoming
{
    return [self imageWithKey:@"chatClockHourIncoming" generator:^UIImage *{
        return TGPresentationClassicDialogImage(@"ClockHour", self.pallete.chatIncomingSubtextColor) ?: [TGPresentationAssets chatClockHourIcon:self.pallete.chatIncomingSubtextColor];
    }];
}

- (UIImage *)chatClockHourIconOutgoing
{
    return [self imageWithKey:@"chatClockHourOutgoing" generator:^UIImage *{
        return TGPresentationClassicDialogImage(@"ClockHour", self.pallete.chatChecksColor) ?: [TGPresentationAssets chatClockHourIcon:self.pallete.chatChecksColor];
    }];
}

- (UIImage *)chatClockHourIconMedia
{
    return [self imageWithKey:@"chatClockHourMedia" generator:^UIImage *{
        return TGPresentationClassicDialogImage(@"ClockWhiteHour", self.pallete.chatChecksMediaColor) ?: [TGPresentationAssets chatClockHourIcon:self.pallete.chatChecksMediaColor];
    }];
}

- (UIImage *)chatClockMinuteIconIncoming
{
    return [self imageWithKey:@"chatClockMinuteIncoming" generator:^UIImage *{
        return TGPresentationClassicDialogImage(@"ClockMin", self.pallete.chatIncomingSubtextColor) ?: [TGPresentationAssets chatClockMinuteIcon:self.pallete.chatIncomingSubtextColor];
    }];
}

- (UIImage *)chatClockMinuteIconOutgoing
{
    return [self imageWithKey:@"chatClockMinuteOutgoing" generator:^UIImage *{
        return TGPresentationClassicDialogImage(@"ClockMin", self.pallete.chatChecksColor) ?: [TGPresentationAssets chatClockMinuteIcon:self.pallete.chatChecksColor];
    }];
}

- (UIImage *)chatClockMinuteIconMedia
{
    return [self imageWithKey:@"chatClockMinuteMedia" generator:^UIImage *{
        return TGPresentationClassicDialogImage(@"ClockWhiteMin", self.pallete.chatChecksMediaColor) ?: [TGPresentationAssets chatClockMinuteIcon:self.pallete.chatChecksMediaColor];
    }];
}

- (UIImage *)chatUnsentIcon
{
    if ([TGPresentation glossyMessagesStyle])
        return [TGGlossyMessagesStyle failureButtonImage];
    return [self imageWithKey:@"chatUnsent" generator:^UIImage *{
        return TGPresentationClassicUnsentBadge(self.pallete.destructiveColor) ?: [TGPresentationAssets chatUnsentMessageIcon:self.pallete.destructiveColor color:self.pallete.accentContrastColor];
    }];
}

- (UIImage *)chatDeliveredIcon
{
    return [self imageWithKey:@"chatDelivered" generator:^UIImage *{
        return TGPresentationClassicDialogImage(@"MessageCheckFull", self.pallete.chatChecksColor) ?: [TGPresentationAssets chatDeliveredMessageIcon:self.pallete.chatChecksColor];
    }];
}

- (UIImage *)chatDeliveredIconMedia
{
    return [self imageWithKey:@"chatDeliveredMedia" generator:^UIImage *{
        return [TGPresentationAssets chatDeliveredMessageIcon:self.pallete.chatChecksMediaColor];
    }];
}

- (UIImage *)chatDeliveredIconSticker
{
    return [self imageWithKey:@"chatDeliveredSticker" generator:^UIImage *{
        return [TGPresentationAssets chatDeliveredMessageIcon:self.pallete.chatSystemTextColor];
    }];
}

- (UIImage *)chatReadIcon
{
    return [self imageWithKey:@"chatRead" generator:^UIImage *{
        return TGPresentationClassicDialogImage(@"MessageCheckHalf", self.pallete.chatChecksColor) ?: [TGPresentationAssets chatReadMessageIcon:self.pallete.chatChecksColor];
    }];
}

- (UIImage *)chatReadIconMedia
{
    return [self imageWithKey:@"chatReadMedia" generator:^UIImage *{
        return [TGPresentationAssets chatReadMessageIcon:self.pallete.chatChecksMediaColor];
    }];
}

- (UIImage *)chatReadIconSticker
{
    return [self imageWithKey:@"chatReadSticker" generator:^UIImage *{
        return [TGPresentationAssets chatReadMessageIcon:self.pallete.chatSystemTextColor];
    }];
}

- (UIImage *)chatIncomingMessageViewsIcon
{
    return [self imageWithKey:@"chatMessageViewsIncoming" generator:^UIImage *{
        if ([TGPresentation brandedIOS6Style])
            return [TGPresentation brandedIOS6MessageViewsIconWithColor:self.pallete.chatIncomingDateColor];
        return [TGPresentationAssets chatMessageViewsIcon:self.pallete.chatIncomingDateColor];
    }];
}

- (UIImage *)chatOutgoingMessageViewsIcon
{
    return [self imageWithKey:@"chatMessageViewsOutgoing" generator:^UIImage *{
        if ([TGPresentation brandedIOS6Style])
            return [TGPresentation brandedIOS6MessageViewsIconWithColor:self.pallete.chatOutgoingDateColor];
        return [TGPresentationAssets chatMessageViewsIcon:self.pallete.chatOutgoingDateColor];
    }];
}

- (UIImage *)chatMediaMessageViewsIcon
{
    return [self imageWithKey:@"chatMessageViewsMedia" generator:^UIImage *{
        if ([TGPresentation brandedIOS6Style])
            return [TGPresentation brandedIOS6MessageViewsIconWithColor:self.pallete.chatChecksMediaColor];
        return [TGPresentationAssets chatMessageViewsIcon:self.pallete.chatChecksMediaColor];
    }];
}

- (UIImage *)chatStickerMessageViewsIcon
{
    return [self imageWithKey:@"chatMessageViewsSticker" generator:^UIImage *{
        if ([TGPresentation brandedIOS6Style])
            return [TGPresentation brandedIOS6MessageViewsIconWithColor:self.pallete.chatSystemTextColor];
        return [TGPresentationAssets chatMessageViewsIcon:self.pallete.chatSystemTextColor];
    }];
}

- (UIImage *)chatInputFieldImage
{
    return [self imageWithKey:@"chatField" generator:^UIImage *{
        if ([TGPresentation messagesStyle])
            return [TGPresentationAssets messagesInputFieldBackground:self.pallete.chatInputBackgroundColor borderColor:self.pallete.chatInputBorderColor];
        return [TGPresentationAssets inputPanelFieldBackground:self.pallete.chatInputBackgroundColor borderColor:self.pallete.chatInputBorderColor];
    }];
}

- (UIImage *)chatInputAttachIcon
{
    return [self imageWithKey:@"chatAttach" generator:^UIImage *{
        if ([TGPresentation classicTelegramStyle])
            return TGPresentationClassicDialogImage(@"AttachBtn", self.pallete.accentColor);
        if ([TGPresentation brandedIOS6Style])
            return [TGPresentation brandedIOS6InputButtonImageWithGlyph:TGBrandedIOS6InputGlyphAttach accentColor:nil];
        if ([TGPresentation glossyMessagesStyle])
            return [TGGlossyMessagesStyle photoButtonImage];
        if ([TGPresentation messagesStyle])
            return [TGPresentationAssets messagesInputPhotoIcon:self.pallete.chatInputButtonColor];
        return [TGPresentationAssets inputPanelAttachIcon:self.pallete.chatInputButtonColor accentColor:nil];
    }];
}

- (UIImage *)chatInputAttachEditIcon
{
    return [self imageWithKey:@"chatAttachEdit" generator:^UIImage *{
        if ([TGPresentation brandedIOS6Style])
            return [TGPresentation brandedIOS6InputButtonImageWithGlyph:TGBrandedIOS6InputGlyphAttachEdit accentColor:self.pallete.chatInputSendButtonColor];
        if ([TGPresentation glossyMessagesStyle])
            return [TGGlossyMessagesStyle photoButtonImage];
        if ([TGPresentation messagesStyle])
            return [TGPresentationAssets messagesInputPhotoIcon:self.pallete.chatInputSendButtonColor];
        return [TGPresentationAssets inputPanelAttachIcon:self.pallete.chatInputButtonColor accentColor:self.pallete.chatInputSendButtonColor];
    }];
}

- (UIImage *)chatInputSendIcon
{
    return [self imageWithKey:@"chatSend" generator:^UIImage *{
        if ([TGPresentation brandedIOS6Style])
            return [TGPresentation brandedIOS6InputButtonImageWithGlyph:TGBrandedIOS6InputGlyphSend accentColor:nil];
        return [TGPresentationAssets inputPanelSendIcon:self.pallete.chatInputSendButtonColor color:self.pallete.chatInputSendButtonIconColor];
    }];
}

- (UIImage *)chatInputConfirmIcon
{
    return [self imageWithKey:@"chatConfirm" generator:^UIImage *{
        if ([TGPresentation brandedIOS6Style])
            return [TGPresentation brandedIOS6InputButtonImageWithGlyph:TGBrandedIOS6InputGlyphConfirm accentColor:nil];
        return [TGPresentationAssets inputPanelConfirmIcon:self.pallete.chatInputSendButtonColor color:self.pallete.chatInputSendButtonIconColor];
    }];
}

- (UIImage *)chatInputMicrophoneIcon
{
    return [self imageWithKey:@"chatMic" generator:^UIImage *{
        return [TGPresentationAssets inputPanelMicrophoneIcon:self.pallete.chatInputButtonColor];
    }];
}

- (UIImage *)chatInputVideoMessageIcon
{
    if ([TGPresentation messagesStyle] && ![TGPresentation glossyMessagesStyle])
    {
        return [self imageWithKey:@"chatVMMessagesGlyph" generator:^UIImage *{
            return [TGPresentationAssets messagesVideoMessageGlyph:self.pallete.chatInputButtonColor];
        }];
    }
    return [self imageWithKey:@"chatVM" generator:^UIImage *{
        return [TGPresentationAssets inputPanelVideoMessageIcon:self.pallete.chatInputButtonColor];
    }];
}

- (UIImage *)chatInputMicrophoneButtonIcon
{
    if ([TGPresentation messagesStyle])
    {
        return [self imageWithKey:@"chatMicMessages" generator:^UIImage *{
            return [TGPresentationAssets messagesInputMicrophoneIcon:self.pallete.chatInputButtonColor];
        }];
    }
    if (![TGPresentation brandedIOS6Style])
        return [self chatInputMicrophoneIcon];
    return [self imageWithKey:@"chatMicButton" generator:^UIImage *{
        return [TGPresentation brandedIOS6InputButtonImageWithGlyph:TGBrandedIOS6InputGlyphMicrophone accentColor:nil];
    }];
}

- (UIImage *)chatInputVideoMessageButtonIcon
{
    if ([TGPresentation messagesStyle])
    {
        return [self imageWithKey:@"chatVMMessages" generator:^UIImage *{
            return [TGPresentationAssets messagesInputVideoMessageIcon:self.pallete.chatInputButtonColor];
        }];
    }
    if (![TGPresentation brandedIOS6Style])
        return [self chatInputVideoMessageIcon];
    return [self imageWithKey:@"chatVMButton" generator:^UIImage *{
        return [TGPresentation brandedIOS6InputButtonImageWithGlyph:TGBrandedIOS6InputGlyphVideoMessage accentColor:nil];
    }];
}

- (UIImage *)chatInputArrowIcon
{
    return [self imageWithKey:@"chatArrow" generator:^UIImage *{
        return [TGPresentationAssets inputPanelArrowIcon:self.pallete.chatInputButtonColor];
    }];
}

- (UIImage *)chatInputStickersIcon
{
    return [self imageWithKey:@"chatStickers" generator:^UIImage *{
        return [TGPresentationAssets inputPanelStickersIcon:self.pallete.chatInputFieldButtonColor];
    }];
}

- (UIImage *)chatInputKeyboardIcon
{
    return [self imageWithKey:@"chatKeyboard" generator:^UIImage *{
        return [TGPresentationAssets inputPanelKeyboardIcon:self.pallete.chatInputFieldButtonColor];
    }];
}

- (UIImage *)chatInputCommandsIcon
{
    return [self imageWithKey:@"chatCommands" generator:^UIImage *{
        return [TGPresentationAssets inputPanelCommandsIcon:self.pallete.chatInputFieldButtonColor];
    }];
}

- (UIImage *)chatInputBotKeyboardIcon
{
    return [self imageWithKey:@"chatBotKeyboard" generator:^UIImage *{
        return [TGPresentationAssets inputPanelBotKeyboardIcon:self.pallete.chatInputFieldButtonColor];
    }];
}

- (UIImage *)chatInputBroadcastIcon
{
    return [self imageWithKey:@"chatBroadcast" generator:^UIImage *{
        return [TGPresentationAssets inputPanelBroadcastIcon:self.pallete.chatInputFieldButtonColor active:false];
    }];
}

- (UIImage *)chatInputBroadcastActiveIcon
{
    return [self imageWithKey:@"chatBroadcastActive" generator:^UIImage *{
        return [TGPresentationAssets inputPanelBroadcastIcon:self.pallete.chatInputFieldButtonColor active:true];
    }];
}

- (UIImage *)chatInputTimerIcon
{
    return [self imageWithKey:@"chatTimer" generator:^UIImage *{
        return [TGPresentationAssets inputPanelTimerIcon:self.pallete.chatInputFieldButtonColor];
    }];
}

- (UIImage *)chatInputClearIcon
{
    return [self imageWithKey:@"chatClear" generator:^UIImage *{
        return [TGPresentationAssets inputPanelClearIcon:self.pallete.chatInputFieldButtonColor color:self.pallete.chatInputBackgroundColor];
    }];
}

- (UIImage *)chatBotResultPlaceholderImage
{
    return [self imageWithKey:@"chatBotResultPlaceholder" generator:^UIImage *{
        return [TGPresentationAssets imageWithColor:self.pallete.chatBotResultPlaceholderColor border:0.0f borderColor:nil];
    }];
}

- (UIImage *)replyCloseIcon
{
    return [self imageWithKey:@"replyClose" generator:^UIImage *{
        return [TGPresentationAssets replyCloseIcon:self.pallete.secondaryTextColor];
    }];
}

- (UIImage *)pinCloseIcon
{
    return [self imageWithKey:@"pinClose" generator:^UIImage *{
        return [TGPresentationAssets pinCloseIcon:self.pallete.secondaryTextColor];
    }];
}

- (UIImage *)navigationPanelCloseIcon
{
    if (![TGPresentation glossyMessagesStyle])
        return [self pinCloseIcon];
    return [self imageWithKey:@"navigationPanelClose" generator:^UIImage *{
        return [TGPresentationAssets pinCloseIcon:self.pallete.navigationSubtitleColor];
    }];
}

- (UIColor *)segmentedControlColor
{
    return [TGPresentation glossyMessagesStyle] ? [TGGlossyMessagesStyle navigationSegmentColor] : self.pallete.navigationButtonColor;
}

- (UIImage *)chatStickersGifIcon
{
    return [self imageWithKey:@"stickersGif" generator:^UIImage *{
        return [TGPresentationAssets stickersGifIcon:self.pallete.chatInputButtonColor];
    }];
}

- (UIImage *)chatStickersTrendingIcon
{
    return [self imageWithKey:@"stickersTrending" generator:^UIImage *{
        return [TGPresentationAssets stickersTrendingIcon:self.pallete.chatInputButtonColor];
    }];
}

- (UIImage *)chatStickersRecentIcon
{
    return [self imageWithKey:@"stickersRecent" generator:^UIImage *{
        return [TGPresentationAssets stickersRecentIcon:self.pallete.chatInputButtonColor];
    }];
}

- (UIImage *)chatStickersFavoritesIcon
{
    return [self imageWithKey:@"stickersFavorites" generator:^UIImage *{
        return [TGPresentationAssets stickersFavoritesIcon:self.pallete.chatInputButtonColor];
    }];
}

- (UIImage *)chatStickersSettingsIcon
{
    return [self imageWithKey:@"stickersSettings" generator:^UIImage *{
        return [TGPresentationAssets stickersSettingsIcon:self.pallete.chatInputButtonColor];
    }];
}

- (UIImage *)chatStickersCustomEmojiIcon
{
    return [self imageWithKey:@"stickersCustomEmoji" generator:^UIImage *{
        return [TGPresentationAssets stickersCustomEmojiIcon:self.pallete.chatInputButtonColor];
    }];
}

- (UIImage *)chatStickersCreateStickerIcon
{
    return [self imageWithKey:@"stickersCreateSticker" generator:^UIImage *{
        return TGStickerKeyboardCreateStickerIcon(self.pallete.chatInputButtonColor);
    }];
}

- (UIImage *)chatStickersBadge
{
    return [self imageWithKey:@"stickersBadge" generator:^UIImage *{
        return [TGPresentationAssets badgeWithDiameter:16.0f color:self.pallete.chatStickersBadgeColor border:0.0f borderColor:nil];
    }];
}

- (UIImage *)chatStickersGroupButton
{
    return [self imageWithKey:@"stickersGroup" generator:^UIImage *{
        return [TGPresentationAssets stickersHollowButton:self.pallete.accentColor radius:6.0f];
    }];
}

- (UIImage *)chatStickersAddButton
{
    return [self imageWithKey:@"stickersAdd" generator:^UIImage *{
        return [TGPresentationAssets stickersHollowButton:self.pallete.accentColor radius:4.0f];
    }];
}

- (UIImage *)chatStickersPlaceholderImage
{
    return [self imageWithKey:@"stickersPlaceholder" generator:^UIImage *{
        return [TGPresentationAssets stickersPlaceholderImage:self.pallete.chatInputButtonColor];
    }];
}

- (UIImage *)chatCommandsKeyboardButtonImage
{
    return [self imageWithKey:@"commandsButton" generator:^UIImage *{
        return [TGPresentationAssets commandsButtonImage:self.pallete.chatInputBotKeyboardButtonColor shadowColor:self.pallete.chatInputBotKeyboardButtonShadowColor];
    }];
}

- (UIImage *)chatCommandsKeyboardHighlightedButtonImage
{
    return [self imageWithKey:@"commandsButtonHighlighted" generator:^UIImage *{
        return [TGPresentationAssets commandsButtonImage:self.pallete.chatInputBotKeyboardButtonHighlightedColor shadowColor:self.pallete.chatInputBotKeyboardButtonShadowColor];
    }];
}

- (UIImage *)chatEditDeleteIcon
{
    return [self imageWithKey:@"chatEditDelete" generator:^UIImage *{
        return [TGPresentationAssets chatDeleteIcon:self.pallete.navigationButtonColor];
    }];
}

- (UIImage *)chatEditDeleteDisabledIcon
{
    return [self imageWithKey:@"chatEditDeleteDisabled" generator:^UIImage *{
        return [TGPresentationAssets chatDeleteIcon:self.pallete.navigationDisabledButtonColor];
    }];
}

- (UIImage *)chatEditShareIcon
{
    return [self imageWithKey:@"chatEditShare" generator:^UIImage *{
        return [TGPresentationAssets chatShareIcon:self.pallete.navigationButtonColor];
    }];
}

- (UIImage *)chatEditShareDisabledIcon
{
    return [self imageWithKey:@"chatEditShareDisabled" generator:^UIImage *{
        return [TGPresentationAssets chatShareIcon:self.pallete.navigationDisabledButtonColor];
    }];
}

- (UIImage *)chatEditForwardIcon
{
    return [self imageWithKey:@"chatEditForward" generator:^UIImage *{
        return [TGPresentationAssets chatForwardIcon:self.pallete.navigationButtonColor];
    }];
}

- (UIImage *)chatEditForwardDisabledIcon
{
    return [self imageWithKey:@"chatEditForwardDisabled" generator:^UIImage *{
        return [TGPresentationAssets chatForwardIcon:self.pallete.navigationDisabledButtonColor];
    }];
}

- (UIImage *)chatCallIconIncoming
{
    return [self imageWithKey:@"chatCallIn" generator:^UIImage *{
        return [TGPresentationAssets chatCallIcon:self.pallete.chatIncomingAccentColor];
    }];
}

- (UIImage *)chatCallIconOutgoing
{
    return [self imageWithKey:@"chatCallOut" generator:^UIImage *{
        return [TGPresentationAssets chatCallIcon:self.pallete.chatOutgoingAccentColor];
    }];
}

- (UIImage *)profileVerifiedIcon
{
    return [self imageWithKey:@"profileVerified" generator:^UIImage *{
        return [TGPresentationAssets profileVerifiedIcon:self.pallete.dialogVerifiedBackgroundColor color:self.pallete.dialogVerifiedIconColor];
    }];
}

- (UIImage *)profileCallIcon
{
    return [self imageWithKey:@"profileCall" generator:^UIImage *{
        return [TGPresentationAssets profileCallIcon:self.pallete.accentColor];
    }];
}

- (UIImage *)profilePhoneDisclosureIcon
{
    return [self imageWithKey:@"profilePhoneDisclosure" generator:^UIImage *{
        return [TGPresentationAssets profilePhoneDisclosureIcon:self.pallete.collectionMenuAccessoryColor];
    }];
}

- (UIImage *)fontSizeSmallIcon
{
    return [self imageWithKey:@"fontSmall" generator:^UIImage *{
        return [TGPresentationAssets fontSizeSmallIcon:self.pallete.collectionMenuTextColor];
    }];
}

- (UIImage *)fontSizeLargeIcon
{
    return [self imageWithKey:@"fontLarge" generator:^UIImage *{
        return [TGPresentationAssets fontSizeLargeIcon:self.pallete.collectionMenuTextColor];
    }];
}

- (UIImage *)brightnessMinIcon
{
    return [self imageWithKey:@"brightnessMin" generator:^UIImage *{
        return [TGPresentationAssets brightnessMinIcon:self.pallete.collectionMenuTextColor];
    }];
}

- (UIImage *)brightnessMaxIcon
{
    return [self imageWithKey:@"brightnessMax" generator:^UIImage *{
        return [TGPresentationAssets brightnessMaxIcon:self.pallete.collectionMenuTextColor];
    }];
}

- (UIImage *)videoPlayerPlayIcon
{
    return [self imageWithKey:@"videoPlay" generator:^UIImage *{
        return [TGPresentationAssets videoPlayerPlayIcon:[UIColor whiteColor]];
    }];
}

- (UIImage *)videoPlayerPauseIcon
{
    return [self imageWithKey:@"videoPause" generator:^UIImage *{
        return [TGPresentationAssets videoPlayerPauseIcon:[UIColor whiteColor]];
    }];
}

- (UIImage *)videoPlayerForwardIcon
{
    return [self imageWithKey:@"videoForward" generator:^UIImage *{
        return [TGPresentationAssets videoPlayerForwardIcon:[UIColor whiteColor]];
    }];
}

- (UIImage *)videoPlayerBackwardIcon
{
    return [self imageWithKey:@"videoBackward" generator:^UIImage *{
        return [TGPresentationAssets videoPlayerBackwardIcon:[UIColor whiteColor]];
    }];
}

- (UIImage *)videoPlayerPIPIcon
{
    return [self imageWithKey:@"videoPIP" generator:^UIImage *{
        return [TGPresentationAssets videoPlayerPIPIcon:[UIColor whiteColor]];
    }];
}

- (UIImage *)musicPlayerRate2xIcon
{
    return [self imageWithKey:@"musicRate" generator:^UIImage *{
        return [TGPresentationAssets rate2xIcon:[TGPresentation glossyMessagesStyle] ? self.pallete.navigationDisabledButtonColor : self.pallete.secondaryTextColor];
    }];
}

- (UIImage *)musicPlayerRate2xActiveIcon
{
    return [self imageWithKey:@"musicRate2x" generator:^UIImage *{
        return [TGPresentationAssets rate2xIcon:[TGPresentation glossyMessagesStyle] ? self.pallete.navigationButtonColor : self.pallete.accentColor];
    }];
}

- (UIImage *)sharedMediaInstantViewIcon
{
    return [self imageWithKey:@"sharedMediaIV" generator:^UIImage *{
        return [TGPresentationAssets chatInstantViewIcon:self.pallete.accentColor];
    }];
}

- (UIImage *)sharedMediaDownloadIcon
{
    return [self imageWithKey:@"sharedMediaDownload" generator:^UIImage *{
        return [TGPresentationAssets sharedMediaDownloadIcon:self.pallete.accentColor];
    }];
}

- (UIImage *)sharedMediaPauseIcon
{
    return [self imageWithKey:@"sharedMediaPause" generator:^UIImage *{
        return [TGPresentationAssets sharedMediaPauseIcon:self.pallete.accentColor];
    }];
}

- (UIImage *)shareSearchIcon
{
    return [self imageWithKey:@"shareSearch" generator:^UIImage *{
        return [TGPresentationAssets shareSearchIcon:self.pallete.accentColor];
    }];
}

- (UIImage *)shareExternalIcon
{
    return [self imageWithKey:@"shareExternal" generator:^UIImage *{
        return [TGPresentationAssets shareExternalIcon:self.pallete.accentColor];
    }];
}

- (UIImage *)shareSelectionImage
{
    return [self imageWithKey:@"shareSelection" generator:^UIImage *{
        return [TGPresentationAssets shareSelectionImage:self.pallete.accentColor];
    }];
}

- (UIImage *)shareBadgeImage
{
    return [self imageWithKey:@"shareBadge" generator:^UIImage *{
        return [TGPresentationAssets badgeWithDiameter:22.0f color:self.pallete.accentColor border:0.0f borderColor:nil];
    }];
}

- (UIImage *)shareCloseIcon
{
    return [self imageWithKey:@"shareClose" generator:^UIImage *{
        return [TGPresentationAssets searchClearIcon:self.pallete.accentColor color:self.pallete.searchBarClearIconColor];
    }];
}

- (UIImage *)passportIcon
{
    return [self imageWithKey:@"passportIcon" generator:^UIImage *{
        return [TGPresentationAssets passportIcon:self.pallete.accentContrastColor];
    }];
}

- (UIImage *)passportScanIcon
{
    return [self imageWithKey:@"passportScanIcon" generator:^UIImage *{
        return [TGPresentationAssets passportScanIcon:self.pallete.accentColor];
    }];
}

- (UIImage *)mediaBadgeImage
{
    return [self imageWithKey:@"mediaBadge" generator:^UIImage *{
        return [TGPresentationAssets badgeWithDiameter:22.0f color:self.pallete.accentColor border:0.0f borderColor:nil];
    }];
}

- (UIImage *)collectionMenuDisclosureIcon
{
    if ([TGPresentation classicTelegramStyle])
    {
        UIImage *image = [TGPresentation classicIOS6ResourceImage:@"MenuDisclosureIndicator"];
        if (!self.pallete.isDark)
            return image;
        return [self imageWithKey:@"colClassicDisclosure" generator:^UIImage *{
            return [TGPresentation classicIOS6ThemedImage:image tintColor:self.pallete.collectionMenuAccessoryColor alpha:0.82f];
        }];
    }
    return [self imageWithKey:@"colDisclosure" generator:^UIImage *{
        return [TGPresentationAssets collectionMenuDisclosureIcon:self.pallete.collectionMenuAccessoryColor];
    }];
}

- (UIImage *)collectionMenuCheckImage
{
    return [self imageWithKey:@"colCheck" generator:^UIImage *{
        return [TGPresentationAssets collectionMenuCheckIcon:self.pallete.collectionMenuCheckColor];
    }];
}

- (UIImage *)collectionMenuUnimportantCheckImage
{
    return [self imageWithKey:@"colUCheck" generator:^UIImage *{
        return [TGPresentationAssets collectionMenuCheckIcon:self.pallete.collectionMenuAccessoryColor];
    }];
}

- (UIImage *)collectionMenuAddImage
{
    return [self imageWithKey:@"colAdd" generator:^UIImage *{
        return [TGPresentationAssets collectionMenuAddIcon:self.pallete.collectionMenuAccentColor];
    }];
}

- (UIImage *)collectionMenuReorderIcon
{
    return [self imageWithKey:@"colReorder" generator:^UIImage *{
        return [TGPresentationAssets collectionMenuReorderIcon:self.pallete.collectionMenuAccessoryColor];
    }];
}

- (UIImage *)collectionMenuUnreadIcon
{
    return [self imageWithKey:@"colUnread" generator:^UIImage *{
        return [TGPresentationAssets badgeWithDiameter:6.0f color:self.pallete.collectionMenuBadgeColor border:0.0f borderColor:nil];
    }];
}

- (UIImage *)collectionMenuBadgeImage
{
    return [self imageWithKey:@"colBadge" generator:^UIImage *{
        return [TGPresentationAssets badgeWithDiameter:20.0f color:self.pallete.collectionMenuBadgeColor border:0.0f borderColor:nil];
    }];
}

- (UIImage *)collectionMenuClearImage
{
    return [self imageWithKey:@"colClear" generator:^UIImage *{
        return [TGPresentationAssets searchClearIcon:self.pallete.collectionMenuPlaceholderColor color:self.pallete.collectionMenuCellBackgroundColor];
    }];
}

- (UIImage *)collectionMenuPlusImage
{
    return [self imageWithKey:@"colPlus" generator:^UIImage *{
        return [TGPresentationAssets plusMinusIcon:true backgroundColor:self.pallete.dialogEncryptedColor color:self.pallete.accentContrastColor];
    }];
}

- (UIImage *)collectionMenuMinusImage
{
    return [self imageWithKey:@"colMinus" generator:^UIImage *{
        return [TGPresentationAssets plusMinusIcon:false backgroundColor:self.pallete.destructiveColor color:self.pallete.accentContrastColor];
    }];
}

- (UIImage *)menuCornersImage
{
    return [self imageWithKey:@"menuCorners" generator:^UIImage *{
        return [TGPresentationAssets menuCornersImage:self.pallete.menuBackgroundColor];
    }];
}

- (UIImage *)menuContrastBadgeImage
{
    return [self imageWithKey:@"menuContrastBadge" generator:^UIImage *{
        return [TGPresentationAssets badgeWithDiameter:20.0f color:self.pallete.accentContrastColor border:0.0f borderColor:nil];
    }];
}

- (UIImage *)menuDefaultButtonImage
{
    return [self imageWithKey:@"menuDefaultButton" generator:^UIImage *{
        return [TGPresentationAssets modernButtonImageWithColor:self.pallete.menuAccentColor solid:false];
    }];
}

- (UIImage *)menuSendButtonImage
{
    return [self imageWithKey:@"menuSendButton" generator:^UIImage *{
        return [TGPresentationAssets modernButtonImageWithColor:self.pallete.menuAccentColor solid:true];
    }];
}

- (UIImage *)menuDestructiveButtonImage
{
    return [self imageWithKey:@"menuDestructiveButton" generator:^UIImage *{
        return [TGPresentationAssets modernButtonImageWithColor:self.pallete.menuDestructiveColor solid:false];
    }];
}

- (UIImage *)segmentedControlBackgroundImage
{
    return [self imageWithKey:@"segmentedBackground" generator:^UIImage *{
        return [TGPresentationAssets segmentedControlBackgroundImage:[self segmentedControlColor]];
    }];
}

- (UIImage *)segmentedControlSelectedImage
{
    return [self imageWithKey:@"segmentedSelected" generator:^UIImage *{
        return [TGPresentationAssets segmentedControlSelectedImage:[self segmentedControlColor]];
    }];
}

- (UIImage *)segmentedControlHighlightedImage
{
    return [self imageWithKey:@"segmentedHighlighted" generator:^UIImage *{
        return [TGPresentationAssets segmentedControlHighlightedImage:[self segmentedControlColor]];
    }];
}

- (UIImage *)segmentedControlDividerImage
{
    return [self imageWithKey:@"segmentedDivider" generator:^UIImage *{
        return [TGPresentationAssets segmentedControlDividerImage:[self segmentedControlColor]];
    }];
}

- (UIImage *)placeholderImage
{
    return [self imageWithKey:@"placeholderImage" generator:^UIImage *{
        return [TGPresentationAssets imageWithColor:self.pallete.backgroundColor border:1.0f borderColor:self.pallete.selectionColor];
    }];
}

- (UIImage *)avatarPlaceholderWithDiameter:(CGFloat)diameter
{
    return [self avatarPlaceholderWithDiameter:diameter color:self.pallete.backgroundColor borderColor:self.pallete.selectionColor];
}

- (UIImage *)avatarPlaceholderWithDiameter:(CGFloat)diameter color:(UIColor *)color borderColor:(UIColor *)borderColor
{
    TGInterfaceStyle style = [TGPresentation interfaceStyle];
    NSString *key = [NSString stringWithFormat:@"avatarPlaceholder_%lf_%d_%d_%d", diameter, TGColorHexCode(color), TGColorHexCode(borderColor), (int)style];
    return [self imageWithKey:key generator:^UIImage *{
        if (style == TGInterfaceStyleClassic || style == TGInterfaceStyleFekla)
            return [TGPresentationAssets avatarPlaceholderWithSide:diameter cornerRadius:CGFloor(diameter * (style == TGInterfaceStyleFekla ? 0.16f : 0.135f)) color:color border:1.0f borderColor:borderColor];
        return [TGPresentationAssets avatarPlaceholderWithDiameter:diameter color:color border:1.0f borderColor:borderColor];
    }];
}

- (UIImage *)chatBubbleImageOutgoing:(bool)outgoing tail:(bool)tail mergedTop:(bool)mergedTop highlighted:(bool)highlighted
{
    NSString *key = [NSString stringWithFormat:@"chatBubbleMerged%d%d%d%d", outgoing ? 1 : 0, tail ? 1 : 0, mergedTop ? 1 : 0, highlighted ? 1 : 0];
    return [self imageWithKey:key generator:^UIImage *{
        CGFloat mainRadius = [TGPresentationAssets defaultChatBubbleRadius];
        if (_bubbleRadius >= 0)
            mainRadius = MIN(mainRadius, (CGFloat)_bubbleRadius);
        CGFloat auxiliaryRadius = MIN(8.0f, mainRadius);
        UIColor *color = outgoing ? (highlighted ? self.pallete.chatOutgoingHighlightedBubbleColor : self.pallete.chatOutgoingBubbleColor) : (highlighted ? self.pallete.chatIncomingHighlightedBubbleColor : self.pallete.chatIncomingBubbleColor);
        UIColor *borderColor = outgoing ? (highlighted ? self.pallete.chatOutgoingHighlightedBubbleBorderColor : self.pallete.chatOutgoingBubbleBorderColor) : (highlighted ? self.pallete.chatIncomingHighlightedBubbleBorderColor : self.pallete.chatIncomingBubbleBorderColor);
        return [TGPresentationAssets chatBubbleImage:color borderColor:borderColor outgoing:outgoing hasTail:tail mergedTop:mergedTop mainRadius:mainRadius auxiliaryRadius:auxiliaryRadius];
    }];
}

- (NSString *)materialBubbleKeyOutgoing:(bool)outgoing mergedTop:(bool)mergedTop tall:(bool)tall highlighted:(bool)highlighted
{
    return [NSString stringWithFormat:@"materialBubble%d%d%d%d", outgoing ? 1 : 0, mergedTop ? 1 : 0, tall ? 1 : 0, highlighted ? 1 : 0];
}

- (UIImage *)materialBubbleImageOutgoing:(bool)outgoing mergedTop:(bool)mergedTop tall:(bool)tall highlighted:(bool)highlighted
{
    return [self imageWithKey:[self materialBubbleKeyOutgoing:outgoing mergedTop:mergedTop tall:tall highlighted:highlighted] generator:^UIImage *{
        CGFloat radius = tall ? 22.0f : 15.0f;
        if (_bubbleRadius >= 0)
            radius = MIN(radius, (CGFloat)_bubbleRadius);
        UIColor *color = outgoing ? (highlighted ? self.pallete.chatOutgoingHighlightedBubbleColor : self.pallete.chatOutgoingBubbleColor) : (highlighted ? self.pallete.chatIncomingHighlightedBubbleColor : self.pallete.chatIncomingBubbleColor);
        return [TGPresentationAssets materialBubbleImageWithColor:color outgoing:outgoing mergedTop:mergedTop radius:radius];
    }];
}

- (UIImage *)messagesBubbleImageOutgoing:(bool)outgoing tail:(bool)tail narrow:(bool)narrow
{
    if ([TGPresentation glossyMessagesStyle])
        return [TGGlossyMessagesStyle balloonImageOutgoing:outgoing];
    NSString *key = [NSString stringWithFormat:@"messagesBubble%d%d%d", outgoing ? 1 : 0, tail ? 1 : 0, narrow ? 1 : 0];
    return [self imageWithKey:key generator:^UIImage *{
        return [TGPresentationAssets messagesBubbleImageWithColor:outgoing ? self.pallete.chatOutgoingBubbleColor : self.pallete.chatIncomingBubbleColor outgoing:outgoing hasTail:tail narrow:narrow];
    }];
}

- (UIImage *)messagesBubbleHighlightImageOutgoing:(bool)outgoing tail:(bool)tail narrow:(bool)narrow
{
    if ([TGPresentation glossyMessagesStyle])
        return [TGGlossyMessagesStyle selectedBalloonImageOutgoing:outgoing];
    NSString *key = [NSString stringWithFormat:@"messagesBubbleHighlight%d%d%d", outgoing ? 1 : 0, tail ? 1 : 0, narrow ? 1 : 0];
    return [self imageWithKey:key generator:^UIImage *{
        return [TGPresentationAssets messagesBubbleImageWithColor:[TGMessagesPresentationPallete highlightColorOutgoing:outgoing] outgoing:outgoing hasTail:tail narrow:narrow];
    }];
}

- (UIImage *)messagesBubbleOutlineImageOutgoing:(bool)outgoing tail:(bool)tail
{
    NSString *key = [NSString stringWithFormat:@"messagesBubbleOutline%d%d", outgoing ? 1 : 0, tail ? 1 : 0];
    return [self imageWithKey:key generator:^UIImage *{
        return [TGPresentationAssets messagesBubbleOutlineImageWithColor:UIColorRGBA(0x000000, 0.2f) outgoing:outgoing hasTail:tail];
    }];
}

- (UIImage *)messagesMediaCutoutImageOutgoing:(bool)outgoing tail:(bool)tail
{
    if ([TGPresentation glossyMessagesStyle])
        return [TGGlossyMessagesStyle mediaCutoutImageOutgoing:outgoing];
    NSString *key = [NSString stringWithFormat:@"messagesMediaCutout%d%d", outgoing ? 1 : 0, tail ? 1 : 0];
    return [self imageWithKey:key generator:^UIImage *{
        return [TGPresentationAssets messagesMediaCutoutImageWithColor:self.pallete.backgroundColor outgoing:outgoing hasTail:tail];
    }];
}

- (void)resetBubbleBackgrounds
{
    NSArray *keys = @
    [
     @"messagesBubbleOutline00", @"messagesBubbleOutline01", @"messagesBubbleOutline10", @"messagesBubbleOutline11",
     @"messagesMediaCutout00", @"messagesMediaCutout01", @"messagesMediaCutout10", @"messagesMediaCutout11",
     @"messagesBubble000", @"messagesBubble001", @"messagesBubble010", @"messagesBubble011",
     @"messagesBubble100", @"messagesBubble101", @"messagesBubble110", @"messagesBubble111",
     @"messagesBubbleHighlight000", @"messagesBubbleHighlight001", @"messagesBubbleHighlight010", @"messagesBubbleHighlight011",
     @"messagesBubbleHighlight100", @"messagesBubbleHighlight101", @"messagesBubbleHighlight110", @"messagesBubbleHighlight111",
     @"chatBubbleMerged0000", @"chatBubbleMerged0001", @"chatBubbleMerged0010", @"chatBubbleMerged0011",
     @"chatBubbleMerged0100", @"chatBubbleMerged0101", @"chatBubbleMerged0110", @"chatBubbleMerged0111",
     @"chatBubbleMerged1000", @"chatBubbleMerged1001", @"chatBubbleMerged1010", @"chatBubbleMerged1011",
     @"chatBubbleMerged1100", @"chatBubbleMerged1101", @"chatBubbleMerged1110", @"chatBubbleMerged1111",
     @"chatBubbleIncomingFull",
     @"chatBubbleIncomingPartial",
     @"chatBubbleOutgoingFull",
     @"chatBubbleOutgoingPartial",
     @"chatBubbleIncomingFullHighlighted",
     @"chatBubbleIncomingPartialHighlighted",
     @"chatBubbleOutgoingFullHighlighted",
     @"chatBubbleOutgoingPartialHighlighted",
     @"chatReplyUrl",
     @"chatReplyPhone",
     @"chatReplyLocation",
     @"chatReplySwitchInline",
     @"chatReplyAction",
     @"chatDeliveredSticker",
     @"chatReadSticker"
    ];
    
    for (NSString *key in keys)
        [_cache removeObjectForKey:key];
    for (int variant = 0; variant < 16; variant++)
        [_cache removeObjectForKey:[self materialBubbleKeyOutgoing:variant & 1 mergedTop:variant & 2 tall:variant & 4 highlighted:variant & 8]];
    
    [TGCheckButtonView resetCache];
}

#pragma mark - Common

- (instancetype)initWithPallete:(TGPresentationPallete *)pallete bubbleRadius:(NSInteger)bubbleRadius
{
    self = [super init];
    if (self != nil)
    {
        _pallete = pallete;
        _bubbleRadius = bubbleRadius;
        _cache = [[NSCache alloc] init];
    }
    return self;
}

- (UIImage *)imageWithKey:(NSString *)key generator:(UIImage *(^)(void))generator
{
    UIImage *cachedImage = [_cache objectForKey:key];
    if (cachedImage != nil)
        return cachedImage;

    if (![NSThread isMainThread])
    {
        __block UIImage *mainThreadImage = nil;
        dispatch_sync(dispatch_get_main_queue(), ^
        {
            mainThreadImage = [self imageWithKey:key generator:generator];
        });
        return mainThreadImage;
    }
    
    cachedImage = generator();
    NSAssert(cachedImage != nil, @"Nil image returned from generator");
    if (cachedImage == nil)
        return nil;
    
    [_cache setObject:cachedImage forKey:key];
    return cachedImage;
}

+ (instancetype)imagesWithPallete:(TGPresentationPallete *)pallete bubbleRadius:(NSInteger)bubbleRadius
{
    return [[TGPresentationImages alloc] initWithPallete:pallete bubbleRadius:bubbleRadius];
}

@end
