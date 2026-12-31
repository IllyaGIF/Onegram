#import "TGOnegramSettings.h"
#import "TGNightPresentationPallete.h"
#import "TGPresentationCustomColors.h"
#import "TGOnegramGhostReceipts.h"
#import "TGTelegraph.h"
#import "TGCustomAlertView.h"
#import "../OnegramRuntime/OGDeviceTier.h"

#import <pthread.h>
#import <libkern/OSAtomic.h>
#import <objc/message.h>
#include <stdlib.h>
#import <Security/Security.h>

#import "../submodules/LegacyComponents/LegacyComponents/TGDateUtils.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGImageInfo.h"

#import "TGPresentation.h"
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

NSString *const TGOnegramSettingsDidChangeNotification = @"TGOnegramSettingsDidChangeNotification";
NSString *const TGOnegramSettingsChangedKey = @"key";

NSString *const TGOnegramSecretTranslatorDeepLKey = @"Onegram.Translator.DeepLKey";
NSString *const TGOnegramSecretTranslatorLLMKey = @"Onegram.Translator.LLMKey";
NSString *const TGOnegramSecretTranscriptionKey = @"Onegram.Transcription.Key";
NSString *const TGOnegramSecretLastFMSecret = @"Onegram.Secret.LastFMSecret";
NSString *const TGOnegramSecretLastFMSession = @"Onegram.Secret.LastFMSession";
NSString *const TGOnegramSettingGeneralShowSeconds = @"Onegram.General.ShowSeconds";
NSString *const TGOnegramSettingGeneralTimeZoneManual = @"Onegram.General.TimeZoneManual";
NSString *const TGOnegramSettingGeneralTimeZoneOffset = @"Onegram.General.TimeZoneOffset";
NSString *const TGOnegramSettingGeneralExactNumbers = @"Onegram.General.ExactNumbers";
NSString *const TGOnegramSettingGeneralExactLastSeen = @"Onegram.General.ExactLastSeen";
NSString *const TGOnegramSettingGeneralFilterZalgo = @"Onegram.General.FilterZalgo";
NSString *const TGOnegramSettingGeneralNewChats = @"Onegram.General.NewChats";
NSString *const TGOnegramSettingGeneralMessageMenuStyle = @"Onegram.General.MessageMenuStyle";
NSString *const TGOnegramSettingGeneralMessageMenuTelegramDesign = @"Onegram.General.MessageMenuTelegramDesign";
NSString *const TGOnegramSettingGeneralBrowser = @"Onegram.General.Browser";
NSString *const TGOnegramSettingGeneralHidePhone = @"Onegram.General.HidePhone";
NSString *const TGOnegramSettingInterfaceModern = @"Onegram.Interface.Modern";
NSString *const TGOnegramSettingGeneralShowPeerIds = @"Onegram.General.ShowPeerIds";
NSString *const TGOnegramSettingGeneralHideArchive = @"Onegram.General.HideArchive";
NSString *const TGOnegramSettingGeneralDisableUnarchiveSwipe = @"Onegram.General.DisableUnarchiveSwipe";
NSString *const TGOnegramSettingTranslatorShowButton = @"Onegram.Translator.ShowButton";
NSString *const TGOnegramSettingTranslatorProvider = @"Onegram.Translator.Provider";
NSString *const TGOnegramSettingTranslatorTargetLanguage = @"Onegram.Translator.TargetLanguage";
NSString *const TGOnegramSettingTranslatorSkipLanguages = @"Onegram.Translator.SkipLanguages";
NSString *const TGOnegramSettingTranslatorLLMEndpoint = @"Onegram.Translator.LLMEndpoint";
NSString *const TGOnegramSettingTranslatorLLMModel = @"Onegram.Translator.LLMModel";
NSString *const TGOnegramSettingChatListCompact = @"Onegram.ChatList.Compact";
NSString *const TGOnegramSettingChatListTitleMode = @"Onegram.ChatList.TitleMode";
NSString *const TGOnegramSettingChatListCustomTitle = @"Onegram.ChatList.CustomTitle";
NSString *const TGOnegramSettingChatListHideSearch = @"Onegram.ChatList.HideSearch";
NSString *const TGOnegramSettingChatListHideAllChatsTab = @"Onegram.ChatList.HideAllChatsTab";
NSString *const TGOnegramSettingChatListFolderTags = @"Onegram.ChatList.FolderTags";
NSString *const TGOnegramSettingMessagesBubbleRadius = @"Onegram.Messages.BubbleRadius";
NSString *const TGOnegramSettingMessagesStickerScale = @"Onegram.Messages.StickerScale";
NSString *const TGOnegramSettingMessagesHideStickerTime = @"Onegram.Messages.HideStickerTime";
NSString *const TGOnegramSettingMessagesAnimatedEmoji = @"Onegram.Messages.AnimatedEmoji";
NSString *const TGOnegramSettingMessagesAnimatedStickers = @"Onegram.Messages.AnimatedStickers";
NSString *const TGOnegramSettingMessagesReplyAuthorColor = @"Onegram.Messages.ReplyAuthorColor";
NSString *const TGOnegramSettingMessagesDoubleTapIncoming = @"Onegram.Messages.DoubleTapIncoming";
NSString *const TGOnegramSettingMessagesDoubleTapOutgoing = @"Onegram.Messages.DoubleTapOutgoing";
NSString *const TGOnegramSettingRaiseToListen = @"Onegram.Messages.RaiseToListen";
NSString *const TGOnegramSettingRaiseToRecord = @"Onegram.Messages.RaiseToRecord";
NSString *const TGOnegramSettingPauseMusicOnRecording = @"Onegram.Messages.PauseMusicOnRecording";
NSString *const TGOnegramSettingOpenStreetMap = @"Onegram.Messages.OpenStreetMap";
NSString *const TGOnegramSettingSecretChatMapSource = @"Onegram.Messages.SecretChatMapSource";
NSString *const TGOnegramSettingMessagesQuickReaction = @"Onegram.Messages.QuickReaction";
NSString *const TGOnegramSettingMessagesEditedPencil = @"Onegram.Messages.EditedPencil";
NSString *const TGOnegramSettingMessagesMenuScale = @"Onegram.Messages.MenuSize";
NSString *const TGOnegramSettingMessagesMenuHiddenActions = @"Onegram.Messages.MenuHiddenActions";
NSString *const TGOnegramSettingMessagesMenuExtraActions = @"Onegram.Messages.MenuExtraActions";
NSString *const TGOnegramSettingAppearanceAvatarRoundness = @"Onegram.Appearance.AvatarRoundness";
NSString *const TGOnegramSettingAppearanceRoundChatAvatar = @"Onegram.Appearance.RoundChatAvatar";
NSString *const TGOnegramSettingAppearanceSnowfall = @"Onegram.Appearance.Snowfall";
NSString *const TGOnegramSettingAppearanceNightSurface = @"Onegram.Appearance.NightSurface";
NSString *const TGOnegramSettingAppearanceSeparators = @"Onegram.Appearance.Separators";
NSString *const TGOnegramSettingCurrentGlass = @"Onegram.Current.Glass";
NSString *const TGOnegramSettingConfirmCalls = @"Onegram.Confirm.Calls";
NSString *const TGOnegramSettingConfirmLinks = @"Onegram.Confirm.Links";
NSString *const TGOnegramSettingConfirmVoiceMessages = @"Onegram.Confirm.VoiceMessages";
NSString *const TGOnegramSettingMessagesDeleteForMe = @"Onegram.Messages.DeleteForMe";
NSString *const TGOnegramSettingGhostNoContentRead = @"Onegram.Ghost.NoContentRead";
NSString *const TGOnegramSettingHistoryCopyProtected = @"Onegram.History.CopyProtected";
NSString *const TGOnegramSettingHistoryFadeDeleted = @"Onegram.History.FadeDeleted";
NSString *const TGOnegramSettingGhostReadOnSend = @"Onegram.Ghost.ReadOnSend";
NSString *const TGOnegramSettingPowerSavingPerformanceClass = @"Onegram.PowerSaving.PerformanceClass";
NSString *const TGOnegramSettingPowerSavingCalls = @"Onegram.PowerSaving.Calls";
NSString *const TGOnegramSettingPowerSavingAutoDownload = @"Onegram.PowerSaving.AutoDownload";
NSString *const TGOnegramSettingPowerSavingFrameRate = @"Onegram.PowerSaving.FrameRate";
NSString *const TGOnegramSettingHistoryDeletedBots = @"Onegram.History.DeletedBots";
NSString *const TGOnegramSettingHistoryDeletedChannels = @"Onegram.History.DeletedChannels";
NSString *const TGOnegramSettingHistoryDeletedGroups = @"Onegram.History.DeletedGroups";
NSString *const TGOnegramSettingHistoryDeletedPrivate = @"Onegram.History.DeletedPrivate";
NSString *const TGOnegramSettingGeneralLocalPremium = @"Onegram.General.LocalPremium";
NSString *const TGOnegramSettingMessagesPaidReactionAnonymous = @"Onegram.Messages.PaidReactionAnonymous";
NSString *const TGOnegramSettingConfirmBotCommands = @"Onegram.Confirm.BotCommands";
NSString *const TGOnegramSettingConfirmRepeat = @"Onegram.Confirm.Repeat";
NSString *const TGOnegramSettingMessagesCommaAfterMention = @"Onegram.Messages.CommaAfterMention";
NSString *const TGOnegramSettingInterfaceHideContactsTab = @"Onegram.Interface.HideContactsTab";
NSString *const TGOnegramSettingInterfaceTabOrder = @"Onegram.Interface.TabOrder";
NSString *const TGOnegramSettingInterfaceTabChats = @"Onegram.Interface.TabChats";
NSString *const TGOnegramSettingInterfaceMusicTab = @"Onegram.Interface.MusicTab";
NSString *const TGOnegramSettingMessagesHideReactionsChannels = @"Onegram.Messages.HideReactionsChannels";
NSString *const TGOnegramSettingMessagesHideReactionsGroups = @"Onegram.Messages.HideReactionsGroups";
NSString *const TGOnegramSettingMessagesHideReactionsPrivate = @"Onegram.Messages.HideReactionsPrivate";
NSString *const TGOnegramSettingMessagesForwardNoAuthor = @"Onegram.Messages.ForwardNoAuthor";
NSString *const TGOnegramSettingPowerSavingEffects = @"Onegram.PowerSaving.Effects";
NSString *const TGOnegramSettingPowerSavingGifs = @"Onegram.PowerSaving.Gifs";
NSString *const TGOnegramSettingPowerSavingEmoji = @"Onegram.PowerSaving.Emoji";
NSString *const TGOnegramSettingPowerSavingStickers = @"Onegram.PowerSaving.Stickers";
NSString *const TGOnegramSettingPowerSavingThreshold = @"Onegram.PowerSaving.Threshold";
NSString *const TGOnegramSettingPowerSavingMode = @"Onegram.PowerSaving.Mode";
NSString *const TGOnegramSettingFiltersPatterns = @"Onegram.Filters.Patterns";
NSString *const TGOnegramSettingFiltersEnabled = @"Onegram.Filters.Enabled";
NSString *const TGOnegramSettingHistorySaveEdits = @"Onegram.History.SaveEdits";
NSString *const TGOnegramSettingHistorySaveDeleted = @"Onegram.History.SaveDeleted";
NSString *const TGOnegramSettingGhostNoStories = @"Onegram.Ghost.NoStories";
NSString *const TGOnegramSettingGhostOffline = @"Onegram.Ghost.Offline";
NSString *const TGOnegramSettingGhostNoTyping = @"Onegram.Ghost.NoTyping";
NSString *const TGOnegramSettingGhostNoRead = @"Onegram.Ghost.NoRead";
NSString *const TGOnegramSettingConfirmMedia = @"Onegram.Confirm.Media";
NSString *const TGOnegramSettingConfirmVotes = @"Onegram.Confirm.Votes";
NSString *const TGOnegramSettingConfirmForward = @"Onegram.Confirm.Forward";
NSString *const TGOnegramSettingConfirmInlineResults = @"Onegram.Confirm.InlineResults";
NSString *const TGOnegramSettingConfirmReactions = @"Onegram.Confirm.Reactions";
NSString *const TGOnegramSettingConfirmJoin = @"Onegram.Confirm.Join";
NSString *const TGOnegramSettingFiltersChatActions = @"Onegram.Filters.ChatActions";
NSString *const TGOnegramSettingPlayerPitch = @"PlayerPitch";
NSString *const TGOnegramSettingPlayerCrossfade = @"Onegram.Player.Crossfade";
NSString *const TGOnegramSettingMessagesSlowmodeAutoSend = @"MessagesSlowmodeAutoSend";
NSString *const TGOnegramSettingMessagesRememberPressedButtons = @"MessagesRememberPressedButtons";
NSString *const TGOnegramSettingMessagesFactCheckInline = @"Onegram.Messages.FactCheckInline";
NSString *const TGOnegramSettingConfirmVideoMessages = @"Onegram.Confirm.VideoMessages";
NSString *const TGOnegramSettingConfirmContacts = @"Onegram.Confirm.Contacts";
NSString *const TGOnegramSettingConfirmLocation = @"Onegram.Confirm.Location";
NSString *const TGOnegramSettingAccountScopeMessages = @"Onegram.AccountScope.Messages";
NSString *const TGOnegramSettingAccountScopeTranslator = @"Onegram.AccountScope.Translator";
NSString *const TGOnegramSettingAccountScopeChatList = @"Onegram.AccountScope.ChatList";
NSString *const TGOnegramSettingAccountScopeNotifications = @"Onegram.AccountScope.Notifications";
NSString *const TGOnegramSettingAccountScopeFilters = @"Onegram.AccountScope.Filters";
NSString *const TGOnegramSettingChatListFolderTabsBottom = @"Onegram.ChatList.FolderTabsBottom";
NSString *const TGOnegramSettingChatListFolderExplicitCounters = @"Onegram.ChatList.FolderExplicitCounters";
NSString *const TGOnegramSettingMediaPiPSwipe = @"Onegram.Media.PiPSwipe";
NSString *const TGOnegramSettingChannelBottomButton = @"Onegram.Channels.BottomButton";
NSString *const TGOnegramSettingNotificationsPinnedNever = @"Onegram.Notifications.PinnedNever";
NSString *const TGOnegramSettingNotificationsPinnedAlways = @"Onegram.Notifications.PinnedAlways";
NSString *const TGOnegramSettingNotificationsMentionsNever = @"Onegram.Notifications.MentionsNever";
NSString *const TGOnegramSettingNotificationsMentionsAlways = @"Onegram.Notifications.MentionsAlways";
NSString *const TGOnegramSettingContactsMutualBadge = @"Onegram.Contacts.MutualBadge";
NSString *const TGOnegramSettingStickersStandardEmojiFirst = @"Onegram.Stickers.StandardEmojiFirst";
NSString *const TGOnegramSettingStickersExtendedFaved = @"Onegram.Stickers.ExtendedFaved";
NSString *const TGOnegramSettingMessagesEmojiHints = @"Onegram.Messages.EmojiHints";
NSString *const TGOnegramSettingGhostIndicator = @"Onegram.Ghost.Indicator";
NSString *const TGOnegramSettingGeneralStreamerAuto = @"Onegram.General.StreamerAuto";
NSString *const TGOnegramSettingMediaFasterTransfers = @"Onegram.Media.FasterTransfers";
NSString *const TGOnegramSettingGeneralBotAPIIds = @"Onegram.General.BotAPIIds";
NSString *const TGOnegramSettingGeneralSharedMediaTab = @"Onegram.General.SharedMediaTab";
NSString *const TGOnegramSettingGeneralInAppVibration = @"Onegram.General.InAppVibration";
NSString *const TGOnegramSettingChatListArchivePull = @"Onegram.ChatList.ArchivePull";
NSString *const TGOnegramSettingChatListRememberFolder = @"Onegram.ChatList.RememberFolder";
NSString *const TGOnegramSettingMessagesHideShareButton = @"Onegram.Messages.HideShareButton";
NSString *const TGOnegramSettingMessagesForwardCount = @"Onegram.Messages.ForwardCount";
NSString *const TGOnegramSettingMessagesHideGreeting = @"Onegram.Messages.HideGreeting";
NSString *const TGOnegramSettingMessagesStickerShape = @"Onegram.Messages.StickerShape";
NSString *const TGOnegramSettingMessagesChatTranslate = @"Onegram.Messages.ChatTranslate";
NSString *const TGOnegramSettingMessagesChatThemes = @"Onegram.Messages.ChatThemes";
NSString *const TGOnegramSettingMessagesAdminShortcuts = @"Onegram.Messages.AdminShortcuts";
NSString *const TGOnegramSettingMessagesNextChannel = @"Onegram.Messages.NextChannel";
NSString *const TGOnegramSettingMessagesNextTopic = @"Onegram.Messages.NextTopic";
NSString *const TGOnegramSettingMediaRoundZoom = @"Onegram.Media.RoundZoom";
NSString *const TGOnegramSettingMediaHideCameraTile = @"Onegram.Media.HideCameraTile";
NSString *const TGOnegramSettingMediaOriginalQuality = @"Onegram.Media.OriginalQuality";
NSString *const TGOnegramSettingMediaFasterUploads = @"Onegram.Media.FasterUploads";
NSString *const TGOnegramSettingAIEnabled = @"Onegram.AI.Enabled";
NSString *const TGOnegramSettingPluginsPinned = @"Onegram.Plugins.Pinned";
NSString *const TGOnegramSettingPluginsUnknownSources = @"Onegram.Plugins.UnknownSources";
NSString *const TGOnegramSettingPluginsConfirmSensitive = @"Onegram.Plugins.ConfirmSensitive";
NSString *const TGOnegramSettingPlayerLastFMScrobble = @"Onegram.Player.LastFMScrobble";
NSString *const TGOnegramSettingMediaVideoAutoPiP = @"Onegram.Media.VideoAutoPiP";
NSString *const TGOnegramSettingMediaVideoStartMuted = @"Onegram.Media.VideoStartMuted";
NSString *const TGOnegramSettingMediaRoundCamera = @"Onegram.Media.RoundCamera";
NSString *const TGOnegramSettingMediaRoundCameraRemember = @"Onegram.Media.RoundCameraRemember";
NSString *const TGOnegramSettingChatListFolderTabStyle = @"Onegram.ChatList.FolderTabStyle";
NSString *const TGOnegramSettingMessagesWidePosts = @"Onegram.Messages.WidePosts";
NSString *const TGOnegramSettingMessagesBubbleTails = @"Onegram.Messages.BubbleTails";
NSString *const TGOnegramSettingChatListThreeLines = @"Onegram.ChatList.ThreeLines";
NSString *const TGOnegramSettingMessagesSwipeAction = @"Onegram.Messages.SwipeAction";
NSString *const TGOnegramSettingProxyDisableOnVPN = @"Onegram.Proxy.DisableOnVPN";
NSString *const TGOnegramSettingProxyNetworkRule = @"Onegram.Proxy.NetworkRule";
NSString *const TGOnegramSettingConfirmPayments = @"Onegram.Confirm.Payments";
NSString *const TGOnegramSettingNotificationsNoPinned = @"Onegram.Notifications.NoPinned";
NSString *const TGOnegramSettingNotificationsNoMentions = @"Onegram.Notifications.NoMentions";
NSString *const TGOnegramSettingChatListFolderCounters = @"Onegram.ChatList.FolderCounters";
NSString *const TGOnegramSettingChatListOnlineDot = @"Onegram.ChatList.OnlineDot";
NSString *const TGOnegramSettingChatListHideStories = @"Onegram.ChatList.HideStories";
NSString *const TGOnegramSettingStickersExtendedRecent = @"Onegram.Stickers.ExtendedRecent";
NSString *const TGOnegramSettingPlayerPreservePitch = @"Onegram.Player.PreservePitch";
NSString *const TGOnegramSettingMediaPauseVideoOnMinimize = @"Onegram.Media.PauseVideoOnMinimize";
NSString *const TGOnegramSettingMediaSeekInterval = @"Onegram.Media.SeekInterval";
NSString *const TGOnegramSettingMessagesForwardNoCaption = @"Onegram.Messages.ForwardNoCaption";
NSString *const TGOnegramSettingMessagesCleanLinks = @"Onegram.Messages.CleanLinks";
NSString *const TGOnegramSettingAIRoles = @"Onegram.AI.Roles";
NSString *const TGOnegramSettingTranslatorLLMPrompt = @"Onegram.Translator.LLMPrompt";
NSString *const TGOnegramSettingGeneralStreamerMode = @"Onegram.General.StreamerMode";
NSString *const TGOnegramSettingGhostPerAccount = @"Onegram.GhostAccount.PerAccount";
NSString *const TGOnegramSettingHistoryEditedMarkText = @"Onegram.History.EditedMarkText";
NSString *const TGOnegramSettingHistoryDeletedMarkText = @"Onegram.History.DeletedMarkText";
NSString *const TGOnegramSettingHistoryLimit = @"Onegram.History.Limit";
NSString *const TGOnegramSettingFiltersAction = @"Onegram.Filters.Action";
NSString *const TGOnegramSettingFiltersMetadata = @"Onegram.Filters.Metadata";
NSString *const TGOnegramSettingFiltersTranslit = @"Onegram.Filters.Translit";
NSString *const TGOnegramSettingFiltersWholeWord = @"Onegram.Filters.WholeWord";
NSString *const TGOnegramSettingSwipeArchive = @"Onegram.Swipe.Archive";
NSString *const TGOnegramSettingSwipeRead = @"Onegram.Swipe.Read";
NSString *const TGOnegramSettingSwipeMute = @"Onegram.Swipe.Mute";
NSString *const TGOnegramSettingSwipePin = @"Onegram.Swipe.Pin";
NSString *const TGOnegramSettingProxyAutoSwitch = @"Onegram.Proxy.AutoSwitch";
NSString *const TGOnegramSettingInputCalculator = @"Onegram.Input.Calculator";
NSString *const TGOnegramSettingInputHideSendAs = @"Onegram.Input.HideSendAs";
NSString *const TGOnegramSettingInputSendWithReturn = @"Onegram.Input.SendWithReturn";
NSString *const TGOnegramSettingTranscriptionLanguage = @"Onegram.Transcription.Language";
NSString *const TGOnegramSettingTranscriptionModel = @"Onegram.Transcription.Model";
NSString *const TGOnegramSettingTranscriptionEndpoint = @"Onegram.Transcription.Endpoint";
NSString *const TGOnegramSettingTranscriptionProvider = @"Onegram.Transcription.Provider";
NSString *const TGOnegramSettingTranscriptionOfflineOnly = @"Onegram.Transcription.OfflineOnly";
NSString *const TGOnegramSettingTranslatorOutgoingLanguage = @"Onegram.Translator.OutgoingLanguage";
NSString *const TGOnegramSettingMessagesHideKeyboardOnScroll = @"Onegram.Messages.HideKeyboardOnScroll";
NSString *const TGOnegramSettingConfirmGifs = @"Onegram.Confirm.Gifs";
NSString *const TGOnegramSettingConfirmStickers = @"Onegram.Confirm.Stickers";
NSString *const TGOnegramSettingMessagesHDPhotos = @"Onegram.Messages.HDPhotos";
NSString *const TGOnegramSettingHistoryDeletedOutgoing = @"Onegram.History.DeletedOutgoing";
NSString *const TGOnegramSettingFiltersNotifications = @"Onegram.Filters.Notifications";
NSString *const TGOnegramSettingFiltersHideBlocked = @"Onegram.Filters.HideBlocked";
NSString *const TGOnegramSettingFiltersChatRules = @"Onegram.Filters.ChatRules";
NSString *const TGOnegramSettingFiltersHiddenUsers = @"Onegram.Filters.HiddenUsers";
NSString *const TGOnegramSettingGhostChatListToggle = @"Onegram.Ghost.ChatListToggle";
NSString *const TGOnegramSettingGhostStoryPrompt = @"Onegram.Ghost.StoryPrompt";
NSString *const TGOnegramSettingGhostSilentSend = @"Onegram.Ghost.SilentSend";
NSString *const TGOnegramSettingGhostReadOnInteract = @"Onegram.Ghost.ReadOnInteract";
NSString *const TGOnegramSettingGhostTypingRules = @"Onegram.Ghost.TypingRules";
NSString *const TGOnegramSettingGhostReadRules = @"Onegram.Ghost.ReadRules";
NSString *const TGOnegramSettingMessagesTranscribeButton = @"Onegram.Messages.TranscribeButton";
NSString *const TGOnegramSettingMessagesNoAutoNextVoice = @"Onegram.Messages.NoAutoNextVoice";
NSString *const TGOnegramSettingMessagesDustDelete = @"Onegram.Messages.DustDelete";
NSString *const TGOnegramSettingMessagesNoLinkPreview = @"Onegram.Messages.NoLinkPreview";
NSString *const TGOnegramSettingMessagesPollResultsFirst = @"Onegram.Messages.PollResultsFirst";
NSString *const TGOnegramSettingMessagesPauseVoiceOnMinimize = @"Onegram.Messages.PauseVoiceOnMinimize";
NSString *const TGOnegramSettingMessagesPauseRoundOnMinimize = @"Onegram.Messages.PauseRoundOnMinimize";
NSString *const TGOnegramSettingMaterialLoading = @"Onegram.Material.Loading";
NSString *const TGOnegramSettingMaterialSliders = @"Onegram.Material.Sliders";
NSString *const TGOnegramSettingMaterialSwitches = @"Onegram.Material.Switches";
NSString *const TGOnegramSettingMaterialChatHeader = @"Onegram.Material.ChatHeader";
NSString *const TGOnegramSettingMaterialNavigationBar = @"Onegram.Material.NavigationBar";
NSString *const TGOnegramSettingMaterialFloatingButton = @"Onegram.Material.FloatingButton";
NSString *const TGOnegramSettingMaterialProfileButtons = @"Onegram.Material.ProfileButtons";
NSString *const TGOnegramSettingMaterialChatLook = @"Onegram.Material.ChatLook";
NSString *const TGOnegramSettingMaterialRotatingAvatars = @"Onegram.Material.RotatingAvatars";
NSString *const TGOnegramSettingPlayerMaterial = @"Onegram.Player.Material";
NSString *const TGOnegramSettingPlayerMaterialMini = @"Onegram.Player.MaterialMini";
NSString *const TGOnegramSettingPlayerStyleCover = @"Onegram.PlayerStyle.Cover";
NSString *const TGOnegramSettingPlayerStyleCoverSize = @"Onegram.PlayerStyle.CoverSize";
NSString *const TGOnegramSettingPlayerStyleCoverRadius = @"Onegram.PlayerStyle.CoverRadius";
NSString *const TGOnegramSettingPlayerStyleDiscSpin = @"Onegram.PlayerStyle.DiscSpin";
NSString *const TGOnegramSettingPlayerStyleCoverSwipe = @"Onegram.PlayerStyle.CoverSwipe";
NSString *const TGOnegramSettingPlayerStyleCoverExtend = @"Onegram.PlayerStyle.CoverExtend";
NSString *const TGOnegramSettingPlayerStyleTitleAlign = @"Onegram.PlayerStyle.TitleAlign";
NSString *const TGOnegramSettingPlayerStyleTitleSize = @"Onegram.PlayerStyle.TitleSize";
NSString *const TGOnegramSettingPlayerStyleTitleAbove = @"Onegram.PlayerStyle.TitleAbove";
NSString *const TGOnegramSettingPlayerStyleOrder = @"Onegram.PlayerStyle.Order";
NSString *const TGOnegramSettingPlayerStyleShowActions = @"Onegram.PlayerStyle.ShowActions";
NSString *const TGOnegramSettingPlayerStyleActionsStyle = @"Onegram.PlayerStyle.ActionsStyle";
NSString *const TGOnegramSettingPlayerStyleShowModes = @"Onegram.PlayerStyle.ShowModes";
NSString *const TGOnegramSettingPlayerStyleShowLike = @"Onegram.PlayerStyle.ShowLike";
NSString *const TGOnegramSettingPlayerStyleShowSource = @"Onegram.PlayerStyle.ShowSource";
NSString *const TGOnegramSettingPlayerStyleWavy = @"Onegram.PlayerStyle.Wavy";
NSString *const TGOnegramSettingPlayerStyleControlsSize = @"Onegram.PlayerStyle.ControlsSize";
NSString *const TGOnegramSettingPlayerStyleColors = @"Onegram.PlayerStyle.Colors";
NSString *const TGOnegramSettingPlayerStyleBackground = @"Onegram.PlayerStyle.Background";
NSString *const TGOnegramSettingPlayerStyleMiniCover = @"Onegram.PlayerStyle.MiniCover";
NSString *const TGOnegramSettingPlayerStyleMiniShape = @"Onegram.PlayerStyle.MiniShape";
NSString *const TGOnegramSettingPlayerStyleMiniProgress = @"Onegram.PlayerStyle.MiniProgress";
NSString *const TGOnegramSettingPlayerStyleMiniColors = @"Onegram.PlayerStyle.MiniColors";
NSString *const TGOnegramSettingPlayerStyleMiniCompact = @"Onegram.PlayerStyle.MiniCompact";
NSString *const TGOnegramSettingPlayerStyleMiniArtist = @"Onegram.PlayerStyle.MiniArtist";
NSString *const TGOnegramSettingPlayerStyleMiniPrevious = @"Onegram.PlayerStyle.MiniPrevious";
NSString *const TGOnegramSettingPlayerStyleMiniNext = @"Onegram.PlayerStyle.MiniNext";
NSString *const TGOnegramSettingPlayerStyleMiniClose = @"Onegram.PlayerStyle.MiniClose";
NSString *const TGOnegramSettingClassicPlayerCover = @"Onegram.ClassicPlayer.Cover";
NSString *const TGOnegramSettingClassicPlayerCoverSize = @"Onegram.ClassicPlayer.CoverSize";
NSString *const TGOnegramSettingClassicPlayerCoverRadius = @"Onegram.ClassicPlayer.CoverRadius";
NSString *const TGOnegramSettingClassicPlayerDiscSpin = @"Onegram.ClassicPlayer.DiscSpin";
NSString *const TGOnegramSettingClassicPlayerCoverSwipe = @"Onegram.ClassicPlayer.CoverSwipe";
NSString *const TGOnegramSettingClassicPlayerCoverFlow = @"Onegram.ClassicPlayer.CoverFlow";
NSString *const TGOnegramSettingClassicPlayerCoverShrink = @"Onegram.ClassicPlayer.CoverShrink";
NSString *const TGOnegramSettingClassicPlayerCoverFade = @"Onegram.ClassicPlayer.CoverFade";
NSString *const TGOnegramSettingClassicPlayerColors = @"Onegram.ClassicPlayer.Colors";
NSString *const TGOnegramSettingClassicPlayerBackground = @"Onegram.ClassicPlayer.Background";
NSString *const TGOnegramSettingClassicPlayerTitleAbove = @"Onegram.ClassicPlayer.TitleAbove";
NSString *const TGOnegramSettingClassicPlayerTitleAlign = @"Onegram.ClassicPlayer.TitleAlign";
NSString *const TGOnegramSettingClassicPlayerTitleSize = @"Onegram.ClassicPlayer.TitleSize";
NSString *const TGOnegramSettingClassicPlayerOrder = @"Onegram.ClassicPlayer.Order";
NSString *const TGOnegramSettingClassicPlayerWavy = @"Onegram.ClassicPlayer.Wavy";
NSString *const TGOnegramSettingClassicPlayerHandle = @"Onegram.ClassicPlayer.Handle";
NSString *const TGOnegramSettingClassicPlayerTrackSize = @"Onegram.ClassicPlayer.TrackSize";
NSString *const TGOnegramSettingClassicPlayerControlsSize = @"Onegram.ClassicPlayer.ControlsSize";
NSString *const TGOnegramSettingClassicPlayerShowModes = @"Onegram.ClassicPlayer.ShowModes";
NSString *const TGOnegramSettingClassicPlayerShowLyrics = @"Onegram.ClassicPlayer.ShowLyrics";
NSString *const TGOnegramSettingClassicPlayerShowQueue = @"Onegram.ClassicPlayer.ShowQueue";
NSString *const TGOnegramSettingClassicPlayerActionsStyle = @"Onegram.ClassicPlayer.ActionsStyle";
NSString *const TGOnegramSettingClassicPlayerShowFormat = @"Onegram.ClassicPlayer.ShowFormat";
NSString *const TGOnegramSettingClassicPlayerShowLike = @"Onegram.ClassicPlayer.ShowLike";
NSString *const TGOnegramSettingClassicPlayerShowSearch = @"Onegram.ClassicPlayer.ShowSearch";
NSString *const TGOnegramSettingClassicPlayerShowShare = @"Onegram.ClassicPlayer.ShowShare";
NSString *const TGOnegramSettingClassicPlayerGlassButtons = @"Onegram.ClassicPlayer.GlassButtons";
NSString *const TGOnegramSettingClassicPlayerGlassPanel = @"Onegram.ClassicPlayer.GlassPanel";
NSString *const TGOnegramSettingClassicPlayerMiniCover = @"Onegram.ClassicPlayer.MiniCover";
NSString *const TGOnegramSettingClassicPlayerMiniShape = @"Onegram.ClassicPlayer.MiniShape";
NSString *const TGOnegramSettingClassicPlayerMiniProgress = @"Onegram.ClassicPlayer.MiniProgress";
NSString *const TGOnegramSettingClassicPlayerMiniColors = @"Onegram.ClassicPlayer.MiniColors";
NSString *const TGOnegramSettingClassicPlayerMiniAlign = @"Onegram.ClassicPlayer.MiniAlign";
NSString *const TGOnegramSettingClassicPlayerMiniCompact = @"Onegram.ClassicPlayer.MiniCompact";
NSString *const TGOnegramSettingClassicPlayerMiniArtist = @"Onegram.ClassicPlayer.MiniArtist";
NSString *const TGOnegramSettingClassicPlayerMiniPrevious = @"Onegram.ClassicPlayer.MiniPrevious";
NSString *const TGOnegramSettingClassicPlayerMiniNext = @"Onegram.ClassicPlayer.MiniNext";
NSString *const TGOnegramSettingClassicPlayerMiniClose = @"Onegram.ClassicPlayer.MiniClose";
NSString *const TGOnegramSettingClassicPlayerMiniGlassShape = @"Onegram.ClassicPlayer.MiniGlassShape";
NSString *const TGOnegramSettingClassicPlayerMiniGlassTint = @"Onegram.ClassicPlayer.MiniGlassTint";
NSString *const TGOnegramSettingBrandedPlayerCenter = @"Onegram.BrandedPlayer.Center";
NSString *const TGOnegramSettingBrandedPlayerDisplay = @"Onegram.BrandedPlayer.Display";
NSString *const TGOnegramSettingBrandedPlayerDisplayCover = @"Onegram.BrandedPlayer.DisplayCover";
NSString *const TGOnegramSettingBrandedPlayerTitleAlign = @"Onegram.BrandedPlayer.TitleAlign";
NSString *const TGOnegramSettingBrandedPlayerTime = @"Onegram.BrandedPlayer.Time";
NSString *const TGOnegramSettingBrandedPlayerKnob = @"Onegram.BrandedPlayer.Knob";
NSString *const TGOnegramSettingBrandedPlayerControlsSize = @"Onegram.BrandedPlayer.ControlsSize";
NSString *const TGOnegramSettingBrandedPlayerShowModes = @"Onegram.BrandedPlayer.ShowModes";
NSString *const TGOnegramSettingBrandedPlayerShowVolume = @"Onegram.BrandedPlayer.ShowVolume";
NSString *const TGOnegramSettingBrandedPlayerShowRowIcon = @"Onegram.BrandedPlayer.ShowRowIcon";
NSString *const TGOnegramSettingBrandedPlayerShowRowDuration = @"Onegram.BrandedPlayer.ShowRowDuration";
NSString *const TGOnegramSettingBrandedPlayerMiniDisplay = @"Onegram.BrandedPlayer.MiniDisplay";
NSString *const TGOnegramSettingBrandedPlayerMiniIcon = @"Onegram.BrandedPlayer.MiniIcon";
NSString *const TGOnegramSettingBrandedPlayerMiniTime = @"Onegram.BrandedPlayer.MiniTime";
NSString *const TGOnegramSettingBrandedPlayerMiniProgress = @"Onegram.BrandedPlayer.MiniProgress";
NSString *const TGOnegramSettingBrandedPlayerMiniNext = @"Onegram.BrandedPlayer.MiniNext";
NSString *const TGOnegramSettingBrandedPlayerMiniClose = @"Onegram.BrandedPlayer.MiniClose";

