#import "TGMaterialChatController.h"

#import "TGMaterialBundle.h"
#import "TGMaterialTheme.h"
#import "TGMaterialImageSource.h"
#import "TGMaterialChatAttachments.h"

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
#import "TGActionSheet.h"
#import "TGCustomActionSheet.h"
#import "TGOnegramGhostPolicy.h"
#import "TGOnegramSettings.h"
#import "TGQueuedReadChannelMessages.h"
#import "TGGenericModernConversationCompanion.h"
#import "TGForwardTargetController.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGDatabaseMessageDraft.h"

static const NSUInteger TGMaterialChatPageSize = 50;
static const int TGMaterialChatPlaceholderColorCount = 7;

static NSString *const TGMaterialChatStatePeer = @"peer";
static NSString *const TGMaterialChatStateReply = @"reply";
static NSString *const TGMaterialChatStateCanSend = @"canSend";
static NSString *const TGMaterialChatStateReadOnlyTitle = @"readOnlyTitle";
static NSString *const TGMaterialChatStateLoadingEarlier = @"loadingEarlier";
static NSString *const TGMaterialChatStateComposerText = @"composerText";
static NSString *const TGMaterialChatStateComposerRevision = @"composerRevision";
static NSString *const TGMaterialChatStateScrollRevision = @"scrollRevision";
static NSString *const TGMaterialChatStateCanAttach = @"canAttach";
static NSString *const TGMaterialChatStateAppBarHeight = @"appBarHeight";
static NSString *const TGMaterialChatStatePlayerHeight = @"playerHeight";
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
            else
            {
                *title = document.fileName.length != 0 ? document.fileName : TGLocalized(@"Message.File");
                *icon = @"description";
            }
            return;
        }
    }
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
    NSDictionary *_typingActivities;
    int32_t _editingMessageId;
    CFAbsoluteTime _lastTypingReport;
    SMetaDisposable *_editDisposable;
    UIView *_playerHostView;
    __weak TGNavigationController *_playerNavigationController;
    bool _playerHostActive;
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

        self.navigationBarShouldBeHidden = true;
        self.automaticallyManageScrollViewInsets = false;

        [[TGMaterialBundle runtime] setImageSource:[TGMaterialImageSource sharedSource]];
    }
    return self;
}

- (void)dealloc
{
    _pageView.delegate = nil;
    [_actionHandle reset];
    [ActionStageInstance() removeWatcher:self];
    [_messagesDisposable dispose];
    [_peerDisposable dispose];
    [_conversationDisposable dispose];
    [_holeDisposable dispose];
    [_sendDisposable dispose];
    [_editDisposable dispose];
}

- (NSArray *)messageRoles
{
    return @[@"key", @"kind", @"outgoing", @"text", @"media", @"mediaIcon", @"author", @"colorIndex", @"showAuthor", @"head", @"tail", @"time", @"delivery", @"edited", @"day", @"replyAuthor", @"replyText", @"thumb", @"thumbWidth", @"thumbHeight", @"video", @"duration"];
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
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self updatePlayerHost];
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
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    _appeared = false;
    _playerHostActive = false;
    [self updatePlayerHost];
    [_pageView endEditing:true];
    [self saveDraft];
}

- (void)restoreDraft
{
    TGDatabaseMessageDraft *draft = [TGDatabaseInstance() _peerDraft:_peerId];
    if (draft.text.length == 0)
        return;
    [self setComposerText:draft.text];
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
    TGDatabaseMessageDraft *draft = text != nil ? [[TGDatabaseMessageDraft alloc] initWithText:text entities:nil disableLinkPreview:false replyToMessageId:_replyMessageId date:(int32_t)[[NSDate date] timeIntervalSince1970]] : nil;
    [TGDatabaseInstance() dispatchOnDatabaseThread:^
    {
        [TGDatabaseInstance() updatePeerDraftInteractive:peerId draft:draft];
    } synchronous:false];
}

