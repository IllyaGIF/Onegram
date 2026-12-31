#import "TGMaterialChatController.h"
#import "TGReminderMenu.h"
#import "TGNextUnreadChat.h"
#import "TGScheduledMessages.h"

#import "TGMaterialBundle.h"
#import "TGMaterialTheme.h"
#import "TGMaterialImageSource.h"
#import "TGSpoilerThumbnail.h"
#import "TGMaterialChatAttachments.h"
#import "TGMaterialChatMedia.h"
#import "TGMaterialChatKeyboard.h"
#import "TGMaterialChatRecorder.h"

#import <time.h>

#import "../submodules/LegacyComponents/LegacyComponents/ActionStage.h"
#import "../submodules/LegacyComponents/LegacyComponents/SGraphObjectNode.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageHole.h"

#import "TGPresentation.h"
#import "TGGroupInfoController.h"
#import "TGChannelInfoController.h"
#import "TGChannelGroupInfoController.h"
#import "TGDatabase.h"
#import "TGTelegraph.h"
#import "TGInterfaceManager.h"
#import "TGUserSignal.h"
#import "TGConversationSignals.h"
#import "TGChatMessageListSignal.h"
#import "TGSendMessageSignals.h"
#import "TGChannelManagementSignals.h"
#import "TGReplyHeaderActionModel.h"
#import "TGStructuredMediaAttachment.h"
#import "TGDiceMediaAttachment.h"
#import "TGDiceStore.h"
#import "TGChatTargetPicker.h"
#import "TGActionSheet.h"
#import "TGCustomActionSheet.h"
#import "TGOnegramGhostPolicy.h"
#import "TGOnegramSettings.h"
#import "TGQueuedReadChannelMessages.h"
#import "TGGenericModernConversationCompanion.h"
#import "TGForwardTargetController.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGDatabaseMessageDraft.h"
#import "TGCopyProtection.h"
#import "TGScreenshotProtection.h"
#import "TGAppDelegate.h"
#import "TGDialogListController.h"
#import "TGDocumentMediaAttachment+Telegraph.h"
#import "TGDownloadMessagesSignal.h"
#import "TGMessageContextMenu.h"
#import "TGMessageReactionListController.h"
#import "TGMessageReactionMenuBinding.h"
#import "TGMessageReactions.h"
#import "TGMessageReactionsLayout.h"
#import "TGMessageSearchSignals.h"
#import "TGOnegramLockedChats.h"
#import "TGOnegramMessageFilters.h"
#import "TGOnegramTranslatorMarkup.h"
#import "TGPeerNotificationSettingsSignals.h"
#import "TGCustomAlertView.h"
#import "TGCustomEmojiPickerController.h"
#import "TGCustomEmojiSignals.h"
#import "TGNoticeToast.h"
#import "TGPollMediaAttachment.h"
#import "TGPollSignals.h"
#import "TGStickersSignals.h"

static const NSUInteger TGMaterialChatPageSize = 50;
static const int TGMaterialChatPlaceholderColorCount = 7;

static NSString *const TGMaterialChatStatePeer = @"peer";
static NSString *const TGMaterialChatStateReply = @"reply";
static NSString *const TGMaterialChatStateCanSend = @"canSend";
static NSString *const TGMaterialChatStateLoadingEarlier = @"loadingEarlier";
static NSString *const TGMaterialChatStateComposerText = @"composerText";
static NSString *const TGMaterialChatStateComposerRevision = @"composerRevision";
static NSString *const TGMaterialChatStateScrollRevision = @"scrollRevision";
static NSString *const TGMaterialChatStateCanAttach = @"canAttach";
static NSString *const TGMaterialChatStateAppBarHeight = @"appBarHeight";
static NSString *const TGMaterialChatStatePlayerHeight = @"playerHeight";
static NSString *const TGMaterialChatStateDisplaysBack = @"displaysBack";
static NSString *const TGMaterialChatStateNextChat = @"nextChat";
static NSString *const TGMaterialChatStatePanel = @"panel";
static NSString *const TGMaterialChatStatePinned = @"pinned";
static NSString *const TGMaterialChatStatePosition = @"position";
static NSString *const TGMaterialChatStateKeyboard = @"keyboard";
static NSString *const TGMaterialChatStateSharesMessages = @"sharesMessages";
static NSString *const TGMaterialChatStateHasCommands = @"hasCommands";
static NSString *const TGMaterialChatStateCanRecord = @"canRecord";
static NSString *const TGMaterialChatStateRecording = @"recording";
static NSString *const TGMaterialChatStateRecordingLevel = @"recordingLevel";
static NSString *const TGMaterialChatStateInsertion = @"composerInsertion";
static NSString *const TGMaterialChatStateFocusRevision = @"focusRevision";
static NSString *const TGMaterialChatStateSelectionCommand = @"selectionCommand";
static const CGFloat TGMaterialChatComposerHeight = 52.0f;
static const CGFloat TGMaterialChatRoundVideoSide = 200.0f;
static const CGFloat TGMaterialChatMapWidth = 220.0f;
static const CGFloat TGMaterialChatMapHeight = 140.0f;
static const NSUInteger TGMaterialChatMaximumInitialRange = 200;
static const CGFloat TGMaterialChatStickerSide = 160.0f;
static const CGFloat TGMaterialChatAppBarHeight = 56.0f;
static const NSTimeInterval TGMaterialChatTypingReportInterval = 4.0;
static const NSTimeInterval TGMaterialChatGroupingInterval = 5.0 * 60.0;

static NSString *TGMaterialChatString(id value)
{
    return [value isKindOfClass:[NSString class]] ? value : @"";
}

static NSString *TGMaterialChatLocalized(NSString *key, NSString *fallback)
{
    NSString *value = TGLocalized(key);
    return value.length != 0 && ![value isEqualToString:key] ? value : fallback;
}