typedef struct {
    NSInteger minimum;
    NSInteger maximum;
} TGOnegramSettingRange;

static pthread_mutex_t TGOnegramSettingsMutex = PTHREAD_MUTEX_INITIALIZER;

static NSValue *TGOnegramSettingRangeValue(NSInteger minimum, NSInteger maximum)
{
    TGOnegramSettingRange range = { minimum, maximum };
    return [NSValue valueWithBytes:&range objCType:@encode(TGOnegramSettingRange)];
}

static bool TGOnegramIsStackedMark(unichar character)
{
    return (character >= 0x0300 && character <= 0x036F) || (character >= 0x0483 && character <= 0x0489) || (character >= 0x1AB0 && character <= 0x1AFF) || (character >= 0x1DC0 && character <= 0x1DFF) || (character >= 0x20D0 && character <= 0x20FF) || (character >= 0xFE20 && character <= 0xFE2F);
}

NSString *TGOnegramDisplayText(NSString *text)
{
    if (text.length < 4 || ![TGOnegramSettings boolForKey:TGOnegramSettingGeneralFilterZalgo])
        return text;
    NSUInteger length = text.length;
    unichar *buffer = (unichar *)malloc(sizeof(unichar) * length);
    if (buffer == NULL)
        return text;
    [text getCharacters:buffer range:NSMakeRange(0, length)];
    bool changed = false;
    NSUInteger run = 0;
    for (NSUInteger index = 0; index < length; index++)
    {
        if (TGOnegramIsStackedMark(buffer[index]))
        {
            run++;
            if (run > 2)
            {
                buffer[index] = 0x2060;
                changed = true;
            }
        }
        else
        {
            run = 0;
        }
    }
    NSString *result = changed ? [[NSString alloc] initWithCharacters:buffer length:length] : text;
    free(buffer);
    return result;
}