- (void)composerTextChanged:(NSString *)text
{
    bool grew = text.length > _composerText.length;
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
    [_pageView setStateValue:[TGMaterialTheme themeForPallete:pallete] forKey:OGMaterialStateTheme];
}

- (void)applyStrings
{
    NSArray *keys = @[
        @"Conversation.EmptyPlaceholder",
        @"Conversation.InputTextPlaceholder",
        @"Conversation.MessageEditedLabel"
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
    [_pageView setStateValue:@(MAX(inset.bottom, self.controllerSafeAreaInset.bottom)) forKey:OGMaterialStateInsetBottom];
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
    [messages sortUsingComparator:^NSComparisonResult(TGMessage *first, TGMessage *second)
    {
        if (ABS(first.date - second.date) < DBL_EPSILON)
            return first.mid > second.mid ? NSOrderedAscending : (first.mid < second.mid ? NSOrderedDescending : NSOrderedSame);
        return first.date > second.date ? NSOrderedAscending : NSOrderedDescending;
    }];

    int32_t previousNewest = _messages.count != 0 ? ((TGMessage *)_messages[0]).mid : 0;
    [self applyMessages:messages];

    TGMessage *newest = messages.count != 0 ? messages[0] : nil;
    if (newest != nil && newest.mid != previousNewest && newest.outgoing && previousNewest != 0)
        [_pageView setStateValue:@(++_scrollRevision) forKey:TGMaterialChatStateScrollRevision];

    if (_loadingEarlier && messages.count > _countBeforeLoad)
        [self setLoadingEarlier:false];
    [self readHistoryIfNeeded];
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

- (NSString *)authorNameForMessage:(TGMessage *)message
{
    if (message.fromUid == 0 || message.fromUid == _peerId)
        return _conversation.chatTitle.length != 0 ? TGOnegramDisplayText(_conversation.chatTitle) : (_user.displayName ?: @"");
    if (TGPeerIdIsUser(message.fromUid))
        return TGOnegramDisplayText([self userWithId:message.fromUid].displayName ?: @"");
    TGConversation *channel = [TGDatabaseInstance() loadChannels:@[@(message.fromUid)]][@(message.fromUid)];
    return TGOnegramDisplayText(channel.chatTitle ?: @"");
}

- (NSString *)previewTextForMessage:(TGMessage *)message
{
    NSString *text = TGMaterialChatSingleLine(TGOnegramDisplayText(message.text ?: @""));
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

        if (service)
            text = [TGReplyHeaderActionModel messageTextForActionMedia:message.actionInfo otherAttachments:message.mediaAttachments author:TGPeerIdIsUser(message.fromUid) ? [self userWithId:message.fromUid] : _conversation] ?: @"";
        else
        {
            text = TGOnegramDisplayText(message.text ?: @"");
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
                    thumb = [[TGMaterialImageSource sharedSource] uriForMediaAttachment:attachment];
                    thumbSize = TGMaterialChatThumbnailSize(dimensions);
                }
                else if ([attachment isKindOfClass:[TGVideoMediaAttachment class]] && !((TGVideoMediaAttachment *)attachment).roundMessage)
                {
                    TGVideoMediaAttachment *videoAttachment = attachment;
                    thumb = [[TGMaterialImageSource sharedSource] uriForMediaAttachment:videoAttachment];
                    thumbSize = TGMaterialChatThumbnailSize(videoAttachment.dimensions);
                    video = true;
                    duration = TGMaterialChatDuration(videoAttachment.duration);
                }
                if ([attachment isKindOfClass:[TGReplyMessageMediaAttachment class]])
                {
                    TGMessage *replyMessage = ((TGReplyMessageMediaAttachment *)attachment).replyMessage;
                    if (replyMessage != nil)
                    {
                        replyAuthor = [self authorNameForMessage:replyMessage];
                        replyText = [self previewTextForMessage:replyMessage];
                    }
                }
            }
            if (thumb.length != 0)
                media = @"";
            if (text.length == 0 && media.length == 0 && thumb.length == 0)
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
            @"duration": duration ?: @""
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
    bool canSend = true;
    NSString *readOnlyTitle = @"";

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

        if (_channel)
            canSend = _conversation != nil && [_conversation currentUserCanSendMessages];
        else
            canSend = _conversation != nil && !_conversation.leftChat && !_conversation.kickedFromChat && !_conversation.isDeactivated;
        if (!canSend)
            readOnlyTitle = subtitle;
    }

    NSString *typing = [self typingSubtitle];
    if (typing.length != 0)
    {
        subtitle = typing;
        subtitleAccent = true;
    }

    [_pageView setStateValue:@(canSend && [_attachments canSendMedia]) forKey:TGMaterialChatStateCanAttach];
    [_pageView setStateValue:@{
        @"title": title ?: @"",
        @"subtitle": subtitle ?: @"",
        @"subtitleAccent": @(subtitleAccent),
        @"avatar": avatar,
        @"initials": initials ?: @"",
        @"colorIndex": @(TGMaterialChatColorIndex(_peerId)),
        @"kind": kind
    } forKey:TGMaterialChatStatePeer];
    [_pageView setStateValue:@(canSend) forKey:TGMaterialChatStateCanSend];
    [_pageView setStateValue:readOnlyTitle ?: @"" forKey:TGMaterialChatStateReadOnlyTitle];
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
    if (above)
        [self setLoadingEarlier:false];
    [self subscribeMessages];
}