static NSString *TGMaterialChatSingleLine(NSString *text)
{
    if (text.length == 0)
        return @"";
    NSString *line = [[text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]] componentsJoinedByString:@" "];
    return [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static NSString *TGMaterialChatInitials(NSString *first, NSString *second)
{
    NSMutableString *initials = [[NSMutableString alloc] init];
    for (NSString *part in @[first ?: @"", second ?: @""])
    {
        NSString *trimmed = [part stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (trimmed.length == 0)
            continue;
        NSRange range = [trimmed rangeOfComposedCharacterSequenceAtIndex:0];
        [initials appendString:[[trimmed substringWithRange:range] uppercaseString]];
    }
    return initials;
}

static NSString *TGMaterialChatTitleInitials(NSString *title)
{
    NSMutableArray *words = [[NSMutableArray alloc] init];
    for (NSString *word in [title componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]])
    {
        if (word.length != 0)
            [words addObject:word];
        if (words.count == 2)
            break;
    }
    return TGMaterialChatInitials(words.count > 0 ? words[0] : @"", words.count > 1 ? words[1] : @"");
}

static int TGMaterialChatColorIndex(int64_t peerId)
{
    return (int)(llabs(peerId) % TGMaterialChatPlaceholderColorCount);
}

static CGSize TGMaterialChatThumbnailSize(CGSize dimensions)
{
    const CGFloat maxWidth = 220.0f;
    const CGFloat maxHeight = 280.0f;
    const CGFloat minSide = 100.0f;
    if (dimensions.width < 1.0f || dimensions.height < 1.0f)
        return CGSizeMake(maxWidth, maxWidth * 0.75f);
    CGFloat factor = MIN(maxWidth / dimensions.width, maxHeight / dimensions.height);
    CGSize size = CGSizeMake((CGFloat)floor(dimensions.width * factor), (CGFloat)floor(dimensions.height * factor));
    return CGSizeMake(MIN(maxWidth, MAX(minSide, size.width)), MIN(maxHeight, MAX(minSide, size.height)));
}

static int TGMaterialChatCalendarDay(NSTimeInterval date)
{
    time_t timestamp = (time_t)date;
    struct tm components;
    localtime_r(&timestamp, &components);
    return components.tm_year * 366 + components.tm_yday;
}

static NSString *TGMaterialChatDuration(int duration)
{
    duration = MAX(0, duration);
    return [[NSString alloc] initWithFormat:@"%d:%02d", duration / 60, duration % 60];
}

static NSString *TGMaterialChatMusicTitle(TGDocumentMediaAttachment *document)
{
    for (id attribute in document.attributes)
    {
        if ([attribute isKindOfClass:[TGDocumentAttributeAudio class]])
        {
            NSString *title = ((TGDocumentAttributeAudio *)attribute).title;
            return title.length != 0 ? title : document.fileName;
        }
    }
    return nil;
}

static void TGMaterialChatMediaDescription(TGMessage *message, NSString **title, NSString **icon)
{
    for (id attachment in message.mediaAttachments)
    {
        if ([attachment isKindOfClass:[TGImageMediaAttachment class]])
        {
            *title = TGLocalized(@"Message.Photo");
            *icon = @"image";
            return;
        }
        if ([attachment isKindOfClass:[TGVideoMediaAttachment class]])
        {
            bool round = ((TGVideoMediaAttachment *)attachment).roundMessage;
            *title = round ? TGLocalized(@"Message.VideoMessage") : TGLocalized(@"Message.Video");
            *icon = @"videocam";
            return;
        }
        if ([attachment isKindOfClass:[TGAudioMediaAttachment class]])
        {
            *title = TGLocalized(@"Message.Audio");
            *icon = @"mic";
            return;
        }
        if ([attachment isKindOfClass:[TGLocationMediaAttachment class]])
        {
            *title = TGLocalized(@"Message.Location");
            *icon = @"location_on";
            return;
        }
        if ([attachment isKindOfClass:[TGStructuredMediaAttachment class]])
        {
            *title = [(TGStructuredMediaAttachment *)attachment previewText];
            return;
        }
        if ([attachment isKindOfClass:[TGContactMediaAttachment class]])
        {
            *title = TGLocalized(@"Message.Contact");
            *icon = @"person";
            return;
        }
        if ([attachment isKindOfClass:[TGDocumentMediaAttachment class]])
        {
            TGDocumentMediaAttachment *document = (TGDocumentMediaAttachment *)attachment;
            if ([document isSticker])
            {
                NSString *emoji = nil;
                for (id documentAttribute in document.attributes)
                {
                    if ([documentAttribute isKindOfClass:[TGDocumentAttributeSticker class]])
                        emoji = ((TGDocumentAttributeSticker *)documentAttribute).alt;
                }
                *title = emoji.length != 0 ? [[NSString alloc] initWithFormat:@"%@ %@", emoji, TGLocalized(@"Message.Sticker")] : TGLocalized(@"Message.Sticker");
                *icon = @"emoji_emotions";
            }
            else if ([document isVoice])
            {
                *title = TGLocalized(@"Message.Audio");
                *icon = @"graphic_eq";
            }
            else if ([document isRoundVideo])
            {
                *title = TGLocalized(@"Message.VideoMessage");
                *icon = @"videocam";
            }
            else if ([document isAnimated])
            {
                *title = TGLocalized(@"Message.Animation");
                *icon = @"gif_box";
            }
            else if (TGMaterialChatMusicTitle(document).length != 0)
            {
                *title = TGMaterialChatMusicTitle(document);
                *icon = @"music_note";
            }
            else
            {
                *title = document.fileName.length != 0 ? document.fileName : TGLocalized(@"Message.File");
                *icon = @"description";
            }
            return;
        }
    }
}

static NSString *TGMaterialChatText(TGMessage *message)
{
    return message.text.length != 0 ? message.text : ([message caption] ?: @"");
}

static NSString *TGMaterialChatShortCount(int32_t count)
{
    if (count < 1000)
        return [[NSString alloc] initWithFormat:@"%d", count];
    bool millions = count >= 1000000;
    int32_t tenths = count / (millions ? 100000 : 100);
    NSString *suffix = millions ? @"M" : @"K";
    if (tenths % 10 == 0 || tenths >= 1000)
        return [[NSString alloc] initWithFormat:@"%d%@", tenths / 10, suffix];
    return [[NSString alloc] initWithFormat:@"%d.%d%@", tenths / 10, tenths % 10, suffix];
}

static NSString *TGMaterialChatLinkForResult(id result, NSString **style)
{
    *style = @"link";
    if ([result isKindOfClass:[NSTextCheckingResult class]])
    {
        NSTextCheckingResult *match = result;
        return match.resultType == NSTextCheckingTypePhoneNumber ? [[NSString alloc] initWithFormat:@"tel:%@", match.phoneNumber] : [match.URL absoluteString];
    }
    if (![result isKindOfClass:[TGTextCheckingResult class]])
        return nil;
    TGTextCheckingResult *match = result;
    switch (match.type)
    {
        case TGTextCheckingResultTypeMention:
            return [[NSString alloc] initWithFormat:@"mention://%@", match.contents];
        case TGTextCheckingResultTypeHashtag:
            return [[NSString alloc] initWithFormat:@"hashtag://%@", match.contents];
        case TGTextCheckingResultTypeCashtag:
            return [[NSString alloc] initWithFormat:@"cashtag://%@", match.contents];
        case TGTextCheckingResultTypeCommand:
            return [[NSString alloc] initWithFormat:@"command://%@", match.contents];
        case TGTextCheckingResultTypeLink:
            return [match.contents hasPrefix:@"tg-date://"] ? nil : match.contents;
        case TGTextCheckingResultTypeBold:
        case TGTextCheckingResultTypeUltraBold:
            *style = @"bold";
            return nil;
        case TGTextCheckingResultTypeItalic:
            *style = @"italic";
            return nil;
        case TGTextCheckingResultTypeCode:
            *style = @"code";
            return nil;
        case TGTextCheckingResultTypeUnderline:
            *style = @"underline";
            return nil;
        case TGTextCheckingResultTypeStrikethrough:
            *style = @"strikethrough";
            return nil;
        case TGTextCheckingResultTypeSpoiler:
            *style = @"spoiler";
            return nil;
        default:
            return nil;
    }
}

static NSArray *TGMaterialChatTextFormats(TGMessage *message, NSUInteger textLength)
{
    NSMutableArray *formats = [[NSMutableArray alloc] init];
    for (id result in message.textCheckingResults)
    {
        NSRange range = [result range];
        if (range.location == NSNotFound || range.length == 0 || NSMaxRange(range) > textLength)
            continue;
        NSString *style = nil;
        NSString *link = TGMaterialChatLinkForResult(result, &style);
        if (link.length == 0 && [style isEqualToString:@"link"])
            continue;
        [formats addObject:@{@"start": @(range.location), @"length": @(range.length), @"style": style, @"link": link ?: @""}];
    }
    return formats;
}

static bool TGMaterialChatLinkIsHidden(TGMessage *message, NSString *link)
{
    for (id result in message.textCheckingResults)
    {
        if ([result isKindOfClass:[NSTextCheckingResult class]] && [result isTelegramHiddenLink] && [[((NSTextCheckingResult *)result).URL absoluteString] isEqualToString:link])
            return true;
    }
    return false;
}

static NSArray *TGMaterialChatEntities(TGMessage *message)
{
    for (id attachment in message.mediaAttachments)
    {
        if ([attachment isKindOfClass:[TGMessageEntitiesAttachment class]])
            return ((TGMessageEntitiesAttachment *)attachment).entities;
    }
    return nil;
}

static NSArray *TGMaterialChatEntitiesAfterEditing(NSArray *entities, NSString *original, NSString *edited)
{
    NSUInteger shortest = MIN(original.length, edited.length);
    NSUInteger prefix = 0;
    while (prefix < shortest && [original characterAtIndex:prefix] == [edited characterAtIndex:prefix])
        prefix++;
    NSUInteger suffix = 0;
    while (suffix < shortest - prefix && [original characterAtIndex:original.length - suffix - 1] == [edited characterAtIndex:edited.length - suffix - 1])
        suffix++;

    NSMutableArray *result = [[NSMutableArray alloc] init];
    for (TGMessageEntity *entity in entities)
    {
        NSRange range = entity.range;
        if (NSMaxRange(range) > original.length)
            continue;
        if (NSMaxRange(range) <= prefix)
            [result addObject:entity];
        else if (range.location >= original.length - suffix)
            [result addObject:[TGOnegramTranslatorMarkup entity:entity withRange:NSMakeRange(range.location + edited.length - original.length, range.length)]];
        else if (range.location <= prefix && NSMaxRange(range) >= original.length - suffix && range.length + edited.length > original.length)
            [result addObject:[TGOnegramTranslatorMarkup entity:entity withRange:NSMakeRange(range.location, range.length + edited.length - original.length)]];
    }
    return result.count != 0 ? result : nil;
}

@interface TGMaterialChatController () <OGMaterialShellDelegate, ASWatcher>
{
    int64_t _peerId;
    bool _channel;
    TGConversation *_conversation;
    TGUser *_user;
    UIView<OGMaterialShell> *_pageView;

    SMetaDisposable *_messagesDisposable;
    SMetaDisposable *_peerDisposable;
    SMetaDisposable *_conversationDisposable;
    SMetaDisposable *_holeDisposable;
    SMetaDisposable *_sendDisposable;

    NSUInteger _range;
    NSArray *_messages;
    NSDictionary *_messagesByKey;
    NSMutableDictionary *_usersById;
    NSMutableDictionary *_channelTitlesById;
    NSDateFormatter *_dayFormatter;

    bool _loadingEarlier;
    bool _historyExhausted;
    NSUInteger _countBeforeLoad;
    int32_t _replyMessageId;
    NSString *_composerText;
    int _composerRevision;
    int _scrollRevision;
    int32_t _lastReadMessageId;
    bool _appeared;

    TGMaterialChatAttachments *_attachments;
    TGMaterialChatMedia *_media;
    SMetaDisposable *_notificationsDisposable;
    SMetaDisposable *_pinnedDisposable;
    SMetaDisposable *_actionDisposable;
    int32_t _muteUntil;
    int32_t _pinnedMessageId;
    int _initialUnreadCount;
    int32_t _initialMaxReadMessageId;
    int32_t _firstUnreadMessageId;
    bool _firstUnreadResolved;
    bool _historyLoaded;
    int _positionRevision;
    NSString *_textBeforeEditing;
    NSArray *_entitiesBeforeEditing;
    NSArray *_composerEntities;
    TGMaterialChatKeyboard *_keyboard;
    TGMaterialChatRecorder *_recorder;
    TGBotReplyMarkup *_replyMarkup;
    SMetaDisposable *_replyMarkupDisposable;
    SMetaDisposable *_contextMenuDisposable;
    SMetaDisposable *_voteDisposable;
    TGMessageContextMenu *_contextMenu;
    NSMutableDictionary *_pollChoices;
    NSNumber *_votingMessageId;
    int _insertionRevision;
    int _focusRevision;
    int _selectionRevision;
    NSDictionary *_typingActivities;
    int32_t _editingMessageId;
    CFAbsoluteTime _lastTypingReport;
    SMetaDisposable *_editDisposable;
    SMetaDisposable *_nextChatDisposable;
    TGNextUnreadChat *_nextUnreadChat;
    UIView *_playerHostView;
    __weak TGNavigationController *_playerNavigationController;
    bool _playerHostActive;
    bool _displaysBack;
}

@property (nonatomic, strong) ASHandle *actionHandle;

@end

@implementation TGMaterialChatController

+ (bool)canOpenConversationWithId:(int64_t)conversationId
{
    if (conversationId == 0 || TGPeerIdIsSecretChat(conversationId))
        return false;
    if (!TGPeerIdIsUser(conversationId) && !TGPeerIdIsGroup(conversationId) && !TGPeerIdIsChannel(conversationId))
        return false;
    Class<OGMaterialRuntime> runtime = [TGMaterialBundle runtime];
    return runtime != nil && [(id)runtime respondsToSelector:@selector(pageViewWithFrame:component:lists:)];
}

- (instancetype)initWithConversationId:(int64_t)conversationId conversation:(TGConversation *)conversation
{
    self = [super init];
    if (self != nil)
    {
        _peerId = conversationId;
        _channel = TGPeerIdIsChannel(conversationId);
        _conversation = conversation;
        _range = TGMaterialChatPageSize;
        _messages = @[];
        _messagesByKey = @{};
        _usersById = [[NSMutableDictionary alloc] init];
        _channelTitlesById = [[NSMutableDictionary alloc] init];
        _composerText = @"";

        _dayFormatter = [[NSDateFormatter alloc] init];
        _dayFormatter.dateStyle = NSDateFormatterLongStyle;
        _dayFormatter.timeStyle = NSDateFormatterNoStyle;
        if ([_dayFormatter respondsToSelector:@selector(setDoesRelativeDateFormatting:)])
            _dayFormatter.doesRelativeDateFormatting = true;

        _actionHandle = [[ASHandle alloc] initWithDelegate:self releaseOnMainThread:true];
        _messagesDisposable = [[SMetaDisposable alloc] init];
        _peerDisposable = [[SMetaDisposable alloc] init];
        _conversationDisposable = [[SMetaDisposable alloc] init];
        _holeDisposable = [[SMetaDisposable alloc] init];
        _sendDisposable = [[SMetaDisposable alloc] init];
        _editDisposable = [[SMetaDisposable alloc] init];
        _notificationsDisposable = [[SMetaDisposable alloc] init];
        _pinnedDisposable = [[SMetaDisposable alloc] init];
        _actionDisposable = [[SMetaDisposable alloc] init];
        _replyMarkupDisposable = [[SMetaDisposable alloc] init];
        _contextMenuDisposable = [[SMetaDisposable alloc] init];
        _voteDisposable = [[SMetaDisposable alloc] init];
        _pollChoices = [[NSMutableDictionary alloc] init];
        TGConversation *initialConversation = conversation ?: [TGDatabaseInstance() loadConversationWithId:conversationId];
        _initialUnreadCount = initialConversation.unreadCount;
        _initialMaxReadMessageId = initialConversation.maxReadMessageId;
        _range = MAX(TGMaterialChatPageSize, MIN(TGMaterialChatMaximumInitialRange, (NSUInteger)MAX(0, _initialUnreadCount) + TGMaterialChatPageSize / 2));
        _attachments = [[TGMaterialChatAttachments alloc] initWithPeerId:conversationId hostController:self];
        __weak TGMaterialChatController *weakSelf = self;
        _attachments.didSend = ^
        {
            __strong TGMaterialChatController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            [strongSelf setReplyMessage:nil];
            [strongSelf->_pageView setStateValue:@(++strongSelf->_scrollRevision) forKey:TGMaterialChatStateScrollRevision];
        };
        if (conversation != nil)
            [_attachments updateConversation:conversation];
        _media = [[TGMaterialChatMedia alloc] initWithPeerId:conversationId hostController:self];
        _media.statesChanged = ^
        {
            __strong TGMaterialChatController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf applyMessages:strongSelf->_messages];
        };

        _keyboard = [[TGMaterialChatKeyboard alloc] initWithHostController:self];
        _keyboard.heightChanged = ^
        {
            [weakSelf keyboardHeightChanged];
        };
        _keyboard.documentSelected = ^(TGDocumentMediaAttachment *document, bool animation)
        {
            [weakSelf sendDocument:document animation:animation];
        };
        _keyboard.emojiSelected = ^(TGCustomEmojiItem *item)
        {
            [weakSelf insertEmoji:item];
        };
        _keyboard.commandActivated = ^(TGBotReplyMarkupButton *button, int32_t messageId)
        {
            [weakSelf activateReplyButton:button messageId:messageId];
        };

        _displaysBack = true;
        self.navigationBarShouldBeHidden = true;
        self.automaticallyManageScrollViewInsets = false;

        [[TGMaterialBundle runtime] setImageSource:[TGMaterialImageSource sharedSource]];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applicationDidBecomeActive:) name:UIApplicationDidBecomeActiveNotification object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    _pageView.delegate = nil;
    [_actionHandle reset];
    [ActionStageInstance() removeWatcher:self];
    [_messagesDisposable dispose];
    [_peerDisposable dispose];
    [_conversationDisposable dispose];
    [_holeDisposable dispose];
    [_sendDisposable dispose];
    [_editDisposable dispose];
    [_notificationsDisposable dispose];
    [_pinnedDisposable dispose];
    [_actionDisposable dispose];
    [_replyMarkupDisposable dispose];
    [_contextMenuDisposable dispose];
    [_voteDisposable dispose];
    [_contextMenu dismissAnimated:false completion:nil];
    [_nextChatDisposable dispose];
}

- (void)refreshNextUnreadChat
{
    if (![self isBroadcastChannel] || ![TGOnegramSettings boolForKey:TGOnegramSettingMessagesNextChannel])
    {
        _nextUnreadChat = nil;
        [_pageView setStateValue:@{} forKey:TGMaterialChatStateNextChat];
        return;
    }
    if (_nextChatDisposable == nil)
        _nextChatDisposable = [[SMetaDisposable alloc] init];
    __weak TGMaterialChatController *weakSelf = self;
    [_nextChatDisposable setDisposable:[[[TGNextUnreadChat nextUnreadChannelAfterPeerId:_peerId folderId:_nextUnreadChatFolderId == nil ? TGNextUnreadChatUnknownFolderId : [_nextUnreadChatFolderId intValue]] deliverOn:[SQueue mainQueue]] startWithNext:^(id next)
    {
        __strong TGMaterialChatController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        TGNextUnreadChat *nextChat = [next isKindOfClass:[TGNextUnreadChat class]] ? next : nil;
        strongSelf->_nextUnreadChat = nextChat;
        NSString *title = TGOnegramDisplayText(nextChat.title ?: @"");
        [strongSelf->_pageView setStateValue:@{
            @"offered": @true,
            @"title": title,
            @"folder": @(nextChat.leadsToAnotherFolder),
            @"emptyTitle": TGLocalized(@"Chat.NavigationNoChannels"),
            @"avatar": nextChat.avatarUri ?: @"",
            @"initials": TGMaterialChatTitleInitials(title) ?: @"",
            @"colorIndex": @(TGMaterialChatColorIndex(nextChat.peerId))
        } forKey:TGMaterialChatStateNextChat];
    }]];
}

- (void)openNextUnreadChat
{
    TGNextUnreadChat *nextChat = _nextUnreadChat;
    if (nextChat == nil || ![self.navigationController.viewControllers containsObject:self] || ![TGMaterialChatController canOpenConversationWithId:nextChat.peerId])
        return;
    if ([TGOnegramLockedChats requiresUnlockForPeerId:nextChat.peerId])
    {
        __weak TGMaterialChatController *weakSelf = self;
        [TGOnegramLockedChats unlockPeerId:nextChat.peerId fromController:self completion:^
        {
            [weakSelf openNextUnreadChat];
        }];
        return;
    }
    TGMaterialChatController *nextController = [[TGMaterialChatController alloc] initWithConversationId:nextChat.peerId conversation:nil];
    nextController.nextUnreadChatFolderId = @(nextChat.folderId);
    [[TGInterfaceManager instance] replaceController:self withController:nextController];
}

- (NSArray *)messageRoles
{
    return @[@"key", @"kind", @"outgoing", @"text", @"media", @"mediaIcon", @"author", @"colorIndex", @"showAuthor", @"head", @"tail", @"time", @"delivery", @"edited", @"day", @"replyAuthor", @"replyText", @"thumb", @"thumbWidth", @"thumbHeight", @"video", @"duration", @"formats", @"mediaSubtitle", @"mediaState", @"forward", @"replyKey", @"reactions", @"views", @"sticker", @"unreadTitle", @"badge", @"round", @"buttons", @"poll"];
}

- (void)loadView
{
    [super loadView];

    Class<OGMaterialRuntime> runtime = [TGMaterialBundle runtime];
    if ([(id)runtime respondsToSelector:@selector(pageViewWithFrame:component:lists:)])
        _pageView = [runtime pageViewWithFrame:self.view.bounds component:OGMaterialPageChat lists:@{OGMaterialListMessages: [self messageRoles]}];
    if (_pageView == nil)
        return;
    _pageView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _pageView.delegate = self;
    [self.view addSubview:_pageView];
    [_pageView setStateValue:@(TGMaterialChatAppBarHeight) forKey:TGMaterialChatStateAppBarHeight];
    _playerHostView = [[UIView alloc] init];
    _playerHostView.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _playerHostView.clipsToBounds = true;
    [self.view addSubview:_playerHostView];

    [self applyPresentation];
    [self applyStrings];
    [self applyInsets];
    [self applyPeer];
    [self subscribe];
    [self restoreDraft];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    _playerHostActive = true;
    [self updatePlayerHost];
    [self updateBackButton];
    [TGScreenshotProtection setProtected:[TGScreenshotProtection isActiveInPeerId:_peerId] layer:_pageView.layer];
}

- (void)updateBackButton
{
    bool displaysBack = self.navigationController.viewControllers.firstObject != self;
    if (_displaysBack == displaysBack)
        return;
    _displaysBack = displaysBack;
    [_pageView setStateValue:@(displaysBack) forKey:TGMaterialChatStateDisplaysBack];
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self updatePlayerHost];
    [self updateBackButton];
    if (_keyboard.mode != TGMaterialChatKeyboardModeNone)
        [self applyInsets];
}