NSString *const TGOnegramSlowmodeWaitNotification = @"TGOnegramSlowmodeWaitNotification";

static volatile int32_t TGOnegramScreenCaptured = 0;

static bool TGOnegramComputeScreenCaptured(void)
{
    SEL screensSelector = NSSelectorFromString(@"screens");
    if ([[UIScreen class] respondsToSelector:screensSelector])
    {
        NSArray *screens = ((NSArray *(*)(id, SEL))objc_msgSend)([UIScreen class], screensSelector);
        if (screens.count > 1)
            return true;
    }
    UIScreen *mainScreen = [UIScreen mainScreen];
    SEL capturedSelector = NSSelectorFromString(@"isCaptured");
    if ([mainScreen respondsToSelector:capturedSelector])
        return ((BOOL (*)(id, SEL))objc_msgSend)(mainScreen, capturedSelector);
    return false;
}

static void TGOnegramUpdateScreenCaptured(void)
{
    int32_t captured = TGOnegramComputeScreenCaptured() ? 1 : 0;
    if (OSAtomicCompareAndSwap32Barrier(1 - captured, captured, &TGOnegramScreenCaptured) && [TGOnegramSettings boolForKey:TGOnegramSettingGeneralStreamerAuto] && ![TGOnegramSettings boolForKey:TGOnegramSettingGeneralStreamerMode])
        [[NSNotificationCenter defaultCenter] postNotificationName:TGOnegramSettingsDidChangeNotification object:nil userInfo:@{TGOnegramSettingsChangedKey: TGOnegramSettingGeneralStreamerMode}];
}