- (void)readHistoryIfNeeded
{
    if (!_appeared || _messages.count == 0)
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

- (void)setComposerText:(NSString *)text
{
    _composerText = text ?: @"";
    [_pageView setStateValue:_composerText forKey:TGMaterialChatStateComposerText];
    [_pageView setStateValue:@(++_composerRevision) forKey:TGMaterialChatStateComposerRevision];
}

- (NSString *)editableTextForMessage:(TGMessage *)message
{
    for (id attachment in message.mediaAttachments)
    {
        if ([attachment isKindOfClass:[TGImageMediaAttachment class]] || [attachment isKindOfClass:[TGVideoMediaAttachment class]] || [attachment isKindOfClass:[TGDocumentMediaAttachment class]])
            return message.caption ?: @"";
    }
    return message.text ?: @"";
}

- (void)beginEditingMessage:(TGMessage *)message
{
    _replyMessageId = 0;
    _editingMessageId = message.mid;
    [_pageView setStateValue:@{@"author": TGLocalized(@"Conversation.EditingMessagePanelTitle"), @"text": [self previewTextForMessage:message] ?: @"", @"editing": @true} forKey:TGMaterialChatStateReply];
    [self setComposerText:[self editableTextForMessage:message]];
}

- (void)cancelEditing
{
    if (_editingMessageId == 0)
        return;
    _editingMessageId = 0;
    [_pageView setStateValue:@{} forKey:TGMaterialChatStateReply];
    [self setComposerText:@""];
}

- (void)sendText:(NSString *)text
{
    NSString *trimmed = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (_editingMessageId != 0)
    {
        TGGenericModernConversationCompanion *companion = [_attachments companion];
        int32_t messageId = _editingMessageId;
        [self cancelEditing];
        if (companion != nil && trimmed.length != 0)
            [_editDisposable setDisposable:[[companion saveEditedMessageWithId:messageId text:trimmed entities:nil disableLinkPreviews:false] startWithNext:nil]];
        return;
    }
    if (trimmed.length == 0)
        return;
    [[_attachments companion] controllerDidCancelTypingActivity];
    int32_t replyToMid = _replyMessageId;
    [self setReplyMessage:nil];
    [self setComposerText:@""];
    [_sendDisposable setDisposable:[[TGSendMessageSignals sendTextMessageWithPeerId:_peerId text:trimmed replyToMid:replyToMid] startWithNext:nil]];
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

- (void)presentActionsForMessage:(TGMessage *)message fromRect:(CGRect)rect
{
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    bool canSend = !(TGPeerIdIsChannel(_peerId) || TGPeerIdIsGroup(_peerId)) || (_channel ? [_conversation currentUserCanSendMessages] : (!_conversation.leftChat && !_conversation.kickedFromChat));
    bool remote = message.mid < TGMessageLocalMidBaseline;
    if (canSend && remote && message.actionInfo == nil)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.ContextMenuReply") action:@"reply"]];
    if (message.text.length != 0)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.ContextMenuCopy") action:@"copy"]];
    TGGenericModernConversationCompanion *companion = [_attachments companion];
    if (canSend && remote && message.actionInfo == nil && companion != nil && [companion canEditMessage:message] && message.outgoing)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.Edit") action:@"edit"]];
    if (remote && message.actionInfo == nil && (companion == nil || [companion allowMessageForwarding]))
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.ContextMenuForward") action:@"forward"]];
    if (message.mediaAttachments.count != 0 && message.actionInfo == nil)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGMaterialChatLocalized(@"Material.OpenClassicChat", @"Open in classic view") action:@"classic"]];
    bool canDelete = ![self isBroadcastChannel] || _conversation.channelRole == TGChannelRoleCreator || _conversation.channelAdminRights != nil;
    if (canDelete)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.ContextMenuDelete") action:@"delete" type:TGActionSheetActionTypeDestructive]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];

    int32_t messageId = message.mid;
    __weak TGMaterialChatController *weakSelf = self;
    TGCustomActionSheet *sheet = [[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        __strong TGMaterialChatController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if ([action isEqualToString:@"reply"])
            [strongSelf setReplyMessage:message];
        else if ([action isEqualToString:@"copy"])
            [UIPasteboard generalPasteboard].string = TGOnegramDisplayText(message.text ?: @"");
        else if ([action isEqualToString:@"edit"])
            [strongSelf beginEditingMessage:message];
        else if ([action isEqualToString:@"forward"])
            [strongSelf forwardMessage:message];
        else if ([action isEqualToString:@"classic"])
            [strongSelf openClassicChatAtMessage:messageId];
        else if ([action isEqualToString:@"delete"])
            [strongSelf confirmDeleteMessage:message fromRect:rect];
    } target:self];
    [sheet showFromRect:rect inView:self.view animated:true];
}