- (void)updatePlayerHost
{
    if (_playerHostView == nil)
        return;
    CGFloat height = self.additionalNavigationBarHeight;
    _playerHostView.hidden = height < FLT_EPSILON;
    _playerHostView.frame = CGRectMake(0.0f, self.controllerInset.top + TGMaterialChatAppBarHeight, self.view.bounds.size.width, height);

    TGNavigationController *navigationController = [self.navigationController isKindOfClass:[TGNavigationController class]] ? (TGNavigationController *)self.navigationController : nil;
    if (_playerNavigationController != nil && (!_playerHostActive || _playerNavigationController != navigationController))
    {
        [_playerNavigationController detachMusicPlayerFromHostView:_playerHostView];
        _playerNavigationController = nil;
    }
    if (_playerHostActive && navigationController != nil)
    {
        _playerNavigationController = navigationController;
        [navigationController attachMusicPlayerToHostView:_playerHostView];
    }
}

- (void)setAdditionalNavigationBarHeight:(CGFloat)additionalNavigationBarHeight
{
    [super setAdditionalNavigationBarHeight:additionalNavigationBarHeight];
    if ([self isViewLoaded])
        [self applyInsets];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    _appeared = true;
    [self readHistoryIfNeeded];
    [self refreshNextUnreadChat];
    [TGMessageContextMenu prepareReactionsForWidth:self.view.bounds.size.width];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    _appeared = false;
    _playerHostActive = false;
    [self updatePlayerHost];
    [_pageView endEditing:true];
    [_recorder cancel];
    [_contextMenu dismissAnimated:false completion:nil];
    [self saveDraft];
}

- (void)keyboardHeightChanged
{
    NSString *keyboard = _keyboard.mode == TGMaterialChatKeyboardModeStickers ? @"stickers" : (_keyboard.mode == TGMaterialChatKeyboardModeCommands ? @"commands" : @"");
    [_pageView setStateValue:keyboard forKey:TGMaterialChatStateKeyboard];
    [self applyInsets];
}

- (void)toggleKeyboardMode:(TGMaterialChatKeyboardMode)mode
{
    if (_keyboard.mode == mode)
    {
        [_keyboard hide];
        [_pageView setStateValue:@(++_focusRevision) forKey:TGMaterialChatStateFocusRevision];
        return;
    }
    [_pageView endEditing:true];
    if (mode == TGMaterialChatKeyboardModeStickers)
        [_keyboard showStickers];
    else
        [_keyboard showCommandsWithReplyMarkup:_replyMarkup];
}

- (void)sendDocument:(TGDocumentMediaAttachment *)document animation:(bool)animation
{
    TGGenericModernConversationCompanion *companion = [_attachments companion];
    if (document == nil || companion == nil)
        return;
    if (!(animation ? [companion canSendGifs] : [companion canSendStickers]))
    {
        [TGNoticeToast presentText:TGLocalized(@"Conversation.RestrictedText") controller:self];
        return;
    }
    int32_t replyToMessageId = _replyMessageId;
    __weak TGMaterialChatController *weakSelf = self;
    void (^send)(void) = ^
    {
        __strong TGMaterialChatController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if (!animation)
        {
            int64_t documentId = document.documentId;
            [[SQueue concurrentDefaultQueue] dispatch:^
            {
                [TGStickersSignals addUseCountForDocumentId:documentId];
            }];
        }
        [companion controllerWantsToSendRemoteDocument:document asReplyToMessageId:replyToMessageId text:nil entities:nil botContextResult:nil botReplyMarkup:nil];
        [strongSelf messageSent];
    };
    if (![TGOnegramSettings boolForKey:animation ? TGOnegramSettingConfirmGifs : TGOnegramSettingConfirmStickers])
    {
        send();
        return;
    }
    [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(animation ? @"OnegramSettings.ConfirmGifSend" : @"OnegramSettings.ConfirmStickerSend") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"OnegramSettings.ConfirmSendButton") completionBlock:^(bool okButtonPressed)
    {
        if (okButtonPressed)
            send();
    }];
}

- (void)messageSent
{
    _firstUnreadResolved = true;
    _firstUnreadMessageId = 0;
    if (_editingMessageId == 0)
        [self setReplyMessage:nil];
    [_pageView setStateValue:@(++_scrollRevision) forKey:TGMaterialChatStateScrollRevision];
}

- (void)insertEmoji:(TGCustomEmojiItem *)item
{
    if (item.alt.length == 0)
        return;
    [_pageView setStateValue:@{@"text": item.alt, @"documentId": [[NSString alloc] initWithFormat:@"%lld", item.documentId], @"revision": @(++_insertionRevision)} forKey:TGMaterialChatStateInsertion];
}

- (void)emojiInsertedWithPayload:(NSDictionary *)payload
{
    int64_t documentId = [TGMaterialChatString(payload[@"documentId"]) longLongValue];
    NSRange range = NSMakeRange([payload[@"position"] unsignedIntegerValue], [payload[@"length"] unsignedIntegerValue]);
    if (documentId == 0 || range.length == 0 || NSMaxRange(range) > _composerText.length)
        return;
    TGMessageEntityCustomEmoji *entity = [[TGMessageEntityCustomEmoji alloc] initWithRange:range documentId:documentId];
    _composerEntities = [(_composerEntities ?: @[]) arrayByAddingObject:entity];
}

- (void)applyReplyMarkup:(TGBotReplyMarkup *)replyMarkup
{
    bool appears = replyMarkup != nil && replyMarkup.messageId != _replyMarkup.messageId && !replyMarkup.manuallyHidden && !replyMarkup.alreadyActivated;
    _replyMarkup = replyMarkup.rows.count != 0 ? replyMarkup : nil;
    [_pageView setStateValue:@(_replyMarkup != nil) forKey:TGMaterialChatStateHasCommands];
    if (_replyMarkup == nil)
    {
        if (_keyboard.mode == TGMaterialChatKeyboardModeCommands)
            [_keyboard hide];
    }
    else if (_keyboard.mode == TGMaterialChatKeyboardModeCommands || (appears && _keyboard.mode == TGMaterialChatKeyboardModeNone && [self canSendMessages]))
        [_keyboard showCommandsWithReplyMarkup:_replyMarkup];
}

- (void)activateReplyButton:(TGBotReplyMarkupButton *)button messageId:(int32_t)messageId
{
    TGGenericModernConversationCompanion *companion = [_attachments companion];
    if (companion == nil || button == nil)
        return;
    if (_replyMarkup.hideKeyboardOnActivation)
        [_keyboard hide];
    if (button.action != nil)
    {
        [self activateButton:button index:-1 messageId:messageId];
        return;
    }
    if (_replyMarkup.hideKeyboardOnActivation && !_replyMarkup.alreadyActivated)
    {
        _replyMarkup = [_replyMarkup activatedMarkup];
        [TGDatabaseInstance() storeBotReplyMarkupActivated:_replyMarkup forPeerId:_peerId];
    }
    int32_t replyToMessageId = _replyMessageId != 0 ? _replyMessageId : (TGPeerIdIsUser(_peerId) ? 0 : messageId);
    [companion controllerWantsToSendTextMessage:button.text entities:nil asReplyToMessageId:replyToMessageId withAttachedMessages:@[] completeGroups:nil disableLinkPreviews:false botContextResult:nil botReplyMarkup:nil];
    [self messageSent];
}

- (void)activateButton:(TGBotReplyMarkupButton *)button index:(NSInteger)index messageId:(int32_t)messageId
{
    TGGenericModernConversationCompanion *companion = [_attachments companion];
    if (companion == nil || button == nil)
        return;
    bool switchesInline = [button.action isKindOfClass:[TGBotReplyMarkupButtonActionSwitchInline class]] && ((TGBotReplyMarkupButtonActionSwitchInline *)button.action).samePeer;
    if (switchesInline || [button.action isKindOfClass:[TGBotReplyMarkupButtonActionWebApp class]])
    {
        [self openClassicChatAtMessage:messageId];
        return;
    }
    companion.hostController = self;
    NSMutableDictionary *options = [[NSMutableDictionary alloc] init];
    options[@"mid"] = @(messageId);
    options[@"command"] = button.text ?: @"";
    options[@"index"] = @(index);
    if (button.action != nil)
        options[@"action"] = button.action;
    [companion actionStageActionRequested:@"activateCommand" options:options];
}

- (void)activateInlineButtonWithPayload:(NSDictionary *)payload
{
    TGMessage *message = _messagesByKey[TGMaterialChatString(payload[@"key"])];
    NSInteger targetIndex = [payload[@"index"] integerValue];
    NSInteger index = 0;
    for (TGBotReplyMarkupRow *row in message.replyMarkup.rows)
    {
        for (TGBotReplyMarkupButton *button in row.buttons)
        {
            if (index++ != targetIndex)
                continue;
            [self activateButton:button index:targetIndex messageId:message.mid];
            return;
        }
    }
}

- (TGMaterialChatRecorder *)recorder
{
    if (_recorder == nil)
    {
        TGGenericModernConversationCompanion *companion = [_attachments companion];
        if (companion == nil)
            return nil;
        _recorder = [[TGMaterialChatRecorder alloc] initWithCompanion:companion];
        __weak TGMaterialChatController *weakSelf = self;
        _recorder.activityChanged = ^(bool active)
        {
            __strong TGMaterialChatController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf->_pageView setStateValue:@(active) forKey:TGMaterialChatStateRecording];
        };
        _recorder.levelChanged = ^(CGFloat level)
        {
            __strong TGMaterialChatController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf->_pageView setStateValue:@(MAX(0.0f, MIN(1.0f, level))) forKey:TGMaterialChatStateRecordingLevel];
        };
        _recorder.interrupted = ^
        {
            [weakSelf finishRecordingWithConfirmation:true];
        };
        _recorder.tooShort = ^
        {
            [weakSelf showRecordingHint];
        };
    }
    return _recorder;
}

- (void)finishRecordingWithConfirmation:(bool)confirms
{
    __weak TGMaterialChatController *weakSelf = self;
    [_recorder finishWithReplyToMessageId:_replyMessageId confirms:confirms completion:^
    {
        [weakSelf messageSent];
    }];
}

- (void)showRecordingHint
{
    [TGNoticeToast presentText:TGLocalized(@"Conversation.TapAndHoldToRecord") controller:self];
}

- (void)restoreDraft
{
    TGDatabaseMessageDraft *draft = [TGDatabaseInstance() _peerDraft:_peerId];
    if (draft.text.length == 0)
        return;
    [self setComposerText:draft.text entities:draft.entities];
    if (draft.replyToMessageId != 0)
    {
        TGMessage *replyMessage = [TGDatabaseInstance() loadMessageWithMid:draft.replyToMessageId peerId:_peerId];
        if (replyMessage != nil)
            [self setReplyMessage:replyMessage];
    }
}

- (void)saveDraft
{
    if (_editingMessageId != 0)
        return;
    NSString *text = [_composerText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length != 0 ? _composerText : nil;
    TGDatabaseMessageDraft *current = [TGDatabaseInstance() _peerDraft:_peerId];
    if (current == nil && text == nil)
        return;
    if (current != nil && [current.text isEqualToString:text ?: @""] && current.replyToMessageId == _replyMessageId)
        return;
    int64_t peerId = _peerId;
    TGDatabaseMessageDraft *draft = text != nil ? [[TGDatabaseMessageDraft alloc] initWithText:text entities:_composerEntities disableLinkPreview:false replyToMessageId:_replyMessageId date:(int32_t)[[NSDate date] timeIntervalSince1970]] : nil;
    [TGDatabaseInstance() dispatchOnDatabaseThread:^
    {
        [TGDatabaseInstance() updatePeerDraftInteractive:peerId draft:draft];
    } synchronous:false];
}

- (void)composerTextChanged:(NSString *)text
{
    bool grew = text.length > _composerText.length;
    if (_composerEntities.count != 0)
        _composerEntities = TGMaterialChatEntitiesAfterEditing(_composerEntities, _composerText, text);
    _composerText = text;
    if (!grew || _editingMessageId != 0 || [self isSavedMessages])
        return;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - _lastTypingReport < TGMaterialChatTypingReportInterval)
        return;
    _lastTypingReport = now;
    [[_attachments companion] controllerDidUpdateTypingActivity];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    if ([self isViewLoaded])
        [self applyPresentation];
}

- (void)applyPresentation
{
    TGPresentationPallete *pallete = (_presentation ?: [TGPresentation current]).pallete;
    if (pallete == nil)
        return;
    self.view.backgroundColor = pallete.backgroundColor;
    _keyboard.presentation = _presentation ?: [TGPresentation current];
    [_pageView setStateValue:[TGMaterialTheme themeForPallete:pallete] forKey:OGMaterialStateTheme];
}

- (void)applyStrings
{
    NSArray *keys = @[
        @"Conversation.EmptyPlaceholder",
        @"Conversation.InputTextPlaceholder",
        @"Conversation.MessageEditedLabel",
        @"Conversation.PinnedMessage",
        @"Conversation.SlideToCancel",
        @"Common.Cancel",
        @"MessagePoll.SubmitVote"
    ];
    NSMutableDictionary *strings = [[NSMutableDictionary alloc] initWithCapacity:keys.count];
    for (NSString *key in keys)
    {
        NSString *value = TGLocalized(key);
        if (value.length != 0 && ![value isEqualToString:key])
            strings[key] = value;
    }
    [_pageView setStateValue:strings forKey:OGMaterialStateStrings];
}

- (void)applyInsets
{
    UIEdgeInsets inset = self.controllerInset;
    [_pageView setStateValue:@(inset.top) forKey:OGMaterialStateInsetTop];
    _keyboard.safeAreaInset = self.controllerSafeAreaInset;
    _keyboard.maximumHeight = MAX(0.0f, self.view.bounds.size.height - inset.top - TGMaterialChatAppBarHeight - TGMaterialChatComposerHeight);
    [_keyboard layoutInBounds:self.view.bounds];
    [_pageView setStateValue:@(MAX([_keyboard height], MAX(inset.bottom, self.controllerSafeAreaInset.bottom))) forKey:OGMaterialStateInsetBottom];
    [_pageView setStateValue:@(self.controllerSafeAreaInset.left) forKey:OGMaterialStateInsetLeft];
    [_pageView setStateValue:@(self.controllerSafeAreaInset.right) forKey:OGMaterialStateInsetRight];
    [_pageView setStateValue:@(self.additionalNavigationBarHeight) forKey:TGMaterialChatStatePlayerHeight];
    [self updatePlayerHost];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    if ([self isViewLoaded])
        [self applyInsets];
}