static void TGOnegramStartScreenCaptureMonitoring(void)
{
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        dispatch_block_t start = ^
        {
            NSMutableArray *names = [[NSMutableArray alloc] init];
            if (iosMajorVersion() < 4)
                return;
            {
                [names addObject:@"UIScreenDidConnectNotification"];
                [names addObject:@"UIScreenDidDisconnectNotification"];
            }
            if (iosMajorVersion() >= 11)
                [names addObject:@"UIScreenCapturedDidChangeNotification"];
            for (NSString *name in names)
            {
                [[NSNotificationCenter defaultCenter] addObserverForName:name object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(__unused NSNotification *notification)
                {
                    TGOnegramUpdateScreenCaptured();
                }];
            }
            TGOnegramUpdateScreenCaptured();
        };
        if ([NSThread isMainThread])
            start();
        else
            dispatch_async(dispatch_get_main_queue(), start);
    });
}

bool TGOnegramStreamerMode(void)
{
    if ([TGOnegramSettings boolForKey:TGOnegramSettingGeneralStreamerMode])
        return true;
    if (![TGOnegramSettings boolForKey:TGOnegramSettingGeneralStreamerAuto])
        return false;
    TGOnegramStartScreenCaptureMonitoring();
    return TGOnegramScreenCaptured != 0;
}

static NSString *TGOnegramMaskedPhone(NSString *formattedPhone);

NSString *TGOnegramOwnPhoneDisplay(NSString *formattedPhone)
{
    if (formattedPhone.length == 0 || (![TGOnegramSettings boolForKey:TGOnegramSettingGeneralHidePhone] && !TGOnegramStreamerMode()))
        return formattedPhone;
    return TGOnegramMaskedPhone(formattedPhone);
}

NSString *TGOnegramPhoneDisplay(NSString *formattedPhone)
{
    if (formattedPhone.length == 0 || !TGOnegramStreamerMode())
        return formattedPhone;
    return TGOnegramMaskedPhone(formattedPhone);
}

static NSString *TGOnegramMaskedPhone(NSString *formattedPhone)
{
    NSMutableString *result = [[NSMutableString alloc] init];
    for (NSUInteger index = 0; index < formattedPhone.length; index++)
    {
        unichar character = [formattedPhone characterAtIndex:index];
        if ([[NSCharacterSet whitespaceCharacterSet] characterIsMember:character])
            [result appendString:@" "];
        else
            [result appendString:@"\u2022"];
    }
    return result;
}

int32_t TGOnegramDatacenterForPhotoUrl(NSString *photoUrl)
{
    if (photoUrl.length == 0)
        return 0;
    NSString *peerPhotoPrefix = @"peerphoto:";
    if ([photoUrl hasPrefix:peerPhotoPrefix])
        return [[photoUrl substringFromIndex:peerPhotoPrefix.length] intValue];
    int datacenterId = 0;
    int64_t volumeId = 0;
    int localId = 0;
    int64_t secret = 0;
    return extractFileUrlComponents(photoUrl, &datacenterId, &volumeId, &localId, &secret) ? datacenterId : 0;
}

NSString *TGOnegramEditedLabel(void)
{
    NSString *custom = [[TGOnegramSettings stringForKey:TGOnegramSettingHistoryEditedMarkText] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (custom.length != 0)
        return custom;
    return [TGOnegramSettings boolForKey:TGOnegramSettingMessagesEditedPencil] ? @"\u270E" : TGLocalized(@"Conversation.MessageEditedLabel");
}

bool TGOnegramSettingAffectsMessageAppearance(NSString *key)
{
    static NSSet *keys = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        keys = [[NSSet alloc] initWithObjects:TGOnegramSettingMessagesAnimatedEmoji, TGOnegramSettingMessagesAnimatedStickers, TGOnegramSettingMessagesStickerScale, TGOnegramSettingMessagesHideStickerTime, TGOnegramSettingMessagesReplyAuthorColor, TGOnegramSettingMessagesEditedPencil, TGOnegramSettingHistoryDeletedMarkText, TGOnegramSettingHistoryEditedMarkText, TGOnegramSettingFiltersAction, TGOnegramSettingMessagesWidePosts, TGOnegramSettingMessagesBubbleTails, TGOnegramSettingMessagesHideShareButton, TGOnegramSettingMessagesForwardCount, TGOnegramSettingMessagesStickerShape, nil];
    });
    return key != nil && [keys containsObject:key];
}

