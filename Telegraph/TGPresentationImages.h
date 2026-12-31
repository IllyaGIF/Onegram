#import <Foundation/Foundation.h>

#define IMAGE @property (nonatomic, readonly) UIImage *

@class TGPresentationPallete;

@interface TGPresentationImages : NSObject

+ (instancetype)imagesWithPallete:(TGPresentationPallete *)pallete bubbleRadius:(NSInteger)bubbleRadius;

@property (nonatomic, readonly) NSInteger bubbleRadius;

IMAGE tabBarContactsIcon;
IMAGE tabBarCallsIcon;
IMAGE tabBarChatsIcon;
IMAGE tabBarChatsUpIcon;
IMAGE tabBarChatsDownIcon;
IMAGE tabBarSettingsIcon;
IMAGE tabBarProfileIcon;
IMAGE tabBarMusicIcon;
IMAGE tabBarBadgeImage;

IMAGE contactsInviteIcon;
IMAGE contactsShareIcon;
IMAGE contactsNewGroupIcon;
IMAGE contactsNewEncryptedIcon;
IMAGE contactsNewChannelIcon;
IMAGE contactsUpgradeIcon;
IMAGE contactsInviteLinkIcon;

IMAGE searchClearIcon;

IMAGE dialogMutedIcon;
IMAGE dialogVerifiedIcon;
IMAGE dialogEncryptedIcon;
IMAGE dialogDeliveredIcon;
IMAGE dialogReadIcon;
IMAGE dialogPendingIcon;
IMAGE dialogUnsentIcon;
IMAGE dialogPinnedIcon;
IMAGE dialogBrandedPinIcon;
IMAGE dialogBrandedMentionIcon;
IMAGE dialogBrandedDisclosureIcon;
IMAGE dialogClassicDisclosureIcon;
IMAGE dialogClassicGroupIcon;
IMAGE dialogClassicBackgroundImage;
IMAGE dialogBrandedDisclosureUnreadIcon;
IMAGE dialogBrandedBackgroundImage;
IMAGE contactBrandedSectionHeaderImage;
IMAGE dialogMentionedIcon;
IMAGE dialogBadgeImage;
IMAGE dialogMutedBadgeImage;

IMAGE dialogRecentBadgeImage;

IMAGE dialogEditingDeleteImage;
IMAGE dialogEditingReorderImage;

IMAGE dialogEditDeleteIcon;
IMAGE dialogEditMuteIcon;
IMAGE dialogEditUnmuteIcon;
IMAGE dialogEditPinIcon;
IMAGE dialogEditUnpinIcon;
IMAGE dialogEditGroupIcon;
IMAGE dialogEditUngroupIcon;
IMAGE dialogEditCommunityIcon;

IMAGE dialogLockBaseIcon;
IMAGE dialogLockBaseActiveIcon;
IMAGE dialogLockTopIcon;
IMAGE dialogLockTopActiveIcon;

IMAGE dialogProxyShieldIcon;
IMAGE dialogProxyConnectIcon;
IMAGE dialogProxyConnectedIcon;
IMAGE dialogProxySpinner;

IMAGE callsNewIcon;
IMAGE callsInfoIcon;
IMAGE callsOutgoingIcon;

IMAGE chatNavBadgeImage;

IMAGE chatTitleMutedIcon;
IMAGE chatTitleEncryptedIcon;

IMAGE chatLiveLocationIcon;
IMAGE chatLiveLocationActiveIcon;

IMAGE chatTitleMuteIcon;
IMAGE chatTitleUnmuteIcon;
IMAGE chatTitleSearchIcon;
IMAGE chatTitleReportIcon;
IMAGE chatTitleInfoIcon;
IMAGE chatTitleCallIcon;
IMAGE chatTitleGroupIcon;
IMAGE chatTitleMoreIcon;

IMAGE chatSearchNextIcon;
IMAGE chatSearchNextDisabledIcon;
IMAGE chatSearchPreviousIcon;
IMAGE chatSearchPreviousDisabledIcon;
IMAGE chatSearchCalendarIcon;
IMAGE chatSearchNameIcon;

IMAGE chatMentionsImage;
IMAGE chatReactionsImage;
IMAGE chatDownImage;
IMAGE chatBadgeImage;