- (bool)isSavedMessages
{
    return _peerId == TGTelegraphInstance.clientUserId;
}

- (bool)isBroadcastChannel
{
    return _channel && (_conversation == nil || !_conversation.isChannelGroup);
}

- (void)subscribe
{
    __weak TGMaterialChatController *weakSelf = self;

    if (TGPeerIdIsUser(_peerId))
    {
        _user = [TGDatabaseInstance() loadUser:_peerId];
        [_peerDisposable setDisposable:[[[TGUserSignal userWithUserId:_peerId] deliverOn:[SQueue mainQueue]] startWithNext:^(TGUser *user)
        {
            __strong TGMaterialChatController *strongSelf = weakSelf;
            if (strongSelf == nil || ![user isKindOfClass:[TGUser class]])
                return;
            strongSelf->_user = user;
            [strongSelf applyPeer];
        }]];
    }

    SSignal *conversationSignal = nil;
    if (_channel)
        conversationSignal = [TGDatabaseInstance() existingChannel:_peerId];
    else
    {
        if (_conversation == nil)
            _conversation = [TGDatabaseInstance() loadConversationWithId:_peerId];
        conversationSignal = [TGConversationSignals conversationWithPeerId:_peerId full:false];
    }
    [_conversationDisposable setDisposable:[[conversationSignal deliverOn:[SQueue mainQueue]] startWithNext:^(TGConversation *conversation)
    {
        __strong TGMaterialChatController *strongSelf = weakSelf;
        if (strongSelf == nil || ![conversation isKindOfClass:[TGConversation class]])
            return;
        bool firstChannelState = strongSelf->_channel && strongSelf->_conversation == nil;
        strongSelf->_conversation = conversation;
        [strongSelf->_attachments updateConversation:conversation];
        [strongSelf applyPeer];
        [strongSelf applyMessages:strongSelf->_messages];
        if (firstChannelState)
            [strongSelf requestRemoteHistoryAbove:false];
    }]];

    [_notificationsDisposable setDisposable:[[[TGPeerNotificationSettingsSignals notificationSettingsWithPeerId:_peerId] deliverOn:[SQueue mainQueue]] startWithNext:^(TGPeerNotificationSettings *settings)
    {
        __strong TGMaterialChatController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_muteUntil = settings.muteUntil;
        [strongSelf applyPanel];
    }]];

    [_replyMarkupDisposable setDisposable:[[[TGDatabaseInstance() signalBotReplyMarkupForPeerId:_peerId] deliverOn:[SQueue mainQueue]] startWithNext:^(TGBotReplyMarkup *replyMarkup)
    {
        [weakSelf applyReplyMarkup:replyMarkup];
    }]];

    [self subscribeMessages];
    if (!_channel || _conversation != nil)
        [self requestRemoteHistoryAbove:false];

    _typingActivities = [TGTelegraphInstance typingUserActivitiesInConversationFromMainThread:_peerId];
    [ActionStageInstance() watchForPath:[[NSString alloc] initWithFormat:@"/tg/conversation/(%lld)/typing", _peerId] watcher:self];
    [self applyPeer];
}

- (void)actionStageResourceDispatched:(NSString *)path resource:(id)resource arguments:(id)__unused arguments
{
    if (![path isEqualToString:[[NSString alloc] initWithFormat:@"/tg/conversation/(%lld)/typing", _peerId]])
        return;
    NSDictionary *activities = [resource isKindOfClass:[SGraphObjectNode class]] && [((SGraphObjectNode *)resource).object isKindOfClass:[NSDictionary class]] ? ((SGraphObjectNode *)resource).object : nil;
    __weak TGMaterialChatController *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        __strong TGMaterialChatController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_typingActivities = activities;
        [strongSelf applyPeer];
    });
}

- (NSString *)typingSubtitle
{
    if (_typingActivities.count == 0 || [self isSavedMessages])
        return nil;
    NSString *typing = TGLocalized(@"Conversation.typing");
    if (TGPeerIdIsUser(_peerId))
        return [[NSString alloc] initWithFormat:@"%@…", typing];
    NSMutableArray *names = [[NSMutableArray alloc] init];
    for (id userId in _typingActivities)
    {
        TGUser *user = [self userWithId:[userId longLongValue]];
        NSString *name = user.firstName.length != 0 ? user.firstName : user.displayName;
        if (name.length != 0)
            [names addObject:TGOnegramDisplayText(name)];
        if (names.count == 2)
            break;
    }
    if (names.count == 0)
        return [[NSString alloc] initWithFormat:@"%@…", typing];
    return [[NSString alloc] initWithFormat:@"%@ %@…", [names componentsJoinedByString:@", "], typing];
}

- (void)subscribeMessages
{
    __weak TGMaterialChatController *weakSelf = self;
    [_messagesDisposable setDisposable:[[[TGChatMessageListSignal chatMessageListViewWithPeerId:_peerId atMessageId:0 rangeMessageCount:_range] deliverOn:[SQueue mainQueue]] startWithNext:^(TGChatMessageListView *view)
    {
        __strong TGMaterialChatController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf messageListUpdated:view.messages];
    }]];
}

- (void)messageListUpdated:(NSArray *)objects
{
    NSMutableArray *messages = [[NSMutableArray alloc] initWithCapacity:objects.count];
    for (id object in objects)
    {
        if ([object isKindOfClass:[TGMessage class]])
            [messages addObject:object];
    }
    _historyLoaded = _historyLoaded || messages.count != 0;
    [messages sortUsingComparator:^NSComparisonResult(TGMessage *first, TGMessage *second)
    {
        if (ABS(first.date - second.date) < DBL_EPSILON)
            return first.mid > second.mid ? NSOrderedAscending : (first.mid < second.mid ? NSOrderedDescending : NSOrderedSame);
        return first.date > second.date ? NSOrderedAscending : NSOrderedDescending;
    }];

    int32_t previousNewest = _messages.count != 0 ? ((TGMessage *)_messages[0]).mid : 0;
    bool positionsAtUnread = [self resolveFirstUnreadInMessages:messages];
    [self applyMessages:messages];
    [self applyPanel];
    if (positionsAtUnread)
        [_pageView setStateValue:@{@"key": [[NSString alloc] initWithFormat:@"%d", _firstUnreadMessageId], @"revision": @(++_positionRevision)} forKey:TGMaterialChatStatePosition];

    TGMessage *newest = messages.count != 0 ? messages[0] : nil;
    if (newest != nil && newest.mid != previousNewest && newest.outgoing && previousNewest != 0)
        [_pageView setStateValue:@(++_scrollRevision) forKey:TGMaterialChatStateScrollRevision];

    if (_loadingEarlier && messages.count > _countBeforeLoad)
        [self setLoadingEarlier:false];
    [self readHistoryIfNeeded];
}

- (bool)resolveFirstUnreadInMessages:(NSArray *)messages
{
    if (_firstUnreadResolved)
        return false;
    if (_initialUnreadCount <= 0 || _initialMaxReadMessageId <= 0)
    {
        _firstUnreadResolved = true;
        return false;
    }
    int32_t firstUnreadMessageId = 0;
    for (TGMessage *message in messages)
    {
        if (message.mid >= TGMessageLocalMidBaseline)
            continue;
        if (message.mid <= _initialMaxReadMessageId)
        {
            if (firstUnreadMessageId == 0)
                return false;
            _firstUnreadResolved = true;
            _firstUnreadMessageId = firstUnreadMessageId;
            return true;
        }
        if (!message.outgoing)
            firstUnreadMessageId = message.mid;
    }
    return false;
}

- (NSString *)forwardTitleForMessage:(TGMessage *)message
{
    for (id attachment in message.mediaAttachments)
    {
        if (![attachment isKindOfClass:[TGForwardedMessageMediaAttachment class]])
            continue;
        TGForwardedMessageMediaAttachment *forward = attachment;
        NSString *name = nil;
        if (TGPeerIdIsUser(forward.forwardPeerId))
            name = [self userWithId:forward.forwardPeerId].displayName;
        else if (TGPeerIdIsChannel(forward.forwardPeerId))
            name = [self channelTitleWithId:forward.forwardPeerId];
        if (name.length == 0)
            name = forward.forwardName;
        if (name.length == 0)
            return @"";
        return [[NSString alloc] initWithFormat:TGMaterialChatLocalized(@"Material.ForwardedFrom", @"Forwarded from %@"), TGOnegramDisplayText(name)];
    }
    return @"";
}

- (NSArray *)reactionsForMessage:(TGMessage *)message
{
    NSMutableArray *reactions = [[NSMutableArray alloc] init];
    for (TGMessageReactionItem *item in [TGMessageReactionItem itemsWithSummary:[TGMessageReactionsModel summaryForMessage:message] chosenReaction:[TGMessageReactionsModel chosenReactionForMessage:message]])
    {
        NSString *symbol = item.paid ? @"\u2B50" : (item.customEmojiId != 0 ? @"" : item.reaction);
        [reactions addObject:@{@"reaction": item.reaction ?: @"", @"symbol": symbol ?: @"", @"count": TGMaterialChatShortCount((int32_t)item.count), @"chosen": @(item.chosen)}];
    }
    return reactions;
}

- (NSArray *)buttonsForMessage:(TGMessage *)message
{
    if (message.replyMarkup == nil || !message.replyMarkup.isInline || message.hideReplyMarkup)
        return @[];
    NSMutableArray *rows = [[NSMutableArray alloc] init];
    NSInteger index = 0;
    for (TGBotReplyMarkupRow *row in message.replyMarkup.rows)
    {
        NSMutableArray *buttons = [[NSMutableArray alloc] init];
        for (TGBotReplyMarkupButton *button in row.buttons)
        {
            NSString *icon = @"";
            if ([button.action isKindOfClass:[TGBotReplyMarkupButtonActionUrl class]])
                icon = @"open_in_new";
            else if ([button.action isKindOfClass:[TGBotReplyMarkupButtonActionWebApp class]])
                icon = @"apps";
            else if ([button.action isKindOfClass:[TGBotReplyMarkupButtonActionCopyText class]])
                icon = @"content_copy";
            else if ([button.action isKindOfClass:[TGBotReplyMarkupButtonActionSwitchInline class]])
                icon = @"forward";
            [buttons addObject:@{@"title": button.text ?: @"", @"icon": icon, @"index": @(index++)}];
        }
        if (buttons.count != 0)
            [rows addObject:buttons];
    }
    return rows;
}

- (NSDictionary *)pollForMessage:(TGMessage *)message
{
    TGPollMediaAttachment *poll = [TGPollMediaAttachment pollInMediaAttachments:message.mediaAttachments];
    if (poll == nil)
        return @{};

    bool closed = [poll isClosedAtTime:(int32_t)[[NSDate date] timeIntervalSince1970]];
    bool voted = [poll hasVoted];
    bool showsResults = (closed || voted) && !(!closed && [poll hideResultsUntilClose]);
    int32_t totalVoters = [poll.results effectiveTotalVoters];
    NSSet *choices = _pollChoices[@(message.mid)] ?: [NSSet set];
    NSMutableArray *options = [[NSMutableArray alloc] init];
    for (TGPollAnswer *answer in [poll answersShuffledForUserId:TGTelegraphInstance.clientUserId])
    {
        TGPollAnswerVoters *voters = [poll.results votersForOption:answer.option];
        int percent = showsResults && totalVoters > 0 ? (int)lround(100.0 * voters.voters / totalVoters) : 0;
        [options addObject:@{
            @"text": TGOnegramDisplayText(answer.text) ?: @"",
            @"percent": @(percent),
            @"chosen": @(voters.chosen),
            @"correct": @(voters.correct),
            @"selected": @([choices containsObject:answer.option])
        }];
    }

    NSString *kind = nil;
    if (closed)
        kind = @"MessagePoll.LabelClosed";
    else if ([poll quiz])
        kind = [poll publicVoters] ? @"MessagePoll.LabelQuiz" : @"MessagePoll.LabelAnonymousQuiz";
    else
        kind = [poll publicVoters] ? @"MessagePoll.LabelPoll" : @"MessagePoll.LabelAnonymous";
    NSString *total = TGLocalized([poll quiz] ? @"MessagePoll.QuizNoUsers" : @"MessagePoll.NoVotes");
    if (totalVoters > 0)
        total = [effectiveLocalization() getPluralized:[poll quiz] ? @"MessagePoll.QuizCount" : @"MessagePoll.VotedCount" count:totalVoters];
    bool votable = !closed && !voted && message.mid < TGMessageLocalMidBaseline;
    return @{
        @"question": TGOnegramDisplayText(poll.question) ?: @"",
        @"kind": TGLocalized(kind),
        @"total": total ?: @"",
        @"options": options,
        @"results": @(showsResults),
        @"quiz": @([poll quiz]),
        @"votable": @(votable),
        @"multiple": @([poll multipleChoice]),
        @"voting": @(_votingMessageId != nil && [_votingMessageId intValue] == message.mid),
        @"submittable": @(votable && [poll multipleChoice] && choices.count != 0)
    };
}

- (void)choosePollOptionWithPayload:(NSDictionary *)payload
{
    TGMessage *message = _messagesByKey[TGMaterialChatString(payload[@"key"])];
    TGPollMediaAttachment *poll = [TGPollMediaAttachment pollInMediaAttachments:message.mediaAttachments];
    NSArray *answers = [poll answersShuffledForUserId:TGTelegraphInstance.clientUserId];
    NSInteger index = [payload[@"index"] integerValue];
    if (poll == nil || _votingMessageId != nil || index < 0 || index >= (NSInteger)answers.count)
        return;
    NSData *option = ((TGPollAnswer *)answers[index]).option;
    if (option == nil)
        return;
    if (![poll multipleChoice])
    {
        [self voteForOptions:@[option] message:message];
        return;
    }
    NSMutableSet *choices = [[NSMutableSet alloc] initWithSet:_pollChoices[@(message.mid)] ?: [NSSet set]];
    if ([choices containsObject:option])
        [choices removeObject:option];
    else
        [choices addObject:option];
    _pollChoices[@(message.mid)] = choices;
    [self applyMessages:_messages];
}

- (void)voteForOptions:(NSArray *)options message:(TGMessage *)message
{
    if (options.count == 0 || message == nil || _votingMessageId != nil)
        return;
    int32_t messageId = message.mid;
    __weak TGMaterialChatController *weakSelf = self;
    void (^vote)(void) = ^
    {
        [weakSelf performVoteForOptions:options messageId:messageId];
    };
    if (![TGOnegramSettings boolForKey:TGOnegramSettingConfirmVotes])
    {
        vote();
        return;
    }
    [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramConfirm.Vote") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"OnegramConfirm.VoteAction") completionBlock:^(bool okButtonPressed)
    {
        if (okButtonPressed)
            vote();
    }];
}