bool TGOnegramUsesExactNumbers(void)
{
    return [TGOnegramSettings boolForKey:TGOnegramSettingGeneralExactNumbers];
}

bool TGOnegramHapticsEnabled(void)
{
    return [TGOnegramSettings boolForKey:TGOnegramSettingGeneralInAppVibration];
}

bool TGOnegramModernInterfaceAvailable(void)
{
    return TGCurrentInterfaceStyle() == 0 && ![TGPresentation glossyMessagesStyle];
}

bool TGOnegramModernInterfaceEnabled(void)
{
    return TGOnegramModernInterfaceAvailable() && [TGOnegramSettings boolForKey:TGOnegramSettingInterfaceModern];
}

NSString *TGOnegramExactCountString(int64_t count)
{
    static NSNumberFormatter *formatter = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        formatter = [[NSNumberFormatter alloc] init];
        formatter.numberStyle = NSNumberFormatterDecimalStyle;
        formatter.usesGroupingSeparator = true;
    });
    @synchronized (formatter)
    {
        return [formatter stringFromNumber:@(count)] ?: [[NSString alloc] initWithFormat:@"%lld", count];
    }
}

@implementation TGOnegramSettings

+ (void)startApplyingRuntimeSettings
{
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        [self applyRuntimeSettings];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(runtimeSettingsChanged:) name:TGOnegramSettingsDidChangeNotification object:nil];
    });
}

+ (void)runtimeSettingsChanged:(NSNotification *)notification
{
    [self applyRuntimeSettings];
    [self runtimeSettingChanged:notification.userInfo[TGOnegramSettingsChangedKey]];
}

+ (void)runtimeSettingChanged:(NSString *)key
{
    if ([key isEqualToString:TGOnegramSettingMessagesBubbleRadius] || [key isEqualToString:TGOnegramSettingMessagesBubbleTails])
        [TGPresentation refreshAssets];
    else if ([key isEqualToString:TGOnegramSettingAppearanceNightSurface] || [key isEqualToString:TGOnegramSettingAppearanceSeparators])
        [TGPresentation reloadCustomColors];
    else if ([key isEqualToString:TGOnegramSettingGhostNoContentRead])
        [self offerSendingSuppressedReceipts];
}

+ (NSInteger)sentPhotoMaximumSide
{
    if ([self boolForKey:TGOnegramSettingMessagesHDPhotos] && OGDevicePhysicalMemory() >= 200ULL * 1024ULL * 1024ULL)
        return 2560;
    return 1280;
}

+ (void)offerSendingSuppressedReceipts
{
    if ([self boolForKey:TGOnegramSettingGhostNoContentRead])
        return;
    NSUInteger count = [TGOnegramGhostReceipts pendingReceiptCount];
    if (count == 0)
        return;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        NSString *message = [[NSString alloc] initWithFormat:TGLocalized(@"OnegramGhost.PendingReceipts"), (unsigned long)count];
        [TGCustomAlertView presentAlertWithTitle:nil message:message cancelButtonTitle:TGLocalized(@"OnegramGhost.PendingReceiptsKeep") okButtonTitle:TGLocalized(@"OnegramGhost.PendingReceiptsSend") completionBlock:^(bool okButtonPressed)
        {
            if (okButtonPressed)
                [TGOnegramGhostReceipts sendSuppressedReceiptsIfAllowed];
        }];
    });
}

+ (void)applyRuntimeSettings
{
    [TGDateUtils setShowsSeconds:[self boolForKey:TGOnegramSettingGeneralShowSeconds]];
    [TGDateUtils setPrefersExactLastSeen:[self boolForKey:TGOnegramSettingGeneralExactLastSeen]];
    [TGDateUtils setTimeZoneOffsetOverride:[self boolForKey:TGOnegramSettingGeneralTimeZoneManual] minutes:[self integerForKey:TGOnegramSettingGeneralTimeZoneOffset]];
    NSInteger roundness = [self integerForKey:TGOnegramSettingAppearanceAvatarRoundness];
    [TGLetteredAvatarView setCornerRoundness:roundness < 0 ? -1.0f : (CGFloat)roundness / 100.0f];
    [TGNightPresentationPallete setSurfaceTone:[self integerForKey:TGOnegramSettingAppearanceNightSurface]];
    [TGPresentationCustomColors setSeparatorsHidden:![self boolForKey:TGOnegramSettingAppearanceSeparators]];
    TGPhotoEditorSetResultImageMaximumSide((CGFloat)[self sentPhotoMaximumSide]);
}