- (UIImage *)classicMenuRedButtonImageHighlighted:(bool)highlighted;
- (UIImage *)classicActionButtonImageHighlighted:(bool)highlighted;
- (UIImage *)classicEditingMinusImage;
- (UIImage *)classicProfileAvatarOverlayImage;
- (UIImage *)classicProfileAvatarMaskImage;
- (UIImage *)classicProfileFieldBackgroundImage;
- (UIImage *)classicDeleteButtonImageHighlighted:(bool)highlighted;
- (UIImage *)classicNavigationBarImageForHeight:(CGFloat)height overflow:(CGFloat)overflow;
- (UIImage *)classicNavigationDoneButtonImageHighlighted:(bool)highlighted landscape:(bool)landscape;
- (UIImage *)classicSearchBarImageForHeight:(CGFloat)height;
- (UIImage *)classicSearchFieldImageForWidth:(CGFloat)width;
- (UIImage *)classicSearchCancelImageHighlighted:(bool)highlighted;
- (UIImage *)classicEditingButtonImageDestructive:(bool)destructive highlighted:(bool)highlighted;
- (UIImage *)classicEditingIconImageDestructive:(bool)destructive;
- (UIImage *)classicRequestButtonImageDestructive:(bool)destructive highlighted:(bool)highlighted;
- (UIImage *)classicBubbleImageOutgoing:(bool)outgoing highlighted:(bool)highlighted tall:(bool)tall;
- (UIImage *)classicMessageInfoBackgroundImageOutgoing:(bool)outgoing;
IMAGE classicPhotoFrameImage;
IMAGE classicUnreadDividerImage;
IMAGE classicUnreadDividerArrowImage;
IMAGE classicInputPanelImage;
IMAGE classicInputPanelBackgroundImage;
IMAGE classicInputPanelShadowImage;
IMAGE classicInputAttachHighlightedImage;
IMAGE classicInputSendImage;
IMAGE classicInputSendHighlightedImage;
IMAGE classicInputMicrophoneImage;
IMAGE classicInputVideoMessageImage;
IMAGE chatBubbleIncomingFullImage;
IMAGE chatBubbleIncomingFullHighlightedImage;
IMAGE chatBubbleIncomingPartialImage;
IMAGE chatBubbleIncomingPartialHighlightedImage;

IMAGE chatBubbleOutgoingFullImage;
IMAGE chatBubbleOutgoingFullHighlightedImage;
IMAGE chatBubbleOutgoingPartialImage;
IMAGE chatBubbleOutgoingPartialHighlightedImage;

IMAGE chatPlaceholderBackground;
IMAGE chatUnreadBackground;
IMAGE chatSystemBackground;
IMAGE chatReplyBackground;

IMAGE chatActionShareImage;
IMAGE chatActionReplyImage;
IMAGE chatActionGoToImage;

IMAGE chatReplyButtonBackgroundImage;
IMAGE chatReplyButtonHighlightedBackgroundImage;

IMAGE chatReplyButtonUrlIcon;
IMAGE chatReplyButtonWebAppIcon;
IMAGE chatReplyButtonCopyIcon;
IMAGE chatReplyButtonPhoneIcon;
IMAGE chatReplyButtonLocationIcon;
IMAGE chatReplyButtonSwitchInlineIcon;
IMAGE chatReplyButtonActionIcon;

IMAGE chatRoundMessageBackgroundImage;

IMAGE chatClockFrameIconIncoming;
IMAGE chatClockFrameIconOutgoing;
IMAGE chatClockFrameIconMedia;

IMAGE chatClockHourIconIncoming;
IMAGE chatClockHourIconOutgoing;
IMAGE chatClockHourIconMedia;

IMAGE chatClockMinuteIconIncoming;
IMAGE chatClockMinuteIconOutgoing;
IMAGE chatClockMinuteIconMedia;

IMAGE chatUnsentIcon;
IMAGE chatDeliveredIcon;
IMAGE chatDeliveredIconMedia;
IMAGE chatDeliveredIconSticker;
IMAGE chatReadIcon;
IMAGE chatReadIconMedia;
IMAGE chatReadIconSticker;

IMAGE chatIncomingMessageViewsIcon;
IMAGE chatOutgoingMessageViewsIcon;
IMAGE chatMediaMessageViewsIcon;
IMAGE chatStickerMessageViewsIcon;

IMAGE chatInputFieldImage;
IMAGE chatInputAttachIcon;
IMAGE chatInputAttachEditIcon;
IMAGE chatInputSendIcon;
IMAGE chatInputConfirmIcon;
IMAGE chatInputMicrophoneIcon;
IMAGE chatInputVideoMessageIcon;
IMAGE chatInputMicrophoneButtonIcon;
IMAGE chatInputVideoMessageButtonIcon;
IMAGE chatInputArrowIcon;

IMAGE chatInputStickersIcon;
IMAGE chatInputKeyboardIcon;
IMAGE chatInputCommandsIcon;
IMAGE chatInputBotKeyboardIcon;
IMAGE chatInputBroadcastIcon;
IMAGE chatInputBroadcastActiveIcon;
IMAGE chatInputTimerIcon;
IMAGE chatInputClearIcon;