- (void)performVoteForOptions:(NSArray *)options messageId:(int32_t)messageId
{
    _votingMessageId = @(messageId);
    [self applyMessages:_messages];
    __weak TGMaterialChatController *weakSelf = self;
    void (^finish)(NSString *) = ^(NSString *failure)
    {
        __strong TGMaterialChatController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_votingMessageId = nil;
        if (failure == nil)
            [strongSelf->_pollChoices removeObjectForKey:@(messageId)];
        [strongSelf applyMessages:strongSelf->_messages];
        if (failure != nil)
            [TGCustomAlertView presentAlertWithTitle:nil message:failure cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    };
    [_voteDisposable setDisposable:[[[TGPollSignals voteWithPeerId:_peerId accessHash:_conversation.accessHash messageId:messageId options:options] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(id error)
    {
        bool restricted = [error isKindOfClass:[NSString class]] && [(NSString *)error isEqualToString:TGPollErrorMemberRestricted];
        finish(TGLocalized(restricted ? @"MessagePoll.VoteRestricted" : @"MessagePoll.VoteFailed"));
    } completed:^
    {
        finish(nil);
    }]];
}

- (NSArray *)visibleMessagesInMessages:(NSArray *)messages
{
    NSMutableArray *visibleMessages = [[NSMutableArray alloc] initWithCapacity:messages.count];
    for (TGMessage *message in messages)
    {
        if (![TGOnegramMessageFilters hidesMessage:message])
            [visibleMessages addObject:message];
    }
    return visibleMessages;
}

- (TGUser *)userWithId:(int64_t)userId
{
    if (userId == 0)
        return nil;
    TGUser *user = _usersById[@(userId)];
    if (user == nil)
    {
        user = [TGDatabaseInstance() loadUser:userId];
        if (user != nil)
            _usersById[@(userId)] = user;
    }
    return user;
}

- (NSString *)channelTitleWithId:(int64_t)peerId
{
    NSString *title = _channelTitlesById[@(peerId)];
    if (title == nil)
    {
        TGConversation *channel = [TGDatabaseInstance() loadChannels:@[@(peerId)]][@(peerId)];
        title = channel.chatTitle;
        if (title.length != 0)
            _channelTitlesById[@(peerId)] = title;
    }
    return title;
}

- (NSString *)authorNameForMessage:(TGMessage *)message
{
    if (message.fromUid == 0 || message.fromUid == _peerId)
        return _conversation.chatTitle.length != 0 ? TGOnegramDisplayText(_conversation.chatTitle) : (_user.displayName ?: @"");
    if (TGPeerIdIsUser(message.fromUid))
        return TGOnegramDisplayText([self userWithId:message.fromUid].displayName ?: @"");
    return TGOnegramDisplayText([self channelTitleWithId:message.fromUid] ?: @"");
}

- (NSString *)previewTextForMessage:(TGMessage *)message
{
    NSString *text = TGMaterialChatSingleLine(TGOnegramDisplayText(TGMaterialChatText(message)));
    if (text.length != 0)
        return text;
    if (message.actionInfo != nil)
        return [TGReplyHeaderActionModel messageTextForActionMedia:message.actionInfo otherAttachments:message.mediaAttachments author:[self userWithId:message.fromUid]] ?: @"";
    NSString *title = nil;
    NSString *icon = nil;
    TGMaterialChatMediaDescription(message, &title, &icon);
    return title ?: @"";
}

- (NSString *)deliveryForMessage:(TGMessage *)message
{
    if (!message.outgoing)
        return @"";
    if (message.deliveryState == TGMessageDeliveryStateFailed)
        return @"failed";
    if (message.deliveryState == TGMessageDeliveryStatePending || message.mid >= TGMessageLocalMidBaseline)
        return @"pending";
    if ([self isSavedMessages] || [self isBroadcastChannel])
        return @"read";
    if (_conversation != nil && (message.mid <= _conversation.maxOutgoingReadMessageId || (int32_t)message.date <= _conversation.maxOutgoingReadDate))
        return @"read";
    return @"sent";
}

- (bool)message:(TGMessage *)first sameDayAs:(TGMessage *)second
{
    return TGMaterialChatCalendarDay(first.date) == TGMaterialChatCalendarDay(second.date);
}

- (bool)message:(TGMessage *)message groupsWith:(TGMessage *)other
{
    if (other == nil || other.actionInfo != nil || message.actionInfo != nil)
        return false;
    return other.fromUid == message.fromUid && other.outgoing == message.outgoing && ABS(other.date - message.date) <= TGMaterialChatGroupingInterval && [self message:message sameDayAs:other];
}

- (void)applyMessages:(NSArray *)messages
{
    _messages = messages;
    if (_pageView == nil)
        return;
    messages = [self visibleMessagesInMessages:messages];

    TGGenericModernConversationCompanion *companion = [_attachments companion];
    bool group = !TGPeerIdIsUser(_peerId) && ![self isBroadcastChannel];
    NSMutableArray *rows = [[NSMutableArray alloc] initWithCapacity:messages.count];
    NSMutableDictionary *messagesByKey = [[NSMutableDictionary alloc] initWithCapacity:messages.count];

    for (NSUInteger index = 0; index < messages.count; index++)
    {
        TGMessage *message = messages[index];
        TGMessage *older = index + 1 < messages.count ? messages[index + 1] : nil;
        TGMessage *newer = index > 0 ? messages[index - 1] : nil;
        NSString *key = [[NSString alloc] initWithFormat:@"%d", message.mid];
        messagesByKey[key] = message;

        bool service = message.actionInfo != nil;
        NSString *text = @"";
        NSString *media = @"";
        NSString *mediaIcon = @"";
        NSString *replyAuthor = @"";
        NSString *replyText = @"";
        NSString *thumb = @"";
        CGSize thumbSize = CGSizeZero;
        bool video = false;
        NSString *duration = @"";
        NSArray *formats = @[];
        NSString *mediaState = @"";
        NSString *mediaSubtitle = @"";
        NSString *replyKey = @"";
        bool sticker = false;
        NSString *badge = @"";
        bool round = false;
        NSDictionary *poll = service ? @{} : [self pollForMessage:message];

        if (service)
            text = [TGReplyHeaderActionModel messageTextForActionMedia:message.actionInfo otherAttachments:message.mediaAttachments author:TGPeerIdIsUser(message.fromUid) ? [self userWithId:message.fromUid] : _conversation] ?: @"";
        else
        {
            text = TGOnegramDisplayText(TGMaterialChatText(message));
            formats = TGMaterialChatTextFormats(message, text.length);
            NSString *mediaTitle = nil;
            NSString *mediaIconName = nil;
            TGMaterialChatMediaDescription(message, &mediaTitle, &mediaIconName);
            media = mediaTitle ?: @"";
            mediaIcon = mediaIconName ?: @"";

            for (id attachment in message.mediaAttachments)
            {
                if ([attachment isKindOfClass:[TGImageMediaAttachment class]])
                {
                    CGSize dimensions = CGSizeZero;
                    [((TGImageMediaAttachment *)attachment).imageInfo imageUrlForLargestSize:&dimensions];
                    thumb = [[TGMaterialImageSource sharedSource] uriForMediaAttachment:attachment covered:[TGSpoilerThumbnail coversMessage:message]];
                    thumbSize = TGMaterialChatThumbnailSize(dimensions);
                }
                else if ([attachment isKindOfClass:[TGVideoMediaAttachment class]] && !((TGVideoMediaAttachment *)attachment).roundMessage)
                {
                    TGVideoMediaAttachment *videoAttachment = attachment;
                    thumb = [[TGMaterialImageSource sharedSource] uriForMediaAttachment:videoAttachment covered:[TGSpoilerThumbnail coversMessage:message]];
                    thumbSize = TGMaterialChatThumbnailSize(videoAttachment.dimensions);
                    video = true;
                    duration = TGMaterialChatDuration(videoAttachment.duration);
                }
                else if ([attachment isKindOfClass:[TGDocumentMediaAttachment class]] && [(TGDocumentMediaAttachment *)attachment isSticker])
                {
                    TGDocumentMediaAttachment *document = attachment;
                    CGSize pictureSize = [document pictureSize];
                    thumbSize = pictureSize.width > 1.0f && pictureSize.height > 1.0f ? TGFitSize(pictureSize, CGSizeMake(TGMaterialChatStickerSide, TGMaterialChatStickerSide)) : CGSizeMake(TGMaterialChatStickerSide, TGMaterialChatStickerSide);
                    thumb = [document stickerPreviewUriForSize:thumbSize];
                    sticker = true;
                }
                else if ([attachment isKindOfClass:[TGDocumentMediaAttachment class]] && [(TGDocumentMediaAttachment *)attachment isAnimated])
                {
                    thumb = [[TGMaterialImageSource sharedSource] uriForMediaAttachment:attachment covered:[TGSpoilerThumbnail coversMessage:message]];
                    thumbSize = TGMaterialChatThumbnailSize([(TGDocumentMediaAttachment *)attachment pictureSize]);
                    badge = @"GIF";
                    mediaState = [_media stateForMessage:message companion:companion];
                }
                else if ([attachment isKindOfClass:[TGLocationMediaAttachment class]])
                {
                    TGLocationMediaAttachment *location = attachment;
                    thumbSize = CGSizeMake(TGMaterialChatMapWidth, TGMaterialChatMapHeight);
                    thumb = [[NSString alloc] initWithFormat:@"map-thumbnail://?latitude=%f&longitude=%f&width=%d&height=%d&flat=1", location.latitude, location.longitude, (int)thumbSize.width, (int)thumbSize.height];
                    if (text.length == 0 && location.venue.title.length != 0)
                        text = location.venue.address.length != 0 ? [[NSString alloc] initWithFormat:@"%@\n%@", location.venue.title, location.venue.address] : location.venue.title;
                }
                if ([attachment isKindOfClass:[TGReplyMessageMediaAttachment class]])
                {
                    TGMessage *replyMessage = ((TGReplyMessageMediaAttachment *)attachment).replyMessage;
                    if (replyMessage != nil)
                    {
                        replyAuthor = [self authorNameForMessage:replyMessage];
                        replyText = [self previewTextForMessage:replyMessage];
                        if (replyMessage.cid == 0 || replyMessage.cid == _peerId)
                            replyKey = [[NSString alloc] initWithFormat:@"%d", replyMessage.mid];
                    }
                }
            }
            TGMediaAttachment *roundVideo = [TGMaterialChatMedia roundVideoInMessage:message];
            if (roundVideo != nil)
            {
                thumb = [[TGMaterialImageSource sharedSource] uriForMediaAttachment:roundVideo covered:false];
                thumbSize = CGSizeMake(TGMaterialChatRoundVideoSide, TGMaterialChatRoundVideoSide);
                round = true;
                mediaState = [_media stateForMessage:message companion:companion];
            }
            if (poll.count != 0)
                text = @"";
            if (thumb.length != 0 || poll.count != 0)
                media = @"";
            if (media.length != 0)
            {
                mediaState = [_media stateForMessage:message companion:companion];
                mediaSubtitle = [_media subtitleForMessage:message];
            }
            if (text.length == 0 && media.length == 0 && thumb.length == 0 && poll.count == 0)
                text = TGMaterialChatLocalized(@"Message.Unsupported", @"…");
        }

        bool head = ![self message:message groupsWith:older];
        bool showAuthor = group && !message.outgoing && !service && head;
        bool tail = ![self message:message groupsWith:newer];
        bool showDay = older == nil || ![self message:message sameDayAs:older];
        int64_t authorId = message.fromUid != 0 ? message.fromUid : _peerId;

        [rows addObject:@{
            @"key": key,
            @"kind": service ? @"service" : @"message",
            @"outgoing": @(message.outgoing && !service),
            @"text": text,
            @"media": media,
            @"mediaIcon": mediaIcon,
            @"author": showAuthor ? [self authorNameForMessage:message] : @"",
            @"colorIndex": @(TGMaterialChatColorIndex(authorId)),
            @"showAuthor": @(showAuthor),
            @"head": @(head),
            @"tail": @(tail),
            @"time": [TGDateUtils stringForShortTime:(int)message.date] ?: @"",
            @"delivery": service ? @"" : [self deliveryForMessage:message],
            @"edited": @(message.editDate > DBL_EPSILON),
            @"day": showDay ? ([_dayFormatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:message.date]] ?: @"") : @"",
            @"replyAuthor": replyAuthor ?: @"",
            @"replyText": replyText ?: @"",
            @"thumb": thumb ?: @"",
            @"thumbWidth": @(thumbSize.width),
            @"thumbHeight": @(thumbSize.height),
            @"video": @(video),
            @"duration": duration ?: @"",
            @"formats": formats,
            @"mediaSubtitle": mediaSubtitle,
            @"mediaState": mediaState,
            @"forward": service ? @"" : [self forwardTitleForMessage:message],
            @"replyKey": replyKey,
            @"reactions": service ? @[] : [self reactionsForMessage:message],
            @"views": message.viewCount.viewCount > 0 ? TGMaterialChatShortCount(message.viewCount.viewCount) : @"",
            @"sticker": @(sticker),
            @"unreadTitle": _firstUnreadMessageId != 0 && message.mid == _firstUnreadMessageId ? TGLocalized(@"Conversation.UnreadMessages") : @"",
            @"badge": badge,
            @"round": @(round),
            @"buttons": service ? @[] : [self buttonsForMessage:message],
            @"poll": poll
        }];
    }

    _messagesByKey = messagesByKey;
    [_pageView setRows:rows forList:OGMaterialListMessages];
}

- (void)applyPeer
{
    NSString *title = @"";
    NSString *subtitle = @"";
    NSString *avatar = @"";
    NSString *initials = @"";
    NSString *kind = @"user";
    bool subtitleAccent = false;

    if (TGPeerIdIsUser(_peerId))
    {
        if ([self isSavedMessages])
        {
            kind = @"saved";
            title = TGLocalized(@"DialogList.SavedMessages");
        }
        else
        {
            title = TGOnegramDisplayText(_user.displayName ?: @"");
            avatar = _user.photoUrlSmall ?: @"";
            initials = TGMaterialChatInitials(_user.firstName, _user.lastName);
            if (_user.isBot)
            {
                kind = @"bot";
                subtitle = TGLocalized(@"Bot.GenericBotStatus");
            }
            else if (_user.presence.online)
            {
                subtitle = TGLocalized(@"Presence.online");
                subtitleAccent = true;
            }
            else if (_user != nil)
                subtitle = [TGDateUtils stringForRelativeLastSeen:_user.presence.lastSeen] ?: @"";
        }
    }
    else
    {
        bool broadcast = [self isBroadcastChannel];
        kind = broadcast ? @"channel" : @"group";
        title = TGOnegramDisplayText(_conversation.chatTitle ?: @"");
        avatar = _conversation.chatPhotoSmall ?: @"";
        initials = TGMaterialChatTitleInitials(title);
        int count = _conversation.chatParticipantCount;
        if (count > 0)
            subtitle = [effectiveLocalization() getPluralized:broadcast ? @"Conversation.StatusSubscribers" : @"Conversation.StatusMembers" count:count];
        else if (broadcast)
            subtitle = TGLocalized(@"Channel.Status");
    }

    NSString *typing = [self typingSubtitle];
    if (typing.length != 0)
    {
        subtitle = typing;
        subtitleAccent = true;
    }

    [_pageView setStateValue:@{
        @"title": title ?: @"",
        @"subtitle": subtitle ?: @"",
        @"subtitleAccent": @(subtitleAccent),
        @"avatar": avatar,
        @"initials": initials ?: @"",
        @"colorIndex": @(TGMaterialChatColorIndex(_peerId)),
        @"kind": kind
    } forKey:TGMaterialChatStatePeer];
    [self applyPanel];
    [self updatePinnedMessage];
}

- (NSDictionary *)panelWithTitle:(NSString *)title action:(NSString *)action
{
    return @{@"title": title ?: @"", @"action": action ?: @""};
}

- (NSDictionary *)currentPanel
{
    if (TGPeerIdIsUser(_peerId))
        return _user.isBot && _historyLoaded && _messages.count == 0 ? [self panelWithTitle:TGLocalized(@"Bot.Start") action:@"start"] : nil;
    if (_conversation == nil)
        return [self panelWithTitle:@"" action:nil];

    if (!_channel)
    {
        bool closed = _conversation.leftChat || _conversation.kickedFromChat || _conversation.isDeactivated;
        return closed ? [self panelWithTitle:TGLocalized(@"DialogList.DeleteConversationConfirmation") action:@"deleteChat"] : nil;
    }

    bool administrator = _conversation.channelRole == TGChannelRoleCreator || _conversation.channelAdminRights != nil;
    if (_conversation.channelBannedRights.banSendMessages)
        return [self panelWithTitle:TGLocalized(@"Conversation.RestrictedText") action:nil];
    if (_conversation.kind != TGConversationKindPersistentChannel && !_conversation.isMonoforum)
        return [self panelWithTitle:TGLocalized(@"Channel.JoinChannel") action:@"join"];
    if (_conversation.isMonoforum)
        return nil;
    if (_conversation.isChannelGroup)
        return !administrator && _conversation.defaultBannedRights.banSendMessages ? [self panelWithTitle:TGLocalized(@"Conversation.RestrictedText") action:nil] : nil;
    if (_conversation.channelRole == TGChannelRoleCreator || _conversation.channelAdminRights.canPostMessages)
        return nil;
    return [self panelWithTitle:TGLocalized([self isMuted] ? @"Conversation.Unmute" : @"Conversation.Mute") action:@"toggleMute"];
}

- (bool)isMuted
{
    return _muteUntil > (int32_t)[[NSDate date] timeIntervalSince1970];
}

- (bool)canSendMessages
{
    return [self currentPanel] == nil;
}

- (void)applyPanel
{
    NSDictionary *panel = [self currentPanel];
    bool copyProtected = [TGCopyProtection isActiveInPeerId:_peerId];
    [_pageView setStateValue:@(!copyProtected && [[_attachments companion] allowMessageForwarding]) forKey:TGMaterialChatStateSharesMessages];
    bool canSendMedia = panel == nil && [_attachments canSendMedia];
    [_pageView setStateValue:@(canSendMedia) forKey:TGMaterialChatStateCanAttach];
    [_pageView setStateValue:@(canSendMedia) forKey:TGMaterialChatStateCanRecord];
    if (panel != nil)
        [_keyboard hide];
    [_pageView setStateValue:panel ?: @{} forKey:TGMaterialChatStatePanel];
    [_pageView setStateValue:@(panel == nil) forKey:TGMaterialChatStateCanSend];
}

- (void)performPanelAction:(NSString *)action
{
    TGGenericModernConversationCompanion *companion = [_attachments companion];
    if ([action isEqualToString:@"start"])
        [companion controllerWantsToSendTextMessage:@"/start" entities:nil asReplyToMessageId:0 withAttachedMessages:nil completeGroups:nil disableLinkPreviews:false botContextResult:nil botReplyMarkup:nil];
    else if ([action isEqualToString:@"join"])
        [companion actionStageActionRequested:@"actionPanelAction" options:@{@"action": @"joinchannel"}];
    else if ([action isEqualToString:@"toggleMute"])
    {
        TGPeerNotificationSettings *settings = [[TGPeerNotificationSettings alloc] initWithMuteUntil:[self isMuted] ? 0 : INT32_MAX];
        _muteUntil = settings.muteUntil;
        [self applyPanel];
        [_actionDisposable setDisposable:[[TGPeerNotificationSettingsSignals updatePeerNotificationSettingsWithPeerId:_peerId settings:settings] startWithNext:nil]];
    }
    else if ([action isEqualToString:@"deleteChat"])
    {
        [TGAppDelegateInstance.rootController.dialogListController.dialogListCompanion deleteItem:[[TGConversation alloc] initWithConversationId:_peerId unreadCount:0 serviceUnreadCount:0] animated:false];
        [self.navigationController popToRootViewControllerAnimated:true];
    }
}

- (void)updatePinnedMessage
{
    int32_t messageId = _conversation.pinnedMessageHidden ? 0 : _conversation.pinnedMessageId;
    if (messageId == _pinnedMessageId)
        return;
    _pinnedMessageId = messageId;
    [_pageView setStateValue:@{} forKey:TGMaterialChatStatePinned];
    if (messageId == 0)
    {
        [_pinnedDisposable setDisposable:nil];
        return;
    }

    int64_t peerId = _peerId;
    int64_t accessHash = _conversation.accessHash;
    SSignal *signal = [SSignal defer:^SSignal *
    {
        TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:messageId peerId:peerId];
        if (message != nil)
            return [SSignal single:@[message]];
        return [TGDownloadMessagesSignal downloadMessages:@[[[TGDownloadMessage alloc] initWithPeerId:peerId accessHash:accessHash messageId:messageId]]];
    }];
    __weak TGMaterialChatController *weakSelf = self;
    [_pinnedDisposable setDisposable:[[signal deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *messages)
    {
        __strong TGMaterialChatController *strongSelf = weakSelf;
        for (TGMessage *message in messages)
        {
            if (message.mid == messageId && strongSelf != nil && strongSelf->_pinnedMessageId == messageId)
                [strongSelf->_pageView setStateValue:@{@"key": [[NSString alloc] initWithFormat:@"%d", messageId], @"text": [strongSelf previewTextForMessage:message]} forKey:TGMaterialChatStatePinned];
        }
    }]];
}