+ (NSDictionary *)defaults
{
    static NSDictionary *defaults = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        defaults = @{
            TGOnegramSettingGeneralShowSeconds: @false,
            TGOnegramSettingGeneralTimeZoneManual: @false,
            TGOnegramSettingGeneralTimeZoneOffset: @0,
            TGOnegramSettingGeneralExactNumbers: @false,
            TGOnegramSettingGeneralExactLastSeen: @false,
            TGOnegramSettingGeneralFilterZalgo: @false,
            TGOnegramSettingGeneralHidePhone: @false,
            TGOnegramSettingGeneralNewChats: @true,
            TGOnegramSettingGeneralMessageMenuStyle: @0,
            TGOnegramSettingGeneralMessageMenuTelegramDesign: @false,
            TGOnegramSettingGeneralBrowser: @0,
            TGOnegramSettingInterfaceModern: @false,
            TGOnegramSettingGeneralShowPeerIds: @false,
            TGOnegramSettingGeneralHideArchive: @false,
            TGOnegramSettingGeneralDisableUnarchiveSwipe: @false,
            TGOnegramSettingTranslatorShowButton: @false,
            TGOnegramSettingTranslatorProvider: @0,
            TGOnegramSettingTranslatorTargetLanguage: @"",
            TGOnegramSettingTranslatorSkipLanguages: @[],
            TGOnegramSettingTranslatorLLMEndpoint: @"https://api.openai.com/v1",
            TGOnegramSettingTranslatorLLMModel: @"gpt-4o-mini",
            TGOnegramSettingChatListCompact: @false,
            TGOnegramSettingChatListTitleMode: @0,
            TGOnegramSettingChatListCustomTitle: @"",
            TGOnegramSettingChatListHideSearch: @false,
            TGOnegramSettingChatListHideAllChatsTab: @false,
            TGOnegramSettingChatListFolderTags: @0,
            TGOnegramSettingMessagesBubbleRadius: @(-1),
            TGOnegramSettingMessagesStickerScale: @100,
            TGOnegramSettingMessagesHideStickerTime: @false,
            TGOnegramSettingMessagesAnimatedEmoji: @true,
            TGOnegramSettingMessagesAnimatedStickers: @true,
            TGOnegramSettingMessagesReplyAuthorColor: @false,
            TGOnegramSettingMessagesDoubleTapIncoming: @0,
            TGOnegramSettingMessagesDoubleTapOutgoing: @0,
            TGOnegramSettingRaiseToListen: @true,
            TGOnegramSettingRaiseToRecord: @true,
            TGOnegramSettingPauseMusicOnRecording: @true,
            TGOnegramSettingOpenStreetMap: @true,
            TGOnegramSettingSecretChatMapSource: @0,
            TGOnegramSettingMessagesQuickReaction: @"❤️",
            TGOnegramSettingMessagesEditedPencil: @false,
            TGOnegramSettingMessagesMenuHiddenActions: @[],
            TGOnegramSettingMessagesMenuExtraActions: @[],
            TGOnegramSettingMessagesMenuScale: @100,
            TGOnegramSettingAppearanceAvatarRoundness: @(-1),
            TGOnegramSettingAppearanceRoundChatAvatar: @true,
            TGOnegramSettingAppearanceSnowfall: @(-1),
            TGOnegramSettingAppearanceNightSurface: @0,
            TGOnegramSettingAppearanceSeparators: @true,
            TGOnegramSettingCurrentGlass: @0,
            TGOnegramSettingConfirmCalls: @false,
            TGOnegramSettingConfirmLinks: @0,
            TGOnegramSettingConfirmVoiceMessages: @false,
            TGOnegramSettingMessagesDeleteForMe: @false,
            TGOnegramSettingGhostNoContentRead: @false,
            TGOnegramSettingHistoryCopyProtected: @false,
            TGOnegramSettingHistoryFadeDeleted: @true,
            TGOnegramSettingGhostReadOnSend: @true,
            TGOnegramSettingPowerSavingPerformanceClass: @0,
            TGOnegramSettingPowerSavingCalls: @true,
            TGOnegramSettingPowerSavingAutoDownload: @true,
            TGOnegramSettingPowerSavingFrameRate: @true,
            TGOnegramSettingHistoryDeletedBots: @false,
            TGOnegramSettingHistoryDeletedChannels: @false,
            TGOnegramSettingHistoryDeletedGroups: @true,
            TGOnegramSettingHistoryDeletedPrivate: @true,
            TGOnegramSettingGeneralLocalPremium: @false,
            TGOnegramSettingMessagesPaidReactionAnonymous: @false,
            TGOnegramSettingConfirmBotCommands: @false,
            TGOnegramSettingConfirmRepeat: @true,
            TGOnegramSettingMessagesCommaAfterMention: @false,
            TGOnegramSettingInterfaceHideContactsTab: @false,
            TGOnegramSettingInterfaceTabOrder: @[],
            TGOnegramSettingInterfaceTabChats: @[],
            TGOnegramSettingInterfaceMusicTab: @-1,
            TGOnegramSettingMessagesHideReactionsChannels: @false,
            TGOnegramSettingMessagesHideReactionsGroups: @false,
            TGOnegramSettingMessagesHideReactionsPrivate: @false,
            TGOnegramSettingMessagesForwardNoAuthor: @false,
            TGOnegramSettingPowerSavingEffects: @true,
            TGOnegramSettingPowerSavingGifs: @true,
            TGOnegramSettingPowerSavingEmoji: @true,
            TGOnegramSettingPowerSavingStickers: @true,
            TGOnegramSettingPowerSavingThreshold: @20,
            TGOnegramSettingPowerSavingMode: @1,
            TGOnegramSettingFiltersPatterns: @[],
            TGOnegramSettingFiltersEnabled: @false,
            TGOnegramSettingHistorySaveEdits: @false,
            TGOnegramSettingHistorySaveDeleted: @false,
            TGOnegramSettingGhostNoStories: @false,
            TGOnegramSettingGhostOffline: @false,
            TGOnegramSettingGhostNoTyping: @false,
            TGOnegramSettingGhostNoRead: @false,
            TGOnegramSettingConfirmMedia: @false,
            TGOnegramSettingConfirmVotes: @false,
            TGOnegramSettingConfirmForward: @false,
            TGOnegramSettingConfirmInlineResults: @false,
            TGOnegramSettingConfirmReactions: @false,
            TGOnegramSettingConfirmJoin: @false,
            TGOnegramSettingFiltersChatActions: @[],
            TGOnegramSettingPlayerPitch: @0,
            TGOnegramSettingPlayerCrossfade: @0,
            TGOnegramSettingMessagesSlowmodeAutoSend: @true,
            TGOnegramSettingMessagesRememberPressedButtons: @true,
            TGOnegramSettingMessagesFactCheckInline: @true,
            TGOnegramSettingConfirmVideoMessages: @false,
            TGOnegramSettingConfirmContacts: @false,
            TGOnegramSettingConfirmLocation: @false,
            TGOnegramSettingAccountScopeMessages: @false,
            TGOnegramSettingAccountScopeTranslator: @false,
            TGOnegramSettingAccountScopeChatList: @false,
            TGOnegramSettingAccountScopeNotifications: @false,
            TGOnegramSettingAccountScopeFilters: @false,
            TGOnegramSettingChatListFolderTabsBottom: @false,
            TGOnegramSettingChatListFolderExplicitCounters: @false,
            TGOnegramSettingMediaPiPSwipe: @true,
            TGOnegramSettingChannelBottomButton: @0,
            TGOnegramSettingNotificationsPinnedNever: @[],
            TGOnegramSettingNotificationsPinnedAlways: @[],
            TGOnegramSettingNotificationsMentionsNever: @[],
            TGOnegramSettingNotificationsMentionsAlways: @[],
            TGOnegramSettingContactsMutualBadge: @true,
            TGOnegramSettingStickersStandardEmojiFirst: @false,
            TGOnegramSettingStickersExtendedFaved: @false,
            TGOnegramSettingMessagesEmojiHints: @false,
            TGOnegramSettingGhostIndicator: @true,
            TGOnegramSettingGeneralStreamerAuto: @true,
            TGOnegramSettingMediaFasterTransfers: @0,
            TGOnegramSettingGeneralBotAPIIds: @0,
            TGOnegramSettingGeneralSharedMediaTab: @0,
            TGOnegramSettingGeneralInAppVibration: @true,
            TGOnegramSettingChatListArchivePull: @false,
            TGOnegramSettingChatListRememberFolder: @true,
            TGOnegramSettingMessagesHideShareButton: @false,
            TGOnegramSettingMessagesForwardCount: @false,
            TGOnegramSettingMessagesHideGreeting: @false,
            TGOnegramSettingMessagesStickerShape: @0,
            TGOnegramSettingMessagesChatTranslate: @true,
            TGOnegramSettingMessagesChatThemes: @true,
            TGOnegramSettingMessagesAdminShortcuts: @true,
            TGOnegramSettingMessagesNextChannel: @true,
            TGOnegramSettingMessagesNextTopic: @true,
            TGOnegramSettingMediaRoundZoom: @false,
            TGOnegramSettingMediaHideCameraTile: @false,
            TGOnegramSettingMediaOriginalQuality: @false,
            TGOnegramSettingMediaFasterUploads: @true,
            TGOnegramSettingAIEnabled: @true,
            TGOnegramSettingPluginsPinned: @[],
            TGOnegramSettingPluginsUnknownSources: @true,
            TGOnegramSettingPluginsConfirmSensitive: @true,
            TGOnegramSettingPlayerLastFMScrobble: @false,
            TGOnegramSettingMediaVideoAutoPiP: @true,
            TGOnegramSettingMediaVideoStartMuted: @false,
            TGOnegramSettingMediaRoundCamera: @0,
            TGOnegramSettingMediaRoundCameraRemember: @false,
            TGOnegramSettingChatListFolderTabStyle: @0,
            TGOnegramSettingMessagesWidePosts: @true,
            TGOnegramSettingMessagesBubbleTails: @true,
            TGOnegramSettingChatListThreeLines: @false,
            TGOnegramSettingMessagesSwipeAction: @0,
            TGOnegramSettingProxyDisableOnVPN: @false,
            TGOnegramSettingProxyNetworkRule: @0,
            TGOnegramSettingConfirmPayments: @false,
            TGOnegramSettingNotificationsNoPinned: @false,
            TGOnegramSettingNotificationsNoMentions: @false,
            TGOnegramSettingChatListFolderCounters: @true,
            TGOnegramSettingChatListOnlineDot: @false,
            TGOnegramSettingChatListHideStories: @false,
            TGOnegramSettingStickersExtendedRecent: @false,
            TGOnegramSettingPlayerPreservePitch: @true,
            TGOnegramSettingMediaPauseVideoOnMinimize: @false,
            TGOnegramSettingMediaSeekInterval: @2,
            TGOnegramSettingMessagesForwardNoCaption: @false,
            TGOnegramSettingMessagesCleanLinks: @false,
            TGOnegramSettingAIRoles: @[],
            TGOnegramSettingTranslatorLLMPrompt: @"",
            TGOnegramSettingGeneralStreamerMode: @false,
            TGOnegramSettingGhostPerAccount: @false,
            TGOnegramSettingHistoryEditedMarkText: @"",
            TGOnegramSettingHistoryDeletedMarkText: @"",
            TGOnegramSettingHistoryLimit: @1,
            TGOnegramSettingFiltersAction: @0,
            TGOnegramSettingFiltersMetadata: @false,
            TGOnegramSettingFiltersTranslit: @false,
            TGOnegramSettingFiltersWholeWord: @false,
            TGOnegramSettingSwipeArchive: @YES,
            TGOnegramSettingSwipeRead: @NO,
            TGOnegramSettingSwipeMute: @YES,
            TGOnegramSettingSwipePin: @YES,
            TGOnegramSettingProxyAutoSwitch: @NO,
            TGOnegramSettingInputCalculator: @YES,
            TGOnegramSettingInputHideSendAs: @NO,
            TGOnegramSettingInputSendWithReturn: @NO,
            TGOnegramSettingTranscriptionLanguage: @"",
            TGOnegramSettingTranscriptionModel: @"whisper-1",
            TGOnegramSettingTranscriptionEndpoint: @"https://api.openai.com/v1",
            TGOnegramSettingTranscriptionProvider: @0,
            TGOnegramSettingTranscriptionOfflineOnly: @false,
            TGOnegramSettingTranslatorOutgoingLanguage: @"en",
            TGOnegramSettingMessagesHideKeyboardOnScroll: @false,
            TGOnegramSettingConfirmGifs: @false,
            TGOnegramSettingConfirmStickers: @false,
            TGOnegramSettingMessagesHDPhotos: @false,
            TGOnegramSettingHistoryDeletedOutgoing: @false,
            TGOnegramSettingFiltersNotifications: @true,
            TGOnegramSettingFiltersHideBlocked: @false,
            TGOnegramSettingFiltersChatRules: @[],
            TGOnegramSettingFiltersHiddenUsers: @[],
            TGOnegramSettingGhostChatListToggle: @false,
            TGOnegramSettingGhostStoryPrompt: @false,
            TGOnegramSettingGhostSilentSend: @0,
            TGOnegramSettingGhostReadOnInteract: @false,
            TGOnegramSettingGhostTypingRules: @[],
            TGOnegramSettingGhostReadRules: @[],
            TGOnegramSettingMessagesTranscribeButton: @true,
            TGOnegramSettingMessagesNoAutoNextVoice: @false,
            TGOnegramSettingMessagesDustDelete: @true,
            TGOnegramSettingMessagesNoLinkPreview: @false,
            TGOnegramSettingMessagesPollResultsFirst: @false,
            TGOnegramSettingMessagesPauseVoiceOnMinimize: @false,
            TGOnegramSettingMessagesPauseRoundOnMinimize: @false,
            TGOnegramSettingMaterialLoading: @false,
            TGOnegramSettingMaterialSliders: @false,
            TGOnegramSettingMaterialSwitches: @false,
            TGOnegramSettingMaterialChatHeader: @false,
            TGOnegramSettingMaterialNavigationBar: @false,
            TGOnegramSettingMaterialFloatingButton: @false,
            TGOnegramSettingMaterialProfileButtons: @false,
            TGOnegramSettingMaterialChatLook: @0,
            TGOnegramSettingMaterialRotatingAvatars: OGDeviceTierCurrent() == OGDeviceTierLow ? @false : @true,
            TGOnegramSettingPlayerMaterial: @true,
            TGOnegramSettingPlayerMaterialMini: @true,
            TGOnegramSettingPlayerStyleCover: @0,
            TGOnegramSettingPlayerStyleCoverSize: @100,
            TGOnegramSettingPlayerStyleCoverRadius: @28,
            TGOnegramSettingPlayerStyleDiscSpin: @true,
            TGOnegramSettingPlayerStyleCoverSwipe: @true,
            TGOnegramSettingPlayerStyleCoverExtend: @true,
            TGOnegramSettingPlayerStyleTitleAlign: @0,
            TGOnegramSettingPlayerStyleTitleSize: @1,
            TGOnegramSettingPlayerStyleTitleAbove: @false,
            TGOnegramSettingPlayerStyleOrder: @"",
            TGOnegramSettingPlayerStyleShowActions: @true,
            TGOnegramSettingPlayerStyleActionsStyle: @0,
            TGOnegramSettingPlayerStyleShowModes: @true,
            TGOnegramSettingPlayerStyleShowLike: @true,
            TGOnegramSettingPlayerStyleShowSource: @true,
            TGOnegramSettingPlayerStyleWavy: @true,
            TGOnegramSettingPlayerStyleControlsSize: @1,
            TGOnegramSettingPlayerStyleColors: @0,
            TGOnegramSettingPlayerStyleBackground: @0,
            TGOnegramSettingPlayerStyleMiniCover: @0,
            TGOnegramSettingPlayerStyleMiniShape: @0,
            TGOnegramSettingPlayerStyleMiniProgress: @0,
            TGOnegramSettingPlayerStyleMiniColors: @0,
            TGOnegramSettingPlayerStyleMiniCompact: @false,
            TGOnegramSettingPlayerStyleMiniArtist: @true,
            TGOnegramSettingPlayerStyleMiniPrevious: @false,
            TGOnegramSettingPlayerStyleMiniNext: @true,
            TGOnegramSettingPlayerStyleMiniClose: @true,
            TGOnegramSettingClassicPlayerCover: @0,
            TGOnegramSettingClassicPlayerCoverSize: @100,
            TGOnegramSettingClassicPlayerCoverRadius: @10,
            TGOnegramSettingClassicPlayerDiscSpin: @true,
            TGOnegramSettingClassicPlayerCoverSwipe: @true,
            TGOnegramSettingClassicPlayerCoverFlow: @true,
            TGOnegramSettingClassicPlayerCoverShrink: @true,
            TGOnegramSettingClassicPlayerCoverFade: @true,
            TGOnegramSettingClassicPlayerColors: @0,
            TGOnegramSettingClassicPlayerBackground: @1,
            TGOnegramSettingClassicPlayerTitleAbove: @false,
            TGOnegramSettingClassicPlayerTitleAlign: @0,
            TGOnegramSettingClassicPlayerTitleSize: @1,
            TGOnegramSettingClassicPlayerOrder: @"",
            TGOnegramSettingClassicPlayerWavy: @false,
            TGOnegramSettingClassicPlayerHandle: @true,
            TGOnegramSettingClassicPlayerTrackSize: @1,
            TGOnegramSettingClassicPlayerControlsSize: @1,
            TGOnegramSettingClassicPlayerShowModes: @true,
            TGOnegramSettingClassicPlayerShowLyrics: @true,
            TGOnegramSettingClassicPlayerShowQueue: @true,
            TGOnegramSettingClassicPlayerActionsStyle: @0,
            TGOnegramSettingClassicPlayerShowFormat: @true,
            TGOnegramSettingClassicPlayerShowLike: @true,
            TGOnegramSettingClassicPlayerShowSearch: @true,
            TGOnegramSettingClassicPlayerShowShare: @true,
            TGOnegramSettingClassicPlayerGlassButtons: @true,
            TGOnegramSettingClassicPlayerGlassPanel: @false,
            TGOnegramSettingClassicPlayerMiniCover: @0,
            TGOnegramSettingClassicPlayerMiniShape: @0,
            TGOnegramSettingClassicPlayerMiniProgress: @0,
            TGOnegramSettingClassicPlayerMiniColors: @0,
            TGOnegramSettingClassicPlayerMiniAlign: @0,
            TGOnegramSettingClassicPlayerMiniCompact: @false,
            TGOnegramSettingClassicPlayerMiniArtist: @true,
            TGOnegramSettingClassicPlayerMiniPrevious: @false,
            TGOnegramSettingClassicPlayerMiniNext: @false,
            TGOnegramSettingClassicPlayerMiniClose: @true,
            TGOnegramSettingClassicPlayerMiniGlassShape: @0,
            TGOnegramSettingClassicPlayerMiniGlassTint: @0,
            TGOnegramSettingBrandedPlayerCenter: @0,
            TGOnegramSettingBrandedPlayerDisplay: @0,
            TGOnegramSettingBrandedPlayerDisplayCover: @false,
            TGOnegramSettingBrandedPlayerTitleAlign: @0,
            TGOnegramSettingBrandedPlayerTime: @0,
            TGOnegramSettingBrandedPlayerKnob: @true,
            TGOnegramSettingBrandedPlayerControlsSize: @1,
            TGOnegramSettingBrandedPlayerShowModes: @true,
            TGOnegramSettingBrandedPlayerShowVolume: @true,
            TGOnegramSettingBrandedPlayerShowRowIcon: @true,
            TGOnegramSettingBrandedPlayerShowRowDuration: @true,
            TGOnegramSettingBrandedPlayerMiniDisplay: @0,
            TGOnegramSettingBrandedPlayerMiniIcon: @0,
            TGOnegramSettingBrandedPlayerMiniTime: @0,
            TGOnegramSettingBrandedPlayerMiniProgress: @false,
            TGOnegramSettingBrandedPlayerMiniNext: @false,
            TGOnegramSettingBrandedPlayerMiniClose: @true
        };
    });
    return defaults;
}