IMAGE chatBotResultPlaceholderImage;

IMAGE replyCloseIcon;
IMAGE pinCloseIcon;
IMAGE navigationPanelCloseIcon;

IMAGE chatStickersGifIcon;
IMAGE chatStickersTrendingIcon;
IMAGE chatStickersRecentIcon;
IMAGE chatStickersFavoritesIcon;
IMAGE chatStickersSettingsIcon;
IMAGE chatStickersCustomEmojiIcon;
IMAGE chatStickersCreateStickerIcon;
IMAGE chatStickersBadge;
IMAGE chatStickersGroupButton;
IMAGE chatStickersAddButton;
IMAGE chatStickersPlaceholderImage;

IMAGE chatCommandsKeyboardButtonImage;
IMAGE chatCommandsKeyboardHighlightedButtonImage;

IMAGE chatEditDeleteIcon;
IMAGE chatEditDeleteDisabledIcon;
IMAGE chatEditShareIcon;
IMAGE chatEditShareDisabledIcon;
IMAGE chatEditForwardIcon;
IMAGE chatEditForwardDisabledIcon;

IMAGE chatCallIconIncoming;
IMAGE chatCallIconOutgoing;

IMAGE profileVerifiedIcon;
IMAGE profileCallIcon;
IMAGE profilePhoneDisclosureIcon;

IMAGE fontSizeSmallIcon;
IMAGE fontSizeLargeIcon;

IMAGE brightnessMinIcon;
IMAGE brightnessMaxIcon;

IMAGE videoPlayerPlayIcon;
IMAGE videoPlayerPauseIcon;
IMAGE videoPlayerForwardIcon;
IMAGE videoPlayerBackwardIcon;
IMAGE videoPlayerPIPIcon;

IMAGE musicPlayerRate2xIcon;
IMAGE musicPlayerRate2xActiveIcon;

IMAGE sharedMediaInstantViewIcon;
IMAGE sharedMediaDownloadIcon;
IMAGE sharedMediaPauseIcon;

IMAGE shareSearchIcon;
IMAGE shareExternalIcon;
IMAGE shareSelectionImage;
IMAGE shareBadgeImage;
IMAGE shareCloseIcon;

IMAGE passportIcon;
IMAGE passportScanIcon;

IMAGE mediaBadgeImage;

IMAGE collectionMenuDisclosureIcon;
IMAGE collectionMenuCheckImage;
IMAGE collectionMenuUnimportantCheckImage;
IMAGE collectionMenuAddImage;
IMAGE collectionMenuReorderIcon;
IMAGE collectionMenuUnreadIcon;
IMAGE collectionMenuBadgeImage;
IMAGE collectionMenuClearImage;
IMAGE collectionMenuPlusImage;
IMAGE collectionMenuMinusImage;

IMAGE menuCornersImage;
IMAGE menuContrastBadgeImage;

IMAGE menuDefaultButtonImage;
IMAGE menuSendButtonImage;
IMAGE menuDestructiveButtonImage;

IMAGE segmentedControlBackgroundImage;
IMAGE segmentedControlSelectedImage;
IMAGE segmentedControlHighlightedImage;
IMAGE segmentedControlDividerImage;

IMAGE placeholderImage;

- (UIImage *)avatarPlaceholderWithDiameter:(CGFloat)diameter;
- (UIImage *)avatarPlaceholderWithDiameter:(CGFloat)diameter color:(UIColor *)color borderColor:(UIColor *)borderColor;

- (void)resetBubbleBackgrounds;
- (UIImage *)dialogCardImageWithColor:(UIColor *)color sideInset:(CGFloat)sideInset gap:(CGFloat)gap first:(bool)first last:(bool)last;
- (UIImage *)materialBubbleImageOutgoing:(bool)outgoing mergedTop:(bool)mergedTop tall:(bool)tall highlighted:(bool)highlighted;
- (UIImage *)chatBubbleImageOutgoing:(bool)outgoing tail:(bool)tail mergedTop:(bool)mergedTop highlighted:(bool)highlighted;
- (UIImage *)messagesBubbleImageOutgoing:(bool)outgoing tail:(bool)tail narrow:(bool)narrow;
- (UIImage *)messagesBubbleHighlightImageOutgoing:(bool)outgoing tail:(bool)tail narrow:(bool)narrow;
- (UIImage *)messagesBubbleOutlineImageOutgoing:(bool)outgoing tail:(bool)tail;
- (UIImage *)messagesMediaCutoutImageOutgoing:(bool)outgoing tail:(bool)tail;
- (UIImage *)chatReplyButtonBackgroundImageRoundingBottomLeft:(bool)bottomLeft bottomRight:(bool)bottomRight highlighted:(bool)highlighted;

@end

#undef IMAGE