- (void)setLoadingEarlier:(bool)loadingEarlier
{
    _loadingEarlier = loadingEarlier;
    [_pageView setStateValue:@(loadingEarlier) forKey:TGMaterialChatStateLoadingEarlier];
}

- (void)loadEarlier
{
    if (_loadingEarlier || _historyExhausted || _messages.count < _range)
    {
        if (!_loadingEarlier && !_historyExhausted && _messages.count != 0)
            [self requestRemoteHistoryAbove:true];
        return;
    }
    _countBeforeLoad = _messages.count;
    _range += TGMaterialChatPageSize;
    [self setLoadingEarlier:true];
    [self subscribeMessages];
    [self requestRemoteHistoryAbove:true];
}

- (void)requestRemoteHistoryAbove:(bool)above
{
    TGMessage *oldest = nil;
    TGMessage *newest = nil;
    for (TGMessage *message in _messages)
    {
        if (message.mid >= TGMessageLocalMidBaseline)
            continue;
        if (newest == nil)
            newest = message;
        oldest = message;
    }

    if (above && oldest == nil)
        return;

    if (_channel)
    {
        if (_conversation == nil)
            return;
        if (above && !_loadingEarlier)
        {
            _countBeforeLoad = _messages.count;
            [self setLoadingEarlier:true];
        }
        TGMessageHole *hole = above ? [[TGMessageHole alloc] initWithMinId:1 minTimestamp:1 maxId:oldest.mid - 1 maxTimestamp:(int32_t)oldest.date] : [[TGMessageHole alloc] initWithMinId:newest != nil ? newest.mid + 1 : 1 minTimestamp:newest != nil ? (int32_t)newest.date : 1 maxId:INT32_MAX maxTimestamp:INT32_MAX];
        bool important = !_conversation.isChannelGroup;
        int64_t peerId = _peerId;
        __weak TGMaterialChatController *weakSelf = self;
        [_holeDisposable setDisposable:[[TGChannelManagementSignals channelMessageHoleForPeerId:peerId accessHash:_conversation.accessHash hole:hole direction:TGChannelHistoryHoleDirectionEarlier important:important] startWithNext:^(NSDictionary *result)
        {
            NSArray *messages = result[@"messages"];
            id removedHole = result[@"hole"];
            NSArray *removedHoles = removedHole != nil ? @[removedHole] : nil;
            [TGDatabaseInstance() addMessagesToChannel:peerId messages:messages deleteMessages:nil unimportantGroups:result[@"unimportantGroups"] addedHoles:nil removedHoles:removedHoles removedUnimportantHoles:removedHoles updatedMessageSortKeys:nil returnGroups:important keepUnreadCounters:false skipFeedUpdate:false changedMessages:^(__unused NSArray *addedMessages, __unused NSArray *removedMessages, __unused NSDictionary *updatedMessages, __unused NSArray *addedUnimportantHoles, __unused NSArray *removedUnimportantHoles)
            {
                dispatch_async(dispatch_get_main_queue(), ^
                {
                    __strong TGMaterialChatController *strongSelf = weakSelf;
                    if (strongSelf != nil)
                        [strongSelf remoteHistoryLoaded:above count:messages.count];
                });
            }];
        } error:^(__unused id error)
        {
            dispatch_async(dispatch_get_main_queue(), ^
            {
                __strong TGMaterialChatController *strongSelf = weakSelf;
                if (strongSelf != nil)
                    [strongSelf remoteHistoryLoaded:above count:0];
            });
        } completed:nil]];
        return;
    }

    NSDictionary *options = nil;
    NSString *path = nil;
    if (above)
    {
        if (!_loadingEarlier)
        {
            _countBeforeLoad = _messages.count;
            [self setLoadingEarlier:true];
        }
        options = @{@"maxMid": @(oldest.mid), @"maxDate": @((int32_t)oldest.date), @"maxLocalMid": @0, @"offset": @0, @"limit": @(TGMaterialChatPageSize)};
        path = [[NSString alloc] initWithFormat:@"/tg/conversations/(%lld)/history/(up%d)", _peerId, oldest.mid];
    }
    else
    {
        options = @{@"maxMid": @0, @"maxDate": @0, @"maxLocalMid": @0, @"offset": @0, @"limit": @(TGMaterialChatPageSize)};
        path = [[NSString alloc] initWithFormat:@"/tg/conversations/(%lld)/history/(up0)", _peerId];
    }
    [ActionStageInstance() requestActor:path options:options watcher:self];
}

- (void)actorCompleted:(int)status path:(NSString *)path result:(id)result
{
    if (![path hasPrefix:[[NSString alloc] initWithFormat:@"/tg/conversations/(%lld)/history/", _peerId]])
        return;
    bool above = ![path hasSuffix:@"/(up0)"];
    id messages = [result isKindOfClass:[NSDictionary class]] ? result[@"messages"] : nil;
    if ([messages isKindOfClass:[NSDictionary class]])
        messages = messages[@"messages"];
    NSUInteger count = status == ASStatusSuccess && [messages isKindOfClass:[NSArray class]] ? ((NSArray *)messages).count : 0;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        [self remoteHistoryLoaded:above count:count];
    });
}

- (void)remoteHistoryLoaded:(bool)above count:(NSUInteger)count
{
    if (above && count == 0)
        _historyExhausted = true;
    _historyLoaded = true;
    [self applyPanel];
    if (above)
        [self setLoadingEarlier:false];
    [self subscribeMessages];
}

- (void)applicationDidBecomeActive:(NSNotification *)__unused notification
{
    [self readHistoryIfNeeded];
}

- (void)readHistoryIfNeeded
{
    if (!_appeared || _messages.count == 0 || [UIApplication sharedApplication].applicationState != UIApplicationStateActive)
        return;
    TGMessage *newest = _messages[0];
    if (newest.mid == _lastReadMessageId)
        return;
    if ([TGOnegramGhostPolicy suppressesReadingInPeerId:_peerId])
        return;
    _lastReadMessageId = newest.mid;
    TGReadPeerMessagesRequest *request = [[TGReadPeerMessagesRequest alloc] initWithPeerId:_peerId maxMessageIndex:nil date:0 length:0 unread:false];
    [TGDatabaseInstance() transactionReadHistoryForPeerIds:@[request]];
}

- (void)setReplyMessage:(TGMessage *)message
{
    if (_editingMessageId != 0 && message != nil)
        [self cancelEditing];
    _replyMessageId = message.mid;
    if (message == nil)
        [_pageView setStateValue:@{} forKey:TGMaterialChatStateReply];
    else
        [_pageView setStateValue:@{@"author": [self authorNameForMessage:message] ?: @"", @"text": [self previewTextForMessage:message] ?: @""} forKey:TGMaterialChatStateReply];
}

- (bool)canReplyInAnotherChatToMessage:(TGMessage *)message
{
    if (message.mid <= 0 || message.mid >= TGMessageLocalMidBaseline || message.actionInfo != nil || message.messageLifetime != 0 || [message isViewOnceMedia] || TGPeerIdIsSecretChat(_peerId))
        return false;
    TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:_peerId];
    return !conversation.noForwards && !conversation.isMonoforum;
}