+ (NSDictionary *)ranges
{
    static NSDictionary *ranges = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        ranges = @{
            TGOnegramSettingGeneralTimeZoneOffset: TGOnegramSettingRangeValue(-720, 840),
            TGOnegramSettingTranslatorProvider: TGOnegramSettingRangeValue(0, 5),
            TGOnegramSettingPowerSavingPerformanceClass: TGOnegramSettingRangeValue(0, 3),
            TGOnegramSettingPowerSavingThreshold: TGOnegramSettingRangeValue(5, 80),
            TGOnegramSettingPowerSavingMode: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingGeneralBrowser: TGOnegramSettingRangeValue(0, 8),
            TGOnegramSettingChatListTitleMode: TGOnegramSettingRangeValue(0, 3),
            TGOnegramSettingChatListFolderTags: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingMessagesBubbleRadius: TGOnegramSettingRangeValue(-1, 16),
            TGOnegramSettingMessagesStickerScale: TGOnegramSettingRangeValue(50, 130),
            TGOnegramSettingMessagesMenuScale: TGOnegramSettingRangeValue(70, 130),
            TGOnegramSettingMessagesDoubleTapIncoming: TGOnegramSettingRangeValue(0, 8),
            TGOnegramSettingMessagesDoubleTapOutgoing: TGOnegramSettingRangeValue(0, 9),
            TGOnegramSettingAppearanceAvatarRoundness: TGOnegramSettingRangeValue(-1, 100),
            TGOnegramSettingAppearanceSnowfall: TGOnegramSettingRangeValue(-1, 1),
            TGOnegramSettingAppearanceNightSurface: TGOnegramSettingRangeValue(0, 5),
            TGOnegramSettingGhostSilentSend: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingTranscriptionProvider: TGOnegramSettingRangeValue(0, 3),
            TGOnegramSettingFiltersAction: TGOnegramSettingRangeValue(0, 3),
            TGOnegramSettingHistoryLimit: TGOnegramSettingRangeValue(0, 3),
            TGOnegramSettingMediaSeekInterval: TGOnegramSettingRangeValue(0, 3),
            TGOnegramSettingMediaFasterTransfers: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingProxyNetworkRule: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingMessagesSwipeAction: TGOnegramSettingRangeValue(0, 3),
            TGOnegramSettingChatListFolderTabStyle: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingMediaRoundCamera: TGOnegramSettingRangeValue(0, 1),
            TGOnegramSettingGeneralBotAPIIds: TGOnegramSettingRangeValue(0, 1),
            TGOnegramSettingGeneralSharedMediaTab: TGOnegramSettingRangeValue(0, 3),
            TGOnegramSettingMessagesStickerShape: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingChannelBottomButton: TGOnegramSettingRangeValue(0, 3),
            TGOnegramSettingPlayerPitch: TGOnegramSettingRangeValue(-12, 12),
            TGOnegramSettingPlayerCrossfade: TGOnegramSettingRangeValue(0, 12),
            TGOnegramSettingConfirmLinks: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingPlayerStyleCover: TGOnegramSettingRangeValue(0, 3),
            TGOnegramSettingPlayerStyleCoverSize: TGOnegramSettingRangeValue(60, 100),
            TGOnegramSettingPlayerStyleCoverRadius: TGOnegramSettingRangeValue(0, 48),
            TGOnegramSettingPlayerStyleTitleAlign: TGOnegramSettingRangeValue(0, 1),
            TGOnegramSettingPlayerStyleTitleSize: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingPlayerStyleActionsStyle: TGOnegramSettingRangeValue(0, 1),
            TGOnegramSettingPlayerStyleControlsSize: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingPlayerStyleColors: TGOnegramSettingRangeValue(0, 1),
            TGOnegramSettingPlayerStyleBackground: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingPlayerStyleMiniCover: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingPlayerStyleMiniShape: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingPlayerStyleMiniProgress: TGOnegramSettingRangeValue(0, 3),
            TGOnegramSettingPlayerStyleMiniColors: TGOnegramSettingRangeValue(0, 1),
            TGOnegramSettingClassicPlayerCover: TGOnegramSettingRangeValue(0, 3),
            TGOnegramSettingClassicPlayerCoverSize: TGOnegramSettingRangeValue(60, 100),
            TGOnegramSettingClassicPlayerCoverRadius: TGOnegramSettingRangeValue(0, 48),
            TGOnegramSettingClassicPlayerColors: TGOnegramSettingRangeValue(0, 1),
            TGOnegramSettingClassicPlayerBackground: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingClassicPlayerTitleAlign: TGOnegramSettingRangeValue(0, 1),
            TGOnegramSettingClassicPlayerTitleSize: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingClassicPlayerTrackSize: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingClassicPlayerControlsSize: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingClassicPlayerActionsStyle: TGOnegramSettingRangeValue(0, 1),
            TGOnegramSettingClassicPlayerMiniCover: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingClassicPlayerMiniShape: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingClassicPlayerMiniProgress: TGOnegramSettingRangeValue(0, 3),
            TGOnegramSettingClassicPlayerMiniColors: TGOnegramSettingRangeValue(0, 1),
            TGOnegramSettingClassicPlayerMiniAlign: TGOnegramSettingRangeValue(0, 1),
            TGOnegramSettingClassicPlayerMiniGlassShape: TGOnegramSettingRangeValue(0, 1),
            TGOnegramSettingClassicPlayerMiniGlassTint: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingBrandedPlayerCenter: TGOnegramSettingRangeValue(0, 1),
            TGOnegramSettingBrandedPlayerDisplay: TGOnegramSettingRangeValue(0, 3),
            TGOnegramSettingBrandedPlayerTitleAlign: TGOnegramSettingRangeValue(0, 1),
            TGOnegramSettingBrandedPlayerTime: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingBrandedPlayerControlsSize: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingBrandedPlayerMiniDisplay: TGOnegramSettingRangeValue(0, 3),
            TGOnegramSettingBrandedPlayerMiniIcon: TGOnegramSettingRangeValue(0, 2),
            TGOnegramSettingBrandedPlayerMiniTime: TGOnegramSettingRangeValue(0, 2)
        };
    });
    return ranges;
}

+ (NSMutableDictionary *)cache
{
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSMutableDictionary alloc] init];
    });
    return cache;
}

+ (NSMutableDictionary *)resolvedValuesForUserId:(int64_t)userId
{
    static NSMutableDictionary *resolvedValues = nil;
    static int64_t resolvedUserId = 0;
    if (resolvedValues == nil)
        resolvedValues = [[NSMutableDictionary alloc] init];
    if (resolvedUserId != userId)
    {
        [resolvedValues removeAllObjects];
        resolvedUserId = userId;
    }
    return resolvedValues;
}

+ (NSArray *)accountScopes
{
    static NSArray *scopes = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        scopes = @[
            @[@"Onegram.Ghost.", TGOnegramSettingGhostPerAccount],
            @[@"Onegram.Filters.", TGOnegramSettingAccountScopeFilters],
            @[@"Onegram.Notifications.", TGOnegramSettingAccountScopeNotifications],
            @[@"Onegram.ChatList.", TGOnegramSettingAccountScopeChatList],
            @[@"Onegram.Translator.", TGOnegramSettingAccountScopeTranslator],
            @[@"Onegram.Messages.", TGOnegramSettingAccountScopeMessages]
        ];
    });
    return scopes;
}

+ (NSString *)accountScopeToggleKeyForKey:(NSString *)key
{
    for (NSArray *scope in [self accountScopes])
    {
        if ([key hasPrefix:scope[0]])
            return scope[1];
    }
    return nil;
}