- (void)forwardMessage:(TGMessage *)message
{
    TGForwardTargetController *forwardController = [[TGForwardTargetController alloc] initWithForwardMessages:@[message] sendMessages:nil shareLink:nil showSecretChats:true];
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[forwardController]];
    if (TGIsPad())
    {
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
    }
    [self presentViewController:navigationController animated:true completion:nil];
}

- (void)confirmDeleteMessage:(TGMessage *)message fromRect:(CGRect)rect
{
    bool forEveryoneAvailable = !_channel && !TGPeerIdIsUser(_peerId) ? message.outgoing : (TGPeerIdIsUser(_peerId) && ![self isSavedMessages] && message.mid < TGMessageLocalMidBaseline);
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
    int32_t messageId = message.mid;
    __weak TGMaterialChatController *weakSelf = self;
    TGCustomActionSheet *sheet = [[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if (![action isEqualToString:@"me"] && ![action isEqualToString:@"everyone"])
            return;
        static int uniqueId = 0;
        [ActionStageInstance() requestActor:[[NSString alloc] initWithFormat:@"/tg/conversation/(%lld)/deleteMessages/(materialChat%d)", peerId, uniqueId++] options:@{@"mids": @[@(messageId)], @"forEveryone": @([action isEqualToString:@"everyone"])} watcher:TGTelegraphInstance];
        __strong TGMaterialChatController *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_replyMessageId == messageId)
            [strongSelf setReplyMessage:nil];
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
    else if ([action isEqualToString:@"openProfile"])
        [self openProfile];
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
        if (message != nil)
            [self openClassicChatAtMessage:message.mid];
    }
}

@end