- (void)presentReplyOptionsFromRect:(CGRect)rect
{
    TGMessage *message = _replyMessageId == 0 ? nil : [TGDatabaseInstance() loadMessageWithMid:_replyMessageId peerId:_peerId];
    if (message == nil)
        return;
    [_pageView endEditing:true];
    
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    if ([self canReplyInAnotherChatToMessage:message])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.MessageOptionsReplyInAnotherChat") action:@"move"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.MessageOptionsReplyCancel") action:@"remove" type:TGActionSheetActionTypeDestructive]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    
    __weak TGMaterialChatController *weakSelf = self;
    TGCustomActionSheet *sheet = [[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        __strong TGMaterialChatController *strongSelf = weakSelf;
        if ([action isEqualToString:@"move"])
            [strongSelf moveReplyToAnotherChatWithMessage:message];
        else if ([action isEqualToString:@"remove"])
            [strongSelf setReplyMessage:nil];
    } target:self];
    [sheet showFromRect:rect inView:self.view animated:true];
}

- (void)moveReplyToAnotherChatWithMessage:(TGMessage *)message
{
    NSDictionary *reply = @{@"message": message, @"peerId": @(_peerId)};
    __weak TGMaterialChatController *weakSelf = self;
    [TGChatTargetPicker presentFromController:self title:TGLocalized(@"Conversation.MoveReplyToAnotherChatTitle") showSecretChats:false completion:^(int64_t peerId, TGConversation *conversation)
    {
        __strong TGMaterialChatController *strongSelf = weakSelf;
        [strongSelf setReplyMessage:nil];
        [[TGInterfaceManager instance] navigateToConversationWithId:peerId conversation:conversation performActions:@{@"crossChatReply": reply, @"ios6ForceForumTopicPicker": @(YES)}];
    }];
}

- (void)setComposerText:(NSString *)text entities:(NSArray *)entities
{
    _composerText = text ?: @"";
    _composerEntities = entities.count != 0 ? entities : nil;
    [_pageView setStateValue:_composerText forKey:TGMaterialChatStateComposerText];
    [_pageView setStateValue:@(++_composerRevision) forKey:TGMaterialChatStateComposerRevision];
}

- (void)beginEditingMessage:(TGMessage *)message
{
    if (_editingMessageId == 0)
    {
        _textBeforeEditing = _composerText;
        _entitiesBeforeEditing = _composerEntities;
    }
    _replyMessageId = 0;
    _editingMessageId = message.mid;
    [_pageView setStateValue:@{@"author": TGLocalized(@"Conversation.EditingMessagePanelTitle"), @"text": [self previewTextForMessage:message] ?: @"", @"editing": @true} forKey:TGMaterialChatStateReply];
    [self setComposerText:TGMaterialChatText(message) entities:TGMaterialChatEntities(message)];
}

- (void)cancelEditing
{
    if (_editingMessageId == 0)
        return;
    _editingMessageId = 0;
    [_pageView setStateValue:@{} forKey:TGMaterialChatStateReply];
    [self setComposerText:_textBeforeEditing entities:_entitiesBeforeEditing];
    _textBeforeEditing = nil;
    _entitiesBeforeEditing = nil;
}

- (void)sendText:(NSString *)text
{
    NSString *trimmed = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (_editingMessageId != 0)
    {
        TGGenericModernConversationCompanion *companion = [_attachments companion];
        int32_t messageId = _editingMessageId;
        TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:messageId peerId:_peerId];
        if (companion == nil || message == nil || trimmed.length == 0)
            return;
        NSArray *entities = TGMaterialChatEntitiesAfterEditing(_composerEntities, _composerText, trimmed);
        [self cancelEditing];
        [_editDisposable setDisposable:[[companion saveEditedMessageWithId:messageId text:trimmed entities:entities disableLinkPreviews:false] startWithNext:nil]];
        return;
    }
    if (trimmed.length == 0)
        return;
    [[_attachments companion] controllerDidCancelTypingActivity];
    int32_t replyToMid = _replyMessageId;
    NSArray *entities = TGMaterialChatEntitiesAfterEditing(_composerEntities, _composerText, trimmed);
    _firstUnreadResolved = true;
    _firstUnreadMessageId = 0;
    [self setReplyMessage:nil];
    [self setComposerText:@"" entities:nil];
    TGGenericModernConversationCompanion *diceCompanion = [_attachments companion];
    NSString *diceEmoji = !TGPeerIdIsSecretChat(_peerId) && [diceCompanion canSendStickers] ? [TGDiceStore sendableEmojiForText:trimmed] : nil;
    if (diceEmoji != nil)
    {
        [diceCompanion controllerWantsToSendStructuredMedia:[[TGDiceMediaAttachment alloc] initWithEmoji:diceEmoji value:0] asReplyToMessageId:replyToMid];
        [_pageView setStateValue:@(++_scrollRevision) forKey:TGMaterialChatStateScrollRevision];
        return;
    }
    SSignal *sendSignal = [SSignal complete];
    for (NSValue *rangeValue in [TGSendMessageSignals messagePartRangesForText:trimmed])
    {
        NSRange partRange = [rangeValue rangeValue];
        NSMutableArray *partEntities = [[NSMutableArray alloc] init];
        for (TGMessageEntity *entity in entities)
        {
            if (entity.range.location >= partRange.location && NSMaxRange(entity.range) <= NSMaxRange(partRange))
                [partEntities addObject:[TGOnegramTranslatorMarkup entity:entity withRange:NSMakeRange(entity.range.location - partRange.location, entity.range.length)]];
        }
        NSString *part = [trimmed substringWithRange:partRange];
        SSignal *partSignal = partEntities.count != 0 ? [TGSendMessageSignals sendTextMessageWithPeerId:_peerId text:part entities:partEntities replyToMid:replyToMid] : [TGSendMessageSignals sendTextMessageWithPeerId:_peerId text:part replyToMid:replyToMid];
        sendSignal = [sendSignal then:partSignal];
    }
    [_sendDisposable setDisposable:[sendSignal startWithNext:nil]];
    [_pageView setStateValue:@(++_scrollRevision) forKey:TGMaterialChatStateScrollRevision];
}

- (CGRect)rectFromPayload:(NSDictionary *)payload
{
    CGRect rect = CGRectMake([payload[@"x"] floatValue], [payload[@"y"] floatValue], MAX(1.0f, [payload[@"width"] floatValue]), MAX(1.0f, [payload[@"height"] floatValue]));
    return [_pageView convertRect:rect toView:self.view];
}

- (void)openClassicChatAtMessage:(int32_t)messageId
{
    NSDictionary *atMessage = messageId != 0 ? @{@"mid": @(messageId)} : nil;
    TGNavigationController *navigationController = [self.navigationController isKindOfClass:[TGNavigationController class]] ? (TGNavigationController *)self.navigationController : nil;
    [[TGInterfaceManager instance] navigateToConversationWithId:_peerId conversation:_conversation performActions:nil atMessage:atMessage clearStack:false openKeyboard:false canOpenKeyboardWhileInTransition:false navigationController:navigationController animated:true];
}

- (void)openProfile
{
    if ([self isSavedMessages])
        return;
    if (TGPeerIdIsUser(_peerId))
        [[TGInterfaceManager instance] navigateToProfileOfUser:_peerId];
    else if (!_channel)
        [self.navigationController pushViewController:[[TGGroupInfoController alloc] initWithConversationId:_peerId] animated:true];
    else if (_conversation.isMonoforum)
        [self.navigationController pushViewController:[[TGChannelInfoController alloc] initWithPeerId:TGPeerIdFromChannelId(_conversation.linkedMonoforumId)] animated:true];
    else if (_conversation.isChannelGroup)
        [self.navigationController pushViewController:[[TGChannelGroupInfoController alloc] initWithPeerId:_peerId] animated:true];
    else
        [self.navigationController pushViewController:[[TGChannelInfoController alloc] initWithPeerId:_peerId] animated:true];
}

- (void)presentMoreFromRect:(CGRect)rect
{
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    if (![self isSavedMessages])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.Info") action:@"info"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGMaterialChatLocalized(@"Material.OpenClassicChat", @"Open in classic view") action:@"classic"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    __weak TGMaterialChatController *weakSelf = self;
    TGCustomActionSheet *sheet = [[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        __strong TGMaterialChatController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if ([action isEqualToString:@"info"])
            [strongSelf openProfile];
        else if ([action isEqualToString:@"classic"])
            [strongSelf openClassicChatAtMessage:0];
    } target:self];
    [sheet showFromRect:rect inView:self.view animated:true];
}

- (NSDictionary *)menuActionWithTitle:(NSString *)title action:(NSString *)action destructive:(bool)destructive
{
    return @{@"title": TGLocalized(title), @"action": action, @"destructive": @(destructive)};
}

- (NSArray *)menuActionsForMessage:(TGMessage *)message
{
    TGGenericModernConversationCompanion *companion = [_attachments companion];
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    bool remote = message.mid < TGMessageLocalMidBaseline;
    bool regular = remote && message.actionInfo == nil;
    bool canSend = [self canSendMessages];
    bool copyProtected = [TGCopyProtection isActiveInPeerId:_peerId];
    bool forwardable = regular && !copyProtected && (companion == nil || [companion allowMessageForwarding]);
    if (message.deliveryState == TGMessageDeliveryStateFailed)
        [actions addObject:[self menuActionWithTitle:@"Conversation.MessageDialogRetry" action:@"resend" destructive:false]];
    if (canSend && regular)
        [actions addObject:[self menuActionWithTitle:@"Conversation.ContextMenuReply" action:@"reply" destructive:false]];
    if (TGMaterialChatText(message).length != 0 && !copyProtected)
        [actions addObject:[self menuActionWithTitle:@"Conversation.ContextMenuCopy" action:@"copy" destructive:false]];
    if (regular && [companion canCreateLinksToMessages])
        [actions addObject:[self menuActionWithTitle:@"Conversation.ContextMenuCopyLink" action:@"copyLink" destructive:false]];
    if (canSend && regular && message.outgoing && [companion canEditMessage:message])
        [actions addObject:[self menuActionWithTitle:@"Conversation.Edit" action:@"edit" destructive:false]];
    if ([companion canPinMessage:message])
    {
        bool pinned = _pinnedMessageId != 0 && message.mid == _pinnedMessageId;
        [actions addObject:[self menuActionWithTitle:pinned ? @"Conversation.Unpin" : @"Conversation.Pin" action:pinned ? @"unpin" : @"pin" destructive:false]];
    }
    if (forwardable)
        [actions addObject:[self menuActionWithTitle:@"Conversation.ContextMenuForward" action:@"forward" destructive:false]];
    if (forwardable && message.messageLifetime == 0 && [TGScheduledMessages supportsPeerId:_peerId])
        [actions addObject:[self menuActionWithTitle:@"Conversation.SendMessage.SetReminder" action:@"remind" destructive:false]];
    if (regular)
        [actions addObject:[self menuActionWithTitle:@"Common.Select" action:@"select" destructive:false]];
    if (message.mediaAttachments.count != 0 && message.actionInfo == nil)
        [actions addObject:@{@"title": TGMaterialChatLocalized(@"Material.OpenClassicChat", @"Open in classic view"), @"action": @"classic"}];
    if (companion == nil ? !_channel : [companion canDeleteMessage:message])
        [actions addObject:[self menuActionWithTitle:@"Conversation.ContextMenuDelete" action:@"delete" destructive:true]];
    return actions;
}

- (bool)isMessageRead:(TGMessage *)message
{
    return [[self deliveryForMessage:message] isEqualToString:@"read"];
}

- (void)presentActionsForMessage:(TGMessage *)message fromRect:(CGRect)rect
{
    NSArray *actions = [self menuActionsForMessage:message];
    if (actions.count == 0)
        return;
    [_pageView endEditing:true];
    [_contextMenu dismissAnimated:false completion:nil];

    bool reactable = message.actionInfo == nil && message.mid > 0 && message.mid < TGMessageLocalMidBaseline && message.deliveryState != TGMessageDeliveryStateFailed;
    NSDictionary *reactionListAction = reactable ? [TGMessageReactionMenuBinding menuActionForMessage:message peerId:_peerId messageRead:[self isMessageRead:message]] : nil;
    if (reactionListAction != nil)
        actions = [actions arrayByAddingObject:reactionListAction];

    UIView *hostView = self.navigationController.view ?: self.view;
    TGMessageContextMenu *menu = [[TGMessageContextMenu alloc] initWithActions:actions style:[TGMessageContextMenu currentStyle] sourceRect:[self.view convertRect:rect toView:hostView] previewImage:nil backgroundImage:nil];
    _contextMenu = menu;
    menu.menuScale = (CGFloat)[TGOnegramSettings integerForKey:TGOnegramSettingMessagesMenuScale] / 100.0f;
    menu.contentInsets = UIEdgeInsetsMake(self.controllerInset.top, 0.0f, self.controllerSafeAreaInset.bottom, 0.0f);
    if (reactionListAction != nil)
        [TGMessageReactionMenuBinding bindMenu:menu message:message peerId:_peerId messageRead:[self isMessageRead:message]];
    __weak TGMaterialChatController *weakSelf = self;
    menu.actionSelected = ^(NSDictionary *action)
    {
        [weakSelf performMenuAction:action[@"action"] message:message rect:rect];
    };
    menu.reactionSelected = ^(NSString *reaction, __unused TGReactionFlightView *flight, bool large)
    {
        [weakSelf toggleReaction:reaction large:large message:message];
    };
    menu.customReactionsRequested = ^
    {
        [weakSelf presentCustomReactionsForMessage:message];
    };
    __weak TGMessageContextMenu *weakMenu = menu;
    menu.dismissed = ^
    {
        __strong TGMaterialChatController *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_contextMenu == weakMenu)
        {
            strongSelf->_contextMenu = nil;
            [strongSelf->_contextMenuDisposable setDisposable:nil];
        }
    };
    [menu presentInView:hostView];
    if (!reactable)
        return;
    [_contextMenuDisposable setDisposable:[[[[TGMessageReactions policyForPeerId:_peerId accessHash:_conversation.accessHash] take:1] deliverOn:[SQueue mainQueue]] startWithNext:^(OGReactionPolicy *policy)
    {
        __strong TGMaterialChatController *strongSelf = weakSelf;
        __strong TGMessageContextMenu *strongMenu = weakMenu;
        if (strongSelf == nil || strongMenu == nil)
            return;
        __weak SMetaDisposable *weakDisposable = strongSelf->_contextMenuDisposable;
        strongMenu.reactionSectionsRequested = ^
        {
            [weakDisposable setDisposable:[[[policy sectionsForMessage:message] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *sections)
            {
                [weakMenu setReactionSections:sections];
            }]];
        };
        [strongMenu setReactions:[policy reactionsForMessage:message] chosenReactions:OGMessageChosenReactions(message) customReactionsAvailable:[policy allowsCustomReactionsForMessage:message]];
    } error:^(id error)
    {
        TGLog(@"[TGMaterialChatController] reaction policy failed: %@", error);
    } completed:nil]];
}