+ (NSString *)storageKeyForKey:(NSString *)key userId:(int64_t)userId
{
    NSString *toggleKey = [self accountScopeToggleKeyForKey:key];
    if (toggleKey == nil)
        return key;
    if (userId == 0)
        return key;
    NSMutableDictionary *cache = [self cache];
    id perAccount = cache[toggleKey];
    if (perAccount == nil)
    {
        perAccount = [[NSUserDefaults standardUserDefaults] objectForKey:toggleKey];
        if (![perAccount isKindOfClass:[NSNumber class]])
            perAccount = [self defaults][toggleKey] ?: @false;
        cache[toggleKey] = perAccount;
    }
    if (![perAccount boolValue])
        return key;
    return [[NSString alloc] initWithFormat:@"%@@%lld", key, (long long)userId];
}

+ (void)resetAccountValuesForScopeToggleKey:(NSString *)toggleKey
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    NSString *prefix = nil;
    for (NSArray *scope in [self accountScopes])
    {
        if ([scope[1] isEqualToString:toggleKey])
            prefix = scope[0];
    }
    if (prefix == nil || userId == 0)
        return;
    NSString *suffix = [[NSString alloc] initWithFormat:@"@%lld", (long long)userId];
    NSMutableArray *changedKeys = [[NSMutableArray alloc] init];
    pthread_mutex_lock(&TGOnegramSettingsMutex);
    NSUserDefaults *userDefaults = [NSUserDefaults standardUserDefaults];
    for (NSString *storedKey in [[userDefaults dictionaryRepresentation] allKeys])
    {
        if (![storedKey hasPrefix:prefix] || ![storedKey hasSuffix:suffix])
            continue;
        [userDefaults removeObjectForKey:storedKey];
        [[self cache] removeObjectForKey:storedKey];
        [changedKeys addObject:[storedKey substringToIndex:storedKey.length - suffix.length]];
    }
    [[self resolvedValuesForUserId:userId] removeAllObjects];
    pthread_mutex_unlock(&TGOnegramSettingsMutex);
    [userDefaults synchronize];
    void (^post)(void) = ^
    {
        for (NSString *key in changedKeys)
            [[NSNotificationCenter defaultCenter] postNotificationName:TGOnegramSettingsDidChangeNotification object:nil userInfo:@{TGOnegramSettingsChangedKey: key}];
    };
    if ([NSThread isMainThread])
        post();
    else
        dispatch_async(dispatch_get_main_queue(), post);
}

+ (id)valueForKey:(NSString *)key ofClass:(Class)valueClass
{
    return [self valueForKey:key ofClass:valueClass userId:TGTelegraphInstance.clientUserId];
}

+ (id)valueForKey:(NSString *)key ofClass:(Class)valueClass userId:(int64_t)userId
{
    pthread_mutex_lock(&TGOnegramSettingsMutex);
    NSMutableDictionary *resolvedValues = [self resolvedValuesForUserId:userId];
    id value = [resolvedValues objectForKey:key];
    if (value != nil)
    {
        pthread_mutex_unlock(&TGOnegramSettingsMutex);
        return value == [NSNull null] ? nil : value;
    }
    NSString *storageKey = [self storageKeyForKey:key userId:userId];
    NSMutableDictionary *cache = [self cache];
    value = cache[storageKey];
    if (value == nil)
    {
        value = [[NSUserDefaults standardUserDefaults] objectForKey:storageKey];
        if (value == nil && ![storageKey isEqualToString:key])
            value = [[NSUserDefaults standardUserDefaults] objectForKey:key];
        if (![value isKindOfClass:valueClass])
            value = [self defaults][key];
        if (value == nil)
            value = [NSNull null];
        cache[storageKey] = value;
    }
    [resolvedValues setObject:value forKey:key];
    pthread_mutex_unlock(&TGOnegramSettingsMutex);
    return value == [NSNull null] ? nil : value;
}

+ (void)storeValue:(id)value forKey:(NSString *)key
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    pthread_mutex_lock(&TGOnegramSettingsMutex);
    NSString *storageKey = [self storageKeyForKey:key userId:userId];
    NSUserDefaults *userDefaults = [NSUserDefaults standardUserDefaults];
    if (value == nil)
        [userDefaults removeObjectForKey:storageKey];
    else
        [userDefaults setObject:value forKey:storageKey];
    [[self cache] removeObjectForKey:storageKey];
    [[self resolvedValuesForUserId:userId] removeAllObjects];
    pthread_mutex_unlock(&TGOnegramSettingsMutex);
    [userDefaults synchronize];

    void (^post)(void) = ^
    {
        [[NSNotificationCenter defaultCenter] postNotificationName:TGOnegramSettingsDidChangeNotification object:nil userInfo:@{TGOnegramSettingsChangedKey: key}];
    };
    if ([NSThread isMainThread])
        post();
    else
        dispatch_async(dispatch_get_main_queue(), post);
}

+ (bool)boolForKey:(NSString *)key
{
    return [[self valueForKey:key ofClass:[NSNumber class]] boolValue];
}

+ (bool)boolForKey:(NSString *)key userId:(int64_t)userId
{
    return [[self valueForKey:key ofClass:[NSNumber class] userId:userId] boolValue];
}

+ (NSArray *)arrayForKey:(NSString *)key userId:(int64_t)userId
{
    return [self valueForKey:key ofClass:[NSArray class] userId:userId] ?: @[];
}

+ (void)setBool:(bool)value forKey:(NSString *)key
{
    [self storeValue:@(value) forKey:key];
}

+ (NSInteger)clampedInteger:(NSInteger)value forKey:(NSString *)key
{
    NSValue *rangeValue = [self ranges][key];
    if (rangeValue == nil)
        return value;
    TGOnegramSettingRange range;
    [rangeValue getValue:&range];
    return MAX(range.minimum, MIN(range.maximum, value));
}

+ (NSInteger)integerForKey:(NSString *)key
{
    return [self clampedInteger:[[self valueForKey:key ofClass:[NSNumber class]] integerValue] forKey:key];
}

+ (void)setInteger:(NSInteger)value forKey:(NSString *)key
{
    [self storeValue:@([self clampedInteger:value forKey:key]) forKey:key];
}

+ (NSString *)stringForKey:(NSString *)key
{
    return [self valueForKey:key ofClass:[NSString class]] ?: @"";
}

+ (void)setString:(NSString *)value forKey:(NSString *)key
{
    [self storeValue:[value copy] forKey:key];
}

+ (NSArray *)arrayForKey:(NSString *)key
{
    return [self valueForKey:key ofClass:[NSArray class]] ?: @[];
}

+ (void)setArray:(NSArray *)value forKey:(NSString *)key
{
    [self storeValue:[value copy] forKey:key];
}

+ (void)resetValueForKey:(NSString *)key
{
    [self storeValue:nil forKey:key];
}

+ (void)resetValuesForKeysWithPrefix:(NSString *)prefix
{
    for (NSString *key in [self defaults])
    {
        if ([key hasPrefix:prefix])
            [self resetValueForKey:key];
    }
}

+ (NSMutableDictionary *)secretQueryForKey:(NSString *)key
{
    NSMutableDictionary *query = [[NSMutableDictionary alloc] init];
    query[(__bridge id)kSecClass] = (__bridge id)kSecClassGenericPassword;
    query[(__bridge id)kSecAttrService] = @"Onegram.Settings";
    query[(__bridge id)kSecAttrAccount] = key;
    return query;
}

+ (NSString *)secretForKey:(NSString *)key
{
    NSMutableDictionary *query = [self secretQueryForKey:key];
    query[(__bridge id)kSecReturnData] = (__bridge id)kCFBooleanTrue;
    query[(__bridge id)kSecMatchLimit] = (__bridge id)kSecMatchLimitOne;
    CFTypeRef result = NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)query, &result) != errSecSuccess || result == NULL)
        return @"";
    NSData *data = (__bridge_transfer NSData *)result;
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
}

+ (void)setSecret:(NSString *)secret forKey:(NSString *)key
{
    NSMutableDictionary *query = [self secretQueryForKey:key];
    SecItemDelete((__bridge CFDictionaryRef)query);
    if (secret.length != 0)
    {
        query[(__bridge id)kSecValueData] = [secret dataUsingEncoding:NSUTF8StringEncoding];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
        if (&kSecAttrAccessible != NULL && &kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly != NULL)
            query[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;
#endif
        SecItemAdd((__bridge CFDictionaryRef)query, NULL);
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:TGOnegramSettingsDidChangeNotification object:nil userInfo:@{TGOnegramSettingsChangedKey: key}];
}

+ (NSString *)exportedSettings
{
    NSMutableDictionary *values = [[NSMutableDictionary alloc] init];
    NSUserDefaults *userDefaults = [NSUserDefaults standardUserDefaults];
    NSDictionary *defaults = [self defaults];
    for (NSString *key in defaults)
    {
        id value = [userDefaults objectForKey:key];
        if (value != nil && [value isKindOfClass:[defaults[key] class]] && ![value isEqual:defaults[key]])
            values[key] = value;
    }
    NSDictionary *document = @{@"format": @"Onegram.Settings", @"version": @1, @"values": values};
    NSString *errorDescription = nil;
    NSData *data = [NSPropertyListSerialization dataFromPropertyList:document format:NSPropertyListXMLFormat_v1_0 errorDescription:&errorDescription];
    if (data == nil)
        return nil;
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

+ (Class)storageClassOfValue:(id)value
{
    if ([value isKindOfClass:[NSNumber class]])
        return [NSNumber class];
    if ([value isKindOfClass:[NSString class]])
        return [NSString class];
    if ([value isKindOfClass:[NSArray class]])
        return [NSArray class];
    if ([value isKindOfClass:[NSDictionary class]])
        return [NSDictionary class];
    if ([value isKindOfClass:[NSData class]])
        return [NSData class];
    return Nil;
}

+ (NSInteger)importSettingsFromString:(NSString *)string
{
    NSData *data = [string dataUsingEncoding:NSUTF8StringEncoding];
    if (data.length == 0)
        return -1;
    NSString *errorDescription = nil;
    NSPropertyListFormat format = NSPropertyListXMLFormat_v1_0;
    id document = [NSPropertyListSerialization propertyListFromData:data mutabilityOption:NSPropertyListImmutable format:&format errorDescription:&errorDescription];
    if (![document isKindOfClass:[NSDictionary class]] || ![document[@"format"] isEqual:@"Onegram.Settings"] || ![document[@"values"] isKindOfClass:[NSDictionary class]])
        return -1;
    NSDictionary *defaults = [self defaults];
    NSInteger applied = 0;
    NSDictionary *values = document[@"values"];
    for (NSString *key in values)
    {
        id defaultValue = defaults[key];
        id value = values[key];
        Class storageClass = [self storageClassOfValue:defaultValue];
        if (defaultValue == nil || storageClass == Nil || ![value isKindOfClass:storageClass])
            continue;
        if ([value isKindOfClass:[NSNumber class]] && [self ranges][key] != nil)
            [self setInteger:[value integerValue] forKey:key];
        else
            [self storeValue:value forKey:key];
        applied++;
    }
    return applied;
}

+ (void)resetAllSettings
{
    NSUserDefaults *userDefaults = [NSUserDefaults standardUserDefaults];
    for (NSString *key in [self defaults])
    {
        if ([userDefaults objectForKey:key] != nil)
            [self storeValue:nil forKey:key];
    }
}

@end