- (void)toggleReaction:(NSString *)reaction large:(bool)large message:(TGMessage *)message
{
    [TGMessageReactions toggleReaction:reaction large:large message:message peerId:_peerId accessHash:_conversation.accessHash];
}

- (void)presentCustomReactionsForMessage:(TGMessage *)message
{
    if (self.navigationController == nil || ![TGCustomEmojiSignals canSendCustomEmoji])
        return;
    TGCustomEmojiPickerController *pickerController = [[TGCustomEmojiPickerController alloc] initWithTitle:TGLocalized(@"MessageReactions.CustomReaction") removeTitle:nil featuredTitle:nil featuredDocumentIds:nil];
    __weak TGMaterialChatController *weakSelf = self;
    pickerController.completion = ^(int64_t documentId)
    {
        __strong TGMaterialChatController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf.navigationController popToViewController:strongSelf animated:true];
        if (documentId != 0)
            [strongSelf toggleReaction:[TGMessageReactionItem reactionWithCustomEmojiId:documentId] large:false message:message];
    };
    [self.navigationController pushViewController:pickerController animated:true];
}

- (void)performMenuAction:(NSString *)action message:(TGMessage *)message rect:(CGRect)rect
{
    TGGenericModernConversationCompanion *companion = [_attachments companion];
    int32_t messageId = message.mid;
    if ([action isEqualToString:@"reply"])
        [self setReplyMessage:message];
    else if ([action isEqualToString:@"copy"])
        [UIPasteboard generalPasteboard].string = TGOnegramDisplayText(TGMaterialChatText(message));
    else if ([action isEqualToString:@"resend"])
        [companion controllerWantsToResendMessages:@[@(messageId)]];
    else if ([action isEqualToString:@"copyLink"])
        [self copyLinkToMessage:messageId];
    else if ([action isEqualToString:@"pin"] || [action isEqualToString:@"unpin"])
        [_actionDisposable setDisposable:[[companion updatePinnedMessage:messageId unpin:[action isEqualToString:@"unpin"]] startWithNext:nil]];
    else if ([action isEqualToString:@"edit"])
        [self beginEditingMessage:message];
    else if ([action isEqualToString:@"forward"])
        [self forwardMessages:@[message]];
    else if ([action isEqualToString:@"remind"])
        [TGReminderMenu presentForMessageIds:@[@(messageId)] peerId:_peerId inView:self.view];
    else if ([action isEqualToString:@"select"])
        [_pageView setStateValue:@{@"key": [[NSString alloc] initWithFormat:@"%d", messageId], @"revision": @(++_selectionRevision)} forKey:TGMaterialChatStateSelectionCommand];
    else if ([action isEqualToString:@"classic"])
        [self openClassicChatAtMessage:messageId];
    else if ([action isEqualToString:@"delete"])
        [self confirmDeleteMessages:@[message] fromRect:rect];
    else if ([action isEqualToString:TGMessageReactionMenuReactedAction] || [action isEqualToString:TGMessageReactionMenuSeenAction])
        [TGMessageReactionListController presentForMessage:message peerId:_peerId reaction:nil messageRead:[self isMessageRead:message] parentController:self];
}

- (void)clearSelection
{
    [_pageView setStateValue:@{@"key": @"", @"revision": @(++_selectionRevision)} forKey:TGMaterialChatStateSelectionCommand];
}

- (NSArray *)selectedMessagesFromPayload:(NSDictionary *)payload
{
    NSMutableSet *keys = [[NSMutableSet alloc] init];
    for (id key in payload[@"keys"])
        [keys addObject:TGMaterialChatString(key)];
    NSMutableArray *messages = [[NSMutableArray alloc] init];
    for (TGMessage *message in [_messages reverseObjectEnumerator])
    {
        if ([keys containsObject:[[NSString alloc] initWithFormat:@"%d", message.mid]])
            [messages addObject:message];
    }
    return messages;
}

- (void)copySelectedMessages:(NSArray *)messages
{
    NSMutableArray *texts = [[NSMutableArray alloc] init];
    for (TGMessage *message in messages)
    {
        NSString *text = TGOnegramDisplayText(TGMaterialChatText(message));
        if (text.length != 0)
            [texts addObject:text];
    }
    if (texts.count != 0 && ![TGCopyProtection isActiveInPeerId:_peerId])
        [UIPasteboard generalPasteboard].string = [texts componentsJoinedByString:@"\n\n"];
    [self clearSelection];
}

- (void)copyLinkToMessage:(int32_t)messageId
{
    TGGenericModernConversationCompanion *companion = [_attachments companion];
    [_actionDisposable setDisposable:[[[TGMessageSearchSignals shareLinkForChannelMessage:[companion requestPeerId] accessHash:[companion requestAccessHash] messageId:messageId grouped:false] deliverOn:[SQueue mainQueue]] startWithNext:^(NSString *link)
    {
        if (link.length != 0)
            [UIPasteboard generalPasteboard].string = link;
    }]];
}

- (void)openLink:(NSString *)link message:(TGMessage *)message
{
    if (link.length == 0 || message == nil)
        return;
    [_pageView endEditing:true];
    if ([link hasPrefix:@"tel:"])
    {
        NSString *phone = [TGPhoneUtils cleanInternationalPhone:[link substringFromIndex:4] forceInternational:false];
        [TGAppDelegateInstance performPhoneCall:[NSURL URLWithString:[@"tel:" stringByAppendingString:phone]]];
        return;
    }
    [[_attachments companion] actionStageActionRequested:@"openLinkRequested" options:@{@"url": link, @"mid": @(message.mid), @"hidden": @(TGMaterialChatLinkIsHidden(message, link))}];
}

- (NSString *)displayTextForLink:(NSString *)link
{
    NSDictionary *prefixes = @{@"mention://": @"@", @"hashtag://": @"#", @"cashtag://": @"$", @"command://": @"", @"tel:": @""};
    for (NSString *prefix in prefixes)
    {
        if ([link hasPrefix:prefix])
            return [prefixes[prefix] stringByAppendingString:[link substringFromIndex:prefix.length]];
    }
    return link;
}

- (void)presentActionsForLink:(NSString *)link message:(TGMessage *)message fromRect:(CGRect)rect
{
    if (link.length == 0 || message == nil)
        return;
    NSString *title = [self displayTextForLink:link];
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.LinkDialogOpen") action:@"open"]];
    if (![TGCopyProtection isActiveInPeerId:_peerId])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.LinkDialogCopy") action:@"copy"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    __weak TGMaterialChatController *weakSelf = self;
    TGCustomActionSheet *sheet = [[TGCustomActionSheet alloc] initWithTitle:title actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if ([action isEqualToString:@"open"])
            [weakSelf openLink:link message:message];
        else if ([action isEqualToString:@"copy"])
            [UIPasteboard generalPasteboard].string = title;
    } target:self];
    [sheet showFromRect:rect inView:self.view animated:true];
}

- (void)forwardMessages:(NSArray *)messages
{
    if (messages.count == 0 || [TGCopyProtection isActiveInPeerId:_peerId] || ![[_attachments companion] allowMessageForwarding])
        return;
    TGForwardTargetController *forwardController = [[TGForwardTargetController alloc] initWithForwardMessages:messages sendMessages:nil shareLink:nil showSecretChats:true];
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[forwardController]];
    if (TGIsPad())
    {
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
    }
    [self presentViewController:navigationController animated:true completion:nil];
    [self clearSelection];
}

- (void)confirmDeleteMessages:(NSArray *)messages fromRect:(CGRect)rect
{
    TGGenericModernConversationCompanion *companion = [_attachments companion];
    NSMutableArray *messageIds = [[NSMutableArray alloc] init];
    bool forEveryoneAvailable = true;
    for (TGMessage *message in messages)
    {
        if (companion == nil ? _channel : ![companion canDeleteMessage:message])
            continue;
        [messageIds addObject:@(message.mid)];
        forEveryoneAvailable = forEveryoneAvailable && message.mid < TGMessageLocalMidBaseline && [companion canDeleteMessageForEveryone:message];
    }
    if (messageIds.count == 0)
        return;
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    if (_channel)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Delete") action:@"everyone" type:TGActionSheetActionTypeDestructive]];
    else
    {
        if (forEveryoneAvailable)
            [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.DeleteMessagesForEveryone") action:@"everyone" type:TGActionSheetActionTypeDestructive]];
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(forEveryoneAvailable ? @"Conversation.DeleteMessagesForMe" : @"Common.Delete") action:@"me" type:TGActionSheetActionTypeDestructive]];
    }
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];

    int64_t peerId = _peerId;
    __weak TGMaterialChatController *weakSelf = self;
    TGCustomActionSheet *sheet = [[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if (![action isEqualToString:@"me"] && ![action isEqualToString:@"everyone"])
            return;
        static int uniqueId = 0;
        [ActionStageInstance() requestActor:[[NSString alloc] initWithFormat:@"/tg/conversation/(%lld)/deleteMessages/(materialChat%d)", peerId, uniqueId++] options:@{@"mids": messageIds, @"forEveryone": @([action isEqualToString:@"everyone"])} watcher:TGTelegraphInstance];
        __strong TGMaterialChatController *strongSelf = weakSelf;
        if (strongSelf != nil && [messageIds containsObject:@(strongSelf->_replyMessageId)])
            [strongSelf setReplyMessage:nil];
        [strongSelf clearSelection];
    } target:self];
    [sheet showFromRect:rect inView:self.view animated:true];
}

- (void)materialShell:(UIView<OGMaterialShell> *)__unused shell performAction:(NSString *)action payload:(NSDictionary *)payload
{
    if ([action isEqualToString:@"back"])
    {
        [_pageView endEditing:true];
        [self.navigationController popViewControllerAnimated:true];
    }
    else if ([action isEqualToString:@"send"])
        [self sendText:TGMaterialChatString(payload[@"text"])];
    else if ([action isEqualToString:@"composerChanged"])
        [self composerTextChanged:TGMaterialChatString(payload[@"text"])];
    else if ([action isEqualToString:@"attach"])
    {
        [_pageView endEditing:true];
        [_attachments presentMenuFromRect:[self rectFromPayload:payload] inView:self.view replyToMessageId:_replyMessageId];
    }
    else if ([action isEqualToString:@"loadEarlier"])
        [self loadEarlier];
    else if ([action isEqualToString:@"cancelReply"])
    {
        if (_editingMessageId != 0)
            [self cancelEditing];
        else
            [self setReplyMessage:nil];
    }
    else if ([action isEqualToString:@"replyOptions"])
        [self presentReplyOptionsFromRect:[self rectFromPayload:payload]];
    else if ([action isEqualToString:@"openProfile"])
        [self openProfile];
    else if ([action isEqualToString:@"openNextChat"])
        dispatch_async(dispatch_get_main_queue(), ^{ [self openNextUnreadChat]; });
    else if ([action isEqualToString:@"more"])
        [self presentMoreFromRect:[self rectFromPayload:payload]];
    else if ([action isEqualToString:@"messageActions"])
    {
        TGMessage *message = _messagesByKey[TGMaterialChatString(payload[@"key"])];
        if (message != nil)
            [self presentActionsForMessage:message fromRect:[self rectFromPayload:payload]];
    }
    else if ([action isEqualToString:@"openMessage"])
    {
        TGMessage *message = _messagesByKey[TGMaterialChatString(payload[@"key"])];
        if (message == nil)
            return;
        [_pageView endEditing:true];
        if (![_media openMessage:message inMessages:_messages companion:[_attachments companion] sourceRect:[self rectFromPayload:payload]])
            [self openClassicChatAtMessage:message.mid];
    }
    else if ([action isEqualToString:@"openLink"])
        [self openLink:TGMaterialChatString(payload[@"link"]) message:_messagesByKey[TGMaterialChatString(payload[@"key"])]];
    else if ([action isEqualToString:@"holdLink"])
        [self presentActionsForLink:TGMaterialChatString(payload[@"link"]) message:_messagesByKey[TGMaterialChatString(payload[@"key"])] fromRect:[self rectFromPayload:payload]];
    else if ([action isEqualToString:@"reply"])
    {
        TGMessage *message = _messagesByKey[TGMaterialChatString(payload[@"key"])];
        if (message != nil && message.mid < TGMessageLocalMidBaseline && message.actionInfo == nil && [self canSendMessages])
            [self setReplyMessage:message];
    }
    else if ([action isEqualToString:@"showDistantMessage"])
        [self openClassicChatAtMessage:[TGMaterialChatString(payload[@"key"]) intValue]];
    else if ([action isEqualToString:@"composerFocused"])
        [_keyboard hide];
    else if ([action isEqualToString:@"emojiInserted"])
        [self emojiInsertedWithPayload:payload];
    else if ([action isEqualToString:@"toggleStickers"])
        [self toggleKeyboardMode:TGMaterialChatKeyboardModeStickers];
    else if ([action isEqualToString:@"toggleCommands"])
        [self toggleKeyboardMode:TGMaterialChatKeyboardModeCommands];
    else if ([action isEqualToString:@"recordStart"])
        [[self recorder] start];
    else if ([action isEqualToString:@"recordFinish"])
        [self finishRecordingWithConfirmation:false];
    else if ([action isEqualToString:@"recordCancel"])
        [_recorder cancel];
    else if ([action isEqualToString:@"recordHint"])
        [self showRecordingHint];
    else if ([action isEqualToString:@"toggleReaction"])
        [self toggleReaction:TGMaterialChatString(payload[@"reaction"]) large:false message:_messagesByKey[TGMaterialChatString(payload[@"key"])]];
    else if ([action isEqualToString:@"messageButton"])
        [self activateInlineButtonWithPayload:payload];
    else if ([action isEqualToString:@"pollOption"])
        [self choosePollOptionWithPayload:payload];
    else if ([action isEqualToString:@"pollSubmit"])
    {
        TGMessage *message = _messagesByKey[TGMaterialChatString(payload[@"key"])];
        [self voteForOptions:[(NSSet *)_pollChoices[@(message.mid)] allObjects] message:message];
    }
    else if ([action isEqualToString:@"copySelected"])
        [self copySelectedMessages:[self selectedMessagesFromPayload:payload]];
    else if ([action isEqualToString:@"forwardSelected"])
        [self forwardMessages:[self selectedMessagesFromPayload:payload]];
    else if ([action isEqualToString:@"deleteSelected"])
        [self confirmDeleteMessages:[self selectedMessagesFromPayload:payload] fromRect:[self rectFromPayload:payload]];
    else if ([action isEqualToString:@"panel"])
        [self performPanelAction:TGMaterialChatString(payload[@"action"])];
}

@end
