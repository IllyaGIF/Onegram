#import "TGMaterialFormRows.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGMaterialImageSource.h"
#import "TGMaterialMusicCover.h"
#import "TGPresentationPallete.h"
#import "TGPresentation.h"
#import "TGTelegraph.h"
#import "TGActionSheet.h"
#import "TGAccountManager.h"
#import "TGWalletCard.h"
#import "TGDialogFilter.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGStickerPack.h"
#import "TGAnimatedStickerView.h"
#import "TGAuthSession.h"
#import "TGAppSession.h"
#import "TGChatInviteLink.h"
#import "TGOnegramProxyTools.h"
#import "TGProxyItem.h"
#import "../OnegramRuntime/OGRemoteClock.h"
#import "TGMessageReactionAvatarsView.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGSeparatorCollectionItem.h"
#import "TGSwitchCollectionItem.h"
#import "TGSwitchCollectionItemView.h"
#import "TGConversationSwitchCollectionItem.h"
#import "TGConversationSwitchCollectionItemView.h"
#import "TGVariantCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGCheckCollectionItem.h"
#import "TGRegularCheckCollectionItem.h"
#import "TGDisclosureActionCollectionItem.h"
#import "TGOnegramSliderCollectionItem.h"
#import "TGProfileActionsCollectionItem.h"
#import "TGProfileChannelCollectionItem.h"
#import "TGCollectionStaticMultilineTextItem.h"
#import "TGGroupInfoShareLinkLinkItem.h"
#import "TGVersionCollectionItem.h"
#import "TGUserInfoTextCollectionItem.h"
#import "TGUserInfoPhoneCollectionItem.h"
#import "TGUserInfoUsernameCollectionItem.h"
#import "TGUserInfoButtonCollectionItem.h"
#import "TGUserInfoVariantCollectionItem.h"
#import "TGUserInfoCollectionItem.h"
#import "TGUserInfoCollectionItemView.h"
#import "TGAccountInfoCollectionItem.h"
#import "TGGroupInfoCollectionItem.h"
#import "TGGroupInfoCollectionItemView.h"
#import "TGGroupInfoUserCollectionItem.h"
#import "TGGroupInfoUserCollectionItemView.h"
#import "TGUserCollectionItem.h"
#import "TGUserCollectionItemView.h"
#import "TGUserSubtitleCollectionItem.h"
#import "TGConversationCollectionItem.h"
#import "TGChannelModeratorCollectionItem.h"
#import "TGRevokeLinkConversationItem.h"
#import "TGSettingsAccountCollectionItem.h"
#import "TGStoryViewerCollectionItem.h"
#import "TGMessageReactionPeerCollectionItem.h"
#import "TGCachePeerItem.h"
#import "TGInviteLinkCollectionItem.h"
#import "TGDialogFilterCollectionItem.h"
#import "TGDialogFilterCategoryCollectionItem.h"
#import "TGProxyCollectionItem.h"
#import "TGAuthSessionItem.h"
#import "TGAppSessionItem.h"
#import "TGConnectedBotItem.h"
#import "TGStickerPackCollectionItem.h"
#import "TGStickerPackCollectionItemView.h"
#import "TGOnegramSettingsController.h"

static const CGFloat TGMaterialFormLeadingSide = 40.0f;
static const CGFloat TGMaterialFormValueSide = 24.0f;
static const CGFloat TGMaterialFormAvatarSide = 44.0f;
static const CGFloat TGMaterialFormProfileSide = 156.0f;
static const int TGMaterialFormColorCount = 7;

static NSString *const TGMaterialFormMenuCopy = @"copy";
static NSString *const TGMaterialFormMenuCopyLink = @"copyLink";
static NSString *const TGMaterialFormMenuPromote = @"promote";
static NSString *const TGMaterialFormMenuRestrict = @"restrict";
static NSString *const TGMaterialFormMenuDelete = @"delete";
static NSString *const TGMaterialFormActionMusic = @"music";
static NSString *const TGMaterialFormActionRating = @"rating";
static NSString *const TGMaterialFormActionWallet = @"wallet";

static NSString *TGMaterialFormString(NSString *string)
{
    return string.length == 0 ? @"" : string;
}

static NSString *TGMaterialFormTrimmedString(NSString *string)
{
    return TGMaterialFormString([string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]);
}

static NSString *TGMaterialFormColorName(UIColor *color)
{
    return [[NSString alloc] initWithFormat:@"#%06x", (unsigned int)(TGColorHexCode(color) & 0xffffff)];
}

static void TGMaterialFormSetMusicCover(NSMutableDictionary *row, TGDisclosureActionCollectionItem *item)
{
    __weak TGDisclosureActionCollectionItem *weakItem = item;
    TGMaterialMusicCover *cover = [TGMaterialMusicCover coverForDocument:item.musicDocument loaded:^
    {
        __strong TGDisclosureActionCollectionItem *strongItem = weakItem;
        [strongItem.contentObserver collectionItemContentChanged:strongItem];
    }];
    if (cover == nil)
        return;
    row[@"image"] = [[TGMaterialImageSource sharedSource] uriForImage:cover.image side:TGMaterialMusicCoverSide];
    TGPresentationPallete *pallete = [cover pallete];
    if (pallete == nil)
        return;
    row[@"background"] = TGMaterialFormColorName(pallete.accentContainerColor);
    row[@"foreground"] = TGMaterialFormColorName(pallete.accentContainerTextColor);
}

static void TGMaterialFormSetMusic(NSMutableDictionary *row, TGDisclosureActionCollectionItem *item)
{
    TGDocumentMediaAttachment *document = item.musicDocument;
    row[@"icon"] = @"music_note";
    row[@"trailing"] = @"play";
    for (id attribute in document.attributes)
    {
        if (![attribute isKindOfClass:[TGDocumentAttributeAudio class]])
            continue;
        NSString *title = TGMaterialFormTrimmedString(((TGDocumentAttributeAudio *)attribute).title);
        NSString *performer = TGMaterialFormTrimmedString(((TGDocumentAttributeAudio *)attribute).performer);
        if (title.length != 0 && performer.length != 0)
        {
            row[@"title"] = title;
            row[@"subtitle"] = performer;
        }
        break;
    }
}

static NSString *TGMaterialFormInitials(NSString *first, NSString *second)
{
    NSMutableString *initials = [[NSMutableString alloc] init];
    for (NSString *part in @[TGMaterialFormString(first), TGMaterialFormString(second)])
    {
        NSString *trimmed = [part stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (trimmed.length != 0)
            [initials appendString:[[trimmed substringWithRange:[trimmed rangeOfComposedCharacterSequenceAtIndex:0]] uppercaseString]];
    }
    return initials;
}

static NSString *TGMaterialFormHeaderTitle(NSString *title)
{
    NSUInteger length = title.length;
    if (length < 5 || ![title isEqualToString:[title uppercaseString]] || [title rangeOfCharacterFromSet:[NSCharacterSet decimalDigitCharacterSet]].location != NSNotFound)
        return TGMaterialFormString(title);
    NSRange first = [title rangeOfComposedCharacterSequenceAtIndex:0];
    return [[title substringWithRange:first] stringByAppendingString:[[title substringFromIndex:NSMaxRange(first)] lowercaseString]];
}

static NSString *TGMaterialFormEscaped(NSString *text)
{
    NSString *escaped = [text stringByReplacingOccurrencesOfString:@"&" withString:@"&amp;"];
    escaped = [escaped stringByReplacingOccurrencesOfString:@"<" withString:@"&lt;"];
    escaped = [escaped stringByReplacingOccurrencesOfString:@">" withString:@"&gt;"];
    return [escaped stringByReplacingOccurrencesOfString:@"\n" withString:@"<br>"];
}

static NSString *TGMaterialFormCommentMarkup(NSAttributedString *text)
{
    NSMutableString *markup = [[NSMutableString alloc] init];
    [text enumerateAttributesInRange:NSMakeRange(0, text.length) options:0 usingBlock:^(NSDictionary *attributes, NSRange range, __unused BOOL *stop)
    {
        NSString *fragment = TGMaterialFormEscaped([text.string substringWithRange:range]);
        UIFont *font = attributes[NSFontAttributeName];
        if ([font isKindOfClass:[UIFont class]] && [font isEqual:TGBoldSystemFontOfSize(font.pointSize)])
            fragment = [[NSString alloc] initWithFormat:@"<b>%@</b>", fragment];
        if (attributes[NSForegroundColorAttributeName] != nil)
            fragment = [[NSString alloc] initWithFormat:@"<a href=\"0\">%@</a>", fragment];
        [markup appendString:fragment];
    }];
    return markup;
}

static NSArray *TGMaterialFormLinks(NSString *text)
{
    NSMutableArray *links = [[NSMutableArray alloc] init];
    NSUInteger position = 0;
    NSArray *results = [TGMessage textCheckingResultsForText:text highlightMentionsAndTags:true highlightCommands:false entities:nil];
    results = [results sortedArrayUsingComparator:^NSComparisonResult(id first, id second)
    {
        NSUInteger firstLocation = [first range].location;
        NSUInteger secondLocation = [second range].location;
        return firstLocation < secondLocation ? NSOrderedAscending : (firstLocation > secondLocation ? NSOrderedDescending : NSOrderedSame);
    }];
    for (id result in results)
    {
        NSRange range = [result range];
        if (range.location == NSNotFound || range.location < position || NSMaxRange(range) > text.length)
            continue;
        NSString *link = nil;
        if ([result isKindOfClass:[NSTextCheckingResult class]])
        {
            NSTextCheckingResult *match = result;
            link = match.resultType == NSTextCheckingTypePhoneNumber ? [[NSString alloc] initWithFormat:@"tel:%@", match.phoneNumber] : [match.URL absoluteString];
        }
        else if ([result isKindOfClass:[TGTextCheckingResult class]])
        {
            TGTextCheckingResult *match = result;
            if (match.type == TGTextCheckingResultTypeMention)
                link = [[NSString alloc] initWithFormat:@"mention://%@", match.contents];
            else if (match.type == TGTextCheckingResultTypeHashtag)
                link = [[NSString alloc] initWithFormat:@"hashtag://%@", match.contents];
            else if (match.type == TGTextCheckingResultTypeCashtag)
                link = [[NSString alloc] initWithFormat:@"cashtag://%@", match.contents];
            else if (match.type == TGTextCheckingResultTypeLink)
                link = match.contents;
        }
        if (link.length == 0)
            continue;
        [links addObject:@{@"range": [NSValue valueWithRange:range], @"link": link}];
        position = NSMaxRange(range);
    }
    return links;
}

static NSString *TGMaterialFormLinkedMarkup(NSString *text, NSArray *links)
{
    NSMutableString *markup = [[NSMutableString alloc] init];
    NSUInteger position = 0;
    NSUInteger index = 0;
    for (NSDictionary *link in links)
    {
        NSRange range = [link[@"range"] rangeValue];
        [markup appendString:TGMaterialFormEscaped([text substringWithRange:NSMakeRange(position, range.location - position)])];
        [markup appendFormat:@"<a href=\"%lu\">%@</a>", (unsigned long)index, TGMaterialFormEscaped([text substringWithRange:range])];
        position = NSMaxRange(range);
        index++;
    }
    [markup appendString:TGMaterialFormEscaped([text substringFromIndex:position])];
    return markup;
}

static NSString *TGMaterialFormTone(UIColor *color, TGPresentation *presentation, NSString *fallback)
{
    if (color == nil)
        return fallback;
    TGPresentationPallete *pallete = presentation.pallete;
    if ([color isEqual:pallete.collectionMenuDestructiveColor] || [color isEqual:pallete.destructiveColor])
        return @"error";
    if ([color isEqual:pallete.collectionMenuAccentColor] || [color isEqual:pallete.accentColor])
        return @"accent";
    if ([color isEqual:pallete.collectionMenuVariantColor])
        return @"muted";
    CGColorRef colorRef = color.CGColor;
    if (CGColorGetNumberOfComponents(colorRef) != 4)
        return @"";
    const CGFloat *components = CGColorGetComponents(colorRef);
    if (components[0] > 0.6f && components[1] < 0.45f && components[2] < 0.45f)
        return @"error";
    if (components[2] > 0.6f && components[0] < 0.45f)
        return @"accent";
    return @"";
}

static NSString *TGMaterialFormIconName(NSString *iconName)
{
    static NSDictionary *names = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        names = @{
            @"telephone-fill": @"call",
            @"bell-fill": @"notifications",
            @"bell-slash-fill": @"notifications_off",
            @"chat-left-dots-fill": @"chat",
            @"person-lines-fill": @"contacts",
            @"chat-left-quote-fill": @"format_quote",
            @"book-fill": @"menu_book"
        };
    });
    return iconName.length == 0 ? @"" : TGMaterialFormString(names[iconName]);
}

static NSString *TGMaterialFormActionIcon(TGProfileActionIcon icon)
{
    switch (icon)
    {
        case TGProfileActionIconMessage: return @"chat";
        case TGProfileActionIconCall: return @"call";
        case TGProfileActionIconMute: return @"notifications_off";
        case TGProfileActionIconUnmute: return @"notifications";
        case TGProfileActionIconShare: return @"share";
        case TGProfileActionIconLeave: return @"logout";
        case TGProfileActionIconMore: return @"more_horiz";
        case TGProfileActionIconAddMember: return @"person_add";
        case TGProfileActionIconSearch: return @"search";
        case TGProfileActionIconEdit: return @"edit";
        case TGProfileActionIconCamera: return @"photo_camera";
        case TGProfileActionIconProfile: return @"account_circle";
        case TGProfileActionIconGift: return @"redeem";
        case TGProfileActionIconStory: return @"auto_stories";
        case TGProfileActionIconSettings: return @"settings";
        case TGProfileActionIconBolt: return @"bolt";
        case TGProfileActionIconHeart: return @"favorite";
        case TGProfileActionIconHeartFilled: return @"favorite";
        case TGProfileActionIconVoiceChat: return @"graphic_eq";
    }
    return @"more_horiz";
}

static NSString *TGMaterialFormCategoryIcon(int32_t category)
{
    switch (category)
    {
        case TGDialogFilterIncludeContacts: return @"person";
        case TGDialogFilterIncludeNonContacts: return @"person_off";
        case TGDialogFilterIncludeGroups: return @"groups";
        case TGDialogFilterIncludeChannels: return @"campaign";
        case TGDialogFilterIncludeBots: return @"smart_toy";
        case TGDialogFilterExcludeMuted: return @"notifications_off";
        case TGDialogFilterExcludeRead: return @"mark_chat_read";
        case TGDialogFilterExcludeArchived: return @"archive";
        default: return @"folder";
    }
}

static NSString *TGMaterialFormDeviceIcon(TGAuthSession *session)
{
    NSString *description = [[[NSString alloc] initWithFormat:@"%@ %@ %@", session.deviceModel, session.platform, session.systemVersion] lowercaseString];
    if ([description rangeOfString:@"android"].location != NSNotFound)
        return @"android";
    for (NSString *name in @[@"iphone", @"ipod", @"ipad", @"ios"])
    {
        if ([description rangeOfString:name].location != NSNotFound)
            return @"phone_iphone";
    }
    return @"computer";
}

static UIImage *TGMaterialFormEmojiImage(NSString *emoji)
{
    static NSCache *images = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        images = [[NSCache alloc] init];
    });
    if (emoji.length == 0)
        return nil;
    UIImage *image = [images objectForKey:emoji];
    if (image == nil)
    {
        image = TGEmojiImageOfSize(emoji, TGMaterialFormValueSide);
        if (image != nil)
            [images setObject:image forKey:emoji];
    }
    return image;
}

static UIImage *TGMaterialFormAccountImage(TGAccountRecord *account)
{
    static NSCache *images = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        images = [[NSCache alloc] init];
    });
    NSString *path = [[TGAccountManager instance] avatarPathForAccount:account];
    if (path.length == 0)
        return nil;
    NSDate *date = [[[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil] fileModificationDate];
    if (date == nil)
        return nil;
    NSString *key = [[NSString alloc] initWithFormat:@"%@:%f", path, [date timeIntervalSinceReferenceDate]];
    UIImage *image = [images objectForKey:key];
    if (image == nil)
    {
        image = [UIImage imageWithContentsOfFile:path];
        if (image != nil)
            [images setObject:image forKey:key];
    }
    return image;
}

static NSString *TGMaterialFormImageUri(UIImage *image, CGFloat side)
{
    return [[TGMaterialImageSource sharedSource] uriForImage:image side:side];
}

static void TGMaterialFormSetPeer(NSMutableDictionary *row, id peer)
{
    row[@"avatarVisible"] = @true;
    if ([peer isKindOfClass:[TGUser class]])
    {
        TGUser *user = peer;
        row[@"title"] = TGMaterialFormString(user.displayName);
        row[@"avatar"] = TGMaterialFormString(user.photoFullUrlSmall);
        row[@"initials"] = TGMaterialFormInitials(user.firstName, user.lastName);
        row[@"colorIndex"] = @((int)(llabs((int64_t)user.uid) % TGMaterialFormColorCount));
    }
    else if ([peer isKindOfClass:[TGConversation class]])
    {
        TGConversation *conversation = peer;
        row[@"title"] = TGMaterialFormString(conversation.chatTitle);
        row[@"avatar"] = TGMaterialFormString(conversation.chatPhotoFullSmall);
        NSArray *words = [conversation.chatTitle componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        row[@"initials"] = TGMaterialFormInitials(words.count > 0 ? words[0] : nil, words.count > 1 ? words[1] : nil);
        row[@"colorIndex"] = @((int)(llabs(conversation.conversationId) % TGMaterialFormColorCount));
    }
}

static void TGMaterialFormSetStatus(NSMutableDictionary *row, NSString *status, bool active)
{
    row[@"subtitle"] = TGMaterialFormString(status);
    row[@"subtitleTone"] = active ? @"accent" : @"";
}

static void TGMaterialFormSetChecking(NSMutableDictionary *row, bool checking, bool checked)
{
    if (!checking)
        return;
    row[TGMaterialFormRowKind] = @"line";
    row[@"trailing"] = @"checkbox";
    row[@"on"] = @(checked);
    row[@"holdable"] = @false;
    row[@"selectable"] = @true;
}

@implementation TGMaterialFormRows

+ (NSDictionary *)defaults
{
    static NSDictionary *defaults = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        defaults = @{
            TGMaterialFormRowKey: @"",
            TGMaterialFormRowKind: @"line",
            TGMaterialFormRowGap: @0,
            TGMaterialFormRowCard: @true,
            TGMaterialFormRowFirst: @false,
            TGMaterialFormRowLast: @false,
            TGMaterialFormRowSection: @"",
            @"title": @"",
            @"subtitle": @"",
            @"value": @"",
            @"icon": @"",
            @"image": @"",
            @"valueImage": @"",
            @"tone": @"",
            @"subtitleTone": @"",
            @"valueTone": @"",
            @"avatarVisible": @false,
            @"avatar": @"",
            @"initials": @"",
            @"colorIndex": @0,
            @"saved": @false,
            @"trailing": @"",
            @"buttonTitle": @"",
            @"accessoryIcon": @"",
            @"on": @false,
            @"locked": @false,
            @"enabledRow": @true,
            @"selectable": @true,
            @"holdable": @false,
            TGMaterialFormRowRemovable: @false,
            TGMaterialFormRowMovable: @false,
            @"centered": @false,
            @"links": @false,
            @"badge": @"",
            @"minimum": @0,
            @"maximum": @0,
            @"step": @1,
            @"reversed": @false,
            @"amount": @1,
            @"actions": @[],
            TGMaterialFormRowContentHeight: @0,
            @"ring": @0,
            @"verified": @false,
            @"premium": @false,
            @"busy": @false,
            @"camera": @false,
            @"background": @"",
            @"foreground": @""
        };
    });
    return defaults;
}

+ (SEL)builderForItem:(TGCollectionItem *)item
{
    static NSDictionary *builders = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        builders = @{
            @"TGHeaderCollectionItem": @"header:item:",
            @"TGCommentCollectionItem": @"comment:item:",
            @"TGSwitchCollectionItem": @"toggle:item:",
            @"TGConversationSwitchCollectionItem": @"conversationToggle:item:",
            @"TGVariantCollectionItem": @"variant:item:",
            @"TGBlockVariantCollectionItem": @"variant:item:",
            @"TGOnegramActionCollectionItem": @"variant:item:",
            @"TGButtonCollectionItem": @"button:item:",
            @"TGCheckCollectionItem": @"check:item:",
            @"TGRegularCheckCollectionItem": @"regularCheck:item:",
            @"TGDisclosureActionCollectionItem": @"disclosure:item:",
            @"TGOnegramSliderCollectionItem": @"slider:item:",
            @"TGOnegramGroupCheckCollectionItem": @"groupCheck:item:",
            @"TGProfileActionsCollectionItem": @"profileActions:item:",
            @"TGProfileChannelCollectionItem": @"profileChannel:item:",
            @"TGCollectionStaticMultilineTextItem": @"staticText:item:",
            @"TGGroupInfoShareLinkLinkItem": @"shareLink:item:",
            @"TGVersionCollectionItem": @"version:item:",
            @"TGUserInfoTextCollectionItem": @"infoText:item:",
            @"TGUserInfoPhoneCollectionItem": @"infoPhone:item:",
            @"TGUserInfoUsernameCollectionItem": @"infoUsername:item:",
            @"TGOnegramCopyValueCollectionItem": @"infoUsername:item:",
            @"TGUserInfoButtonCollectionItem": @"infoButton:item:",
            @"TGUserInfoVariantCollectionItem": @"infoVariant:item:",
            @"TGUserInfoCollectionItem": @"userProfile:item:",
            @"TGAccountInfoCollectionItem": @"userProfile:item:",
            @"TGGroupInfoCollectionItem": @"groupProfile:item:",
            @"TGGroupInfoUserCollectionItem": @"member:item:",
            @"TGUserCollectionItem": @"user:item:",
            @"TGUserSubtitleCollectionItem": @"userSubtitle:item:",
            @"TGConversationCollectionItem": @"conversation:item:",
            @"TGChannelModeratorCollectionItem": @"moderator:item:",
            @"TGRevokeLinkConversationItem": @"revokeLink:item:",
            @"TGSettingsAccountCollectionItem": @"account:item:",
            @"TGStoryViewerCollectionItem": @"storyViewer:item:",
            @"TGMessageReactionPeerCollectionItem": @"reactionPeer:item:",
            @"TGCachePeerItem": @"cachePeer:item:",
            @"TGInviteLinkCollectionItem": @"inviteLink:item:",
            @"TGDialogFilterCollectionItem": @"filter:item:",
            @"TGDialogFilterCategoryCollectionItem": @"filterCategory:item:",
            @"TGProxyCollectionItem": @"proxy:item:",
            @"TGAuthSessionItem": @"authSession:item:",
            @"TGAppSessionItem": @"appSession:item:",
            @"TGConnectedBotItem": @"connectedBot:item:",
            @"TGStickerPackCollectionItem": @"stickerPack:item:"
        };
    });
    NSString *builder = builders[NSStringFromClass([item class])];
    return builder == nil ? NULL : NSSelectorFromString(builder);
}

+ (NSMutableDictionary *)rowForItem:(TGCollectionItem *)item
{
    if ([item isKindOfClass:[TGSeparatorCollectionItem class]])
        return nil;
    NSMutableDictionary *row = [[NSMutableDictionary alloc] initWithDictionary:[self defaults]];
    row[@"selectable"] = @(item.selectable);
    row[TGMaterialFormRowMovable] = @(item.canBeMovedToSectionAtIndex != nil);

    SEL builder = [self builderForItem:item];
    if (builder != NULL)
    {
        typedef bool (*TGMaterialFormRowBuilder)(id, SEL, NSMutableDictionary *, TGCollectionItem *);
        TGMaterialFormRowBuilder build = (TGMaterialFormRowBuilder)[self methodForSelector:builder];
        if (!build(self, builder, row, item))
            return nil;
    }
    else
        [self native:row item:item];
    if (item.linkAlias.length != 0)
        row[@"holdable"] = @true;
    return row;
}

+ (NSMutableDictionary *)rowForPeer:(id)peer key:(NSString *)key
{
    NSMutableDictionary *row = [[NSMutableDictionary alloc] init];
    row[TGMaterialFormRowKey] = key;
    TGMaterialFormSetPeer(row, peer);
    return row;
}

+ (NSDictionary *)appearanceForPeerId:(int64_t)peerId titleParts:(NSArray *)titleParts
{
    NSString *first = titleParts.count > 0 ? titleParts[0] : nil;
    NSString *second = titleParts.count > 1 ? titleParts[1] : nil;
    return @{
        @"initials": TGMaterialFormInitials(first, second),
        @"colorIndex": @((int)(llabs(peerId) % TGMaterialFormColorCount))
    };
}

+ (void)groupRows:(NSArray *)rows
{
    NSUInteger count = rows.count;
    for (NSUInteger index = 0; index < count; index++)
    {
        NSMutableDictionary *row = rows[index];
        if (![row[TGMaterialFormRowCard] boolValue])
            continue;
        NSDictionary *previousRow = index == 0 ? nil : rows[index - 1];
        NSDictionary *nextRow = index + 1 == count ? nil : rows[index + 1];
        row[TGMaterialFormRowFirst] = @(![previousRow[TGMaterialFormRowCard] boolValue] || [row[TGMaterialFormRowGap] floatValue] > FLT_EPSILON);
        row[TGMaterialFormRowLast] = @(![nextRow[TGMaterialFormRowCard] boolValue] || [nextRow[TGMaterialFormRowGap] floatValue] > FLT_EPSILON);
    }
}

+ (void)native:(NSMutableDictionary *)row item:(TGCollectionItem *)item
{
    row[TGMaterialFormRowKind] = TGMaterialFormKindNative;
    row[TGMaterialFormRowCard] = @(!item.transparent);
}

+ (bool)header:(NSMutableDictionary *)row item:(TGHeaderCollectionItem *)item
{
    row[TGMaterialFormRowKind] = TGMaterialFormKindHeader;
    row[TGMaterialFormRowCard] = @false;
    row[@"title"] = TGMaterialFormHeaderTitle(item.title);
    row[@"badge"] = TGMaterialFormString(item.badgeText);
    return item.title.length != 0 || item.badgeText.length != 0;
}

+ (bool)comment:(NSMutableDictionary *)row item:(TGCommentCollectionItem *)item
{
    if (item.hidden || (item.attributedText.length == 0 && !item.showProgress))
        return false;
    row[TGMaterialFormRowKind] = TGMaterialFormKindComment;
    row[TGMaterialFormRowCard] = @false;
    row[@"title"] = TGMaterialFormCommentMarkup(item.attributedText);
    row[@"tone"] = TGMaterialFormTone(item.textColor, item.presentation, @"");
    row[@"amount"] = @(item.alpha);
    row[@"busy"] = @(item.showProgress);
    row[@"centered"] = @(item.textAlignment == NSTextAlignmentCenter);
    row[@"selectable"] = @(item.action != nil && !item.inhibitInteraction);
    return true;
}

+ (bool)toggle:(NSMutableDictionary *)row item:(TGSwitchCollectionItem *)item
{
    row[@"title"] = TGMaterialFormString(item.title);
    row[@"subtitle"] = TGMaterialFormString(item.descriptionText);
    row[@"icon"] = TGMaterialFormIconName(item.iconName);
    row[@"buttonTitle"] = TGMaterialFormString(item.counterText);
    row[@"accessoryIcon"] = item.isExpanded ? @"expand_less" : @"expand_more";
    row[@"trailing"] = @"switch";
    row[@"on"] = @(item.isOn);
    row[@"locked"] = @(item.isRestricted);
    row[@"enabledRow"] = @(item.isEnabled);
    return true;
}

+ (bool)conversationToggle:(NSMutableDictionary *)row item:(TGConversationSwitchCollectionItem *)item
{
    TGMaterialFormSetPeer(row, item.conversation);
    row[@"trailing"] = @"switch";
    row[@"on"] = @(item.isOn);
    row[@"enabledRow"] = @(item.isEnabled);
    return true;
}

+ (bool)variant:(NSMutableDictionary *)row item:(TGVariantCollectionItem *)item
{
    row[@"title"] = TGMaterialFormString(item.title);
    row[@"tone"] = TGMaterialFormTone(item.titleColor, item.presentation, @"");
    row[@"value"] = TGMaterialFormString(item.variant);
    row[@"valueTone"] = TGMaterialFormTone(item.variantColor, item.presentation, @"");
    row[@"subtitle"] = TGMaterialFormString(item.descriptionText);
    row[@"icon"] = TGMaterialFormString(item.materialIconName);
    row[@"image"] = item.materialIconName.length != 0 ? @"" : TGMaterialFormImageUri(item.icon, TGMaterialFormLeadingSide);
    row[@"valueImage"] = TGMaterialFormImageUri(item.variantIcon, TGMaterialFormValueSide);
    row[@"enabledRow"] = @(item.enabled);
    row[@"trailing"] = item.hideArrow ? @"" : @"chevron";
    return true;
}

+ (bool)button:(NSMutableDictionary *)row item:(TGButtonCollectionItem *)item
{
    row[@"title"] = TGMaterialFormString(item.title);
    row[@"tone"] = TGMaterialFormTone(item.titleColor, item.presentation, @"accent");
    row[@"image"] = TGMaterialFormImageUri(item.icon, TGMaterialFormLeadingSide);
    row[@"centered"] = @(item.alignment == NSTextAlignmentCenter && item.icon == nil);
    row[@"enabledRow"] = @(item.enabled);
    return true;
}

+ (bool)check:(NSMutableDictionary *)row item:(TGCheckCollectionItem *)item
{
    row[@"title"] = TGMaterialFormString(item.title);
    row[@"trailing"] = item.alignToRight ? @"check" : @"radio";
    row[@"on"] = @(item.isChecked);
    return true;
}

+ (bool)groupCheck:(NSMutableDictionary *)row item:(TGOnegramGroupCheckCollectionItem *)item
{
    row[@"title"] = TGMaterialFormString(item.title);
    row[@"trailing"] = @"checkbox";
    row[@"on"] = @(item.isChecked);
    return true;
}

+ (bool)regularCheck:(NSMutableDictionary *)row item:(TGRegularCheckCollectionItem *)item
{
    row[@"title"] = TGMaterialFormString(item.title);
    row[@"trailing"] = @"checkbox";
    row[@"on"] = @(item.isChecked);
    return true;
}

+ (bool)disclosure:(NSMutableDictionary *)row item:(TGDisclosureActionCollectionItem *)item
{
    row[@"title"] = TGMaterialFormString(item.title);
    row[@"subtitle"] = TGMaterialFormString(item.subtitle);
    row[@"image"] = TGMaterialFormImageUri(item.icon, TGMaterialFormLeadingSide);
    row[@"badge"] = TGMaterialFormString(item.badge);
    row[@"trailing"] = item.hideArrow ? @"" : @"chevron";
    if (item.musicDocument != nil)
    {
        TGMaterialFormSetMusic(row, item);
        TGMaterialFormSetMusicCover(row, item);
    }
    return true;
}

+ (bool)slider:(NSMutableDictionary *)row item:(TGOnegramSliderCollectionItem *)item
{
    row[TGMaterialFormRowKind] = @"slider";
    row[@"title"] = TGMaterialFormString(item.title);
    row[@"value"] = TGMaterialFormString(item.valueFormatter != nil ? item.valueFormatter(item.value) : [[NSString alloc] initWithFormat:@"%d", (int)item.value]);
    row[@"minimum"] = @(item.minimumValue);
    row[@"maximum"] = @(item.maximumValue);
    row[@"step"] = @(MAX(1, item.step));
    row[@"reversed"] = @(item.reversed);
    row[@"amount"] = @(item.value);
    row[@"actions"] = item.stopTitles ?: @[];
    row[@"colorIndex"] = @([item selectedStopIndex] == NSNotFound ? -1 : [item selectedStopIndex]);
    return true;
}

+ (bool)profileActions:(NSMutableDictionary *)row item:(TGProfileActionsCollectionItem *)item
{
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    for (TGProfileAction *action in [item displayedActions])
    {
        [actions addObject:@{
            TGMaterialFormRowKey: [[NSString alloc] initWithFormat:@"%lu", (unsigned long)actions.count],
            @"title": TGMaterialFormString(action.title),
            @"icon": TGMaterialFormActionIcon(action.icon),
            @"destructive": @(action.destructive)
        }];
    }
    row[TGMaterialFormRowKind] = TGMaterialFormKindActions;
    row[TGMaterialFormRowCard] = @false;
    row[@"actions"] = actions;
    return actions.count != 0;
}

+ (bool)profileChannel:(NSMutableDictionary *)row item:(TGProfileChannelCollectionItem *)item
{
    TGConversation *channel = item.channel;
    TGMaterialFormSetPeer(row, channel);
    row[@"subtitle"] = channel.username.length != 0 ? [[NSString alloc] initWithFormat:@"@%@", channel.username] : TGLocalized(@"OnegramProfile.Channel");
    row[@"trailing"] = @"chevron";
    return channel != nil;
}

+ (void)linkedText:(NSMutableDictionary *)row text:(NSString *)text label:(NSString *)label
{
    row[TGMaterialFormRowKind] = @"text";
    row[@"title"] = TGMaterialFormLinkedMarkup(TGMaterialFormString(text), TGMaterialFormLinks(text));
    row[@"subtitle"] = TGMaterialFormString(label);
    row[@"links"] = @true;
    row[@"holdable"] = @(text.length != 0);
}

+ (bool)staticText:(NSMutableDictionary *)row item:(TGCollectionStaticMultilineTextItem *)item
{
    [self linkedText:row text:item.text label:nil];
    return item.text.length != 0;
}

+ (bool)shareLink:(NSMutableDictionary *)row item:(TGGroupInfoShareLinkLinkItem *)item
{
    row[TGMaterialFormRowKind] = @"text";
    row[@"title"] = TGMaterialFormString(item.text);
    return item.text.length != 0;
}

+ (bool)version:(NSMutableDictionary *)row item:(TGVersionCollectionItem *)item
{
    row[TGMaterialFormRowKind] = TGMaterialFormKindComment;
    row[TGMaterialFormRowCard] = @false;
    row[@"title"] = TGMaterialFormEscaped(TGMaterialFormString(item.version));
    row[@"centered"] = @true;
    return item.version.length != 0;
}

+ (bool)infoText:(NSMutableDictionary *)row item:(TGUserInfoTextCollectionItem *)item
{
    if (item.checking)
    {
        row[@"title"] = TGMaterialFormString(item.text);
        row[@"subtitle"] = TGMaterialFormString(item.title);
        TGMaterialFormSetChecking(row, true, item.isChecked);
        return true;
    }
    if (item.highlightLinks)
        [self linkedText:row text:item.text label:item.title];
    else
    {
        row[TGMaterialFormRowKind] = @"text";
        row[@"title"] = TGMaterialFormString(item.text);
        row[@"subtitle"] = TGMaterialFormString(item.title);
        row[@"holdable"] = @(item.text.length != 0);
    }
    return item.text.length != 0;
}

+ (bool)infoPhone:(NSMutableDictionary *)row item:(TGUserInfoPhoneCollectionItem *)item
{
    row[TGMaterialFormRowKind] = @"text";
    row[@"title"] = TGMaterialFormString(item.formattedPhone);
    row[@"subtitle"] = TGMaterialFormString(item.label);
    row[@"holdable"] = @([item itemWantsMenu]);
    TGMaterialFormSetChecking(row, item.checking, item.isChecked);
    return true;
}

+ (bool)infoUsername:(NSMutableDictionary *)row item:(TGUserInfoUsernameCollectionItem *)item
{
    row[TGMaterialFormRowKind] = @"text";
    row[@"title"] = TGMaterialFormString(item.username);
    row[@"subtitle"] = TGMaterialFormString(item.label);
    row[@"holdable"] = @([item itemWantsMenu]);
    TGMaterialFormSetChecking(row, item.checking, item.isChecked);
    return true;
}

+ (bool)infoButton:(NSMutableDictionary *)row item:(TGUserInfoButtonCollectionItem *)item
{
    row[@"title"] = TGMaterialFormString(item.title);
    row[@"tone"] = TGMaterialFormTone(item.titleColor, item.presentation, @"accent");
    row[@"icon"] = TGMaterialFormIconName(item.iconName);
    row[@"centered"] = @(item.centeredTitle);
    row[@"trailing"] = item.showsDisclosureIndicator ? @"chevron" : @"";
    return true;
}

+ (bool)infoVariant:(NSMutableDictionary *)row item:(TGUserInfoVariantCollectionItem *)item
{
    row[@"title"] = TGMaterialFormString(item.title);
    row[@"value"] = TGMaterialFormString(item.variant);
    row[@"valueImage"] = TGMaterialFormImageUri(item.variantImage, TGMaterialFormValueSide);
    row[@"icon"] = TGMaterialFormIconName(item.iconName);
    row[@"trailing"] = @"chevron";
    return true;
}

+ (bool)userProfile:(NSMutableDictionary *)row item:(TGUserInfoCollectionItem *)item
{
    if (item.editing)
    {
        [self native:row item:item];
        row[TGMaterialFormRowCard] = @true;
        return true;
    }
    TGUser *user = item.user;
    TGMaterialFormSetPeer(row, user);
    NSMutableArray *names = [[NSMutableArray alloc] init];
    NSString *firstName = [item currentFirstName];
    NSString *lastName = [item currentLastName];
    if (firstName.length != 0)
        [names addObject:firstName];
    if (lastName.length != 0)
        [names addObject:lastName];
    bool active = false;
    NSString *status = [item currentStatus:&active];
    if (item.modernSubtitleShowsContactDetails)
    {
        NSMutableArray *details = [[NSMutableArray alloc] init];
        if (item.phoneNumber.length != 0)
            [details addObject:item.phoneNumber];
        if (item.username.length != 0)
            [details addObject:item.username];
        if (details.count != 0)
        {
            status = [details componentsJoinedByString:@" • "];
            active = false;
        }
    }
    TGMaterialFormSetStatus(row, status, active);

    NSMutableArray *actions = [[NSMutableArray alloc] init];
    if (item.starsRatingLevel != nil)
        [actions addObject:@{TGMaterialFormRowKey: TGMaterialFormActionRating, @"title": [[NSString alloc] initWithFormat:@"%d", [item.starsRatingLevel intValue]], @"icon": @"star"}];
    if (item.walletBalance != nil)
        [actions addObject:@{TGMaterialFormRowKey: TGMaterialFormActionWallet, @"title": TGWalletFormatGramAmountWithCurrency([item.walletBalance longLongValue]), @"icon": @"account_balance_wallet"}];
    if (item.profileMusicDocument != nil)
        [actions addObject:@{TGMaterialFormRowKey: TGMaterialFormActionMusic, @"title": TGMaterialFormString(TGIOS6ProfileMusicTitle(item.profileMusicDocument)), @"icon": @"music_note"}];

    row[TGMaterialFormRowKind] = TGMaterialFormKindProfile;
    row[TGMaterialFormRowCard] = @false;
    row[@"title"] = [names componentsJoinedByString:@" "];
    row[@"actions"] = actions;
    row[@"ring"] = @(item.storyRingState);
    row[@"verified"] = @(user.isVerified);
    row[@"premium"] = @(user.hasPremium && !user.isVerified);
    row[@"busy"] = @([item hasUpdatingAvatar]);
    if (user.photoFullUrlBig.length != 0)
        row[@"avatar"] = user.photoFullUrlBig;
    if (item.updatingAvatar != nil)
        row[@"avatar"] = [[TGMaterialImageSource sharedSource] uriForAvatarImage:item.updatingAvatar side:TGMaterialFormProfileSide];
    if ([item isKindOfClass:[TGAccountInfoCollectionItem class]])
        row[@"camera"] = @(((TGAccountInfoCollectionItem *)item).showCameraIcon);
    return true;
}

+ (bool)groupProfile:(NSMutableDictionary *)row item:(TGGroupInfoCollectionItem *)item
{
    if (item.editing)
    {
        [self native:row item:item];
        row[TGMaterialFormRowCard] = @true;
        return true;
    }
    TGMaterialFormSetPeer(row, item.conversation);
    row[TGMaterialFormRowKind] = TGMaterialFormKindProfile;
    row[TGMaterialFormRowCard] = @false;
    row[@"title"] = TGMaterialFormString([item title]);
    row[@"subtitle"] = TGMaterialFormString([item subtitle]);
    row[@"ring"] = @(item.storyRingState);
    row[@"verified"] = @(item.conversation.isVerified);
    row[@"busy"] = @([item hasUpdatingAvatar]);
    if (item.conversation.chatPhotoFullBig.length != 0)
        row[@"avatar"] = item.conversation.chatPhotoFullBig;
    UIImage *image = item.conversation.conversationId == 0 ? [item staticAvatar] : item.updatingAvatar;
    if (image != nil)
        row[@"avatar"] = [[TGMaterialImageSource sharedSource] uriForAvatarImage:image side:TGMaterialFormProfileSide];
    return true;
}

+ (bool)member:(NSMutableDictionary *)row item:(TGGroupInfoUserCollectionItem *)item
{
    TGMaterialFormSetPeer(row, item.user != nil ? (id)item.user : (id)item.conversation);
    bool active = false;
    NSString *status = [item currentStatus:&active];
    TGMaterialFormSetStatus(row, status, active);
    row[@"value"] = TGMaterialFormString(item.customLabel);
    row[TGMaterialFormRowRemovable] = @(item.canEdit);
    row[@"holdable"] = @([self menuActionsForItem:item].count != 0);
    row[@"enabledRow"] = @(!item.disabled);
    if (item.displaySwitch)
    {
        row[@"trailing"] = @"switch";
        row[@"on"] = @(item.switchIsOn);
        row[@"enabledRow"] = @(!item.disabled && item.enableSwitch);
    }
    else if (item.displayCheck)
    {
        row[@"trailing"] = @"checkbox";
        row[@"on"] = @(item.checkIsOn);
    }
    return true;
}

+ (bool)user:(NSMutableDictionary *)row item:(TGUserCollectionItem *)item
{
    TGMaterialFormSetPeer(row, item.user);
    row[@"avatarVisible"] = @(item.showAvatar);
    row[TGMaterialFormRowRemovable] = @true;
    row[@"holdable"] = @(item.deleteActionTitle.length != 0);
    return true;
}

+ (bool)userSubtitle:(NSMutableDictionary *)row item:(TGUserSubtitleCollectionItem *)item
{
    TGMaterialFormSetPeer(row, item.user);
    row[@"subtitle"] = item.comment.length == 0 ? TGMaterialFormString(item.subtitle) : [[NSString alloc] initWithFormat:@"%@\n%@", TGMaterialFormString(item.subtitle), item.comment];
    row[@"trailing"] = item.showsDisclosure ? @"chevron" : @"";
    return true;
}

+ (bool)conversation:(NSMutableDictionary *)row item:(TGConversationCollectionItem *)item
{
    TGMaterialFormSetPeer(row, item.conversation);
    row[@"subtitle"] = TGMaterialFormString(item.status);
    return true;
}

+ (bool)moderator:(NSMutableDictionary *)row item:(TGChannelModeratorCollectionItem *)item
{
    TGUser *user = item.user;
    TGMaterialFormSetPeer(row, user);
    if (user.kind == TGUserKindBot || user.kind == TGUserKindSmartBot)
        row[@"subtitle"] = TGLocalized(@"Bot.GenericBotStatus");
    else if (user.presence.online)
        TGMaterialFormSetStatus(row, TGLocalized(@"Presence.online"), true);
    else
        row[@"subtitle"] = user.presence.lastSeen != 0 ? [TGDateUtils stringForRelativeLastSeen:user.presence.lastSeen] : TGLocalized(@"Presence.offline");
    return true;
}

+ (bool)revokeLink:(NSMutableDictionary *)row item:(TGRevokeLinkConversationItem *)item
{
    TGMaterialFormSetPeer(row, item.conversation);
    row[TGMaterialFormRowRemovable] = @(item.revoke != nil);
    row[@"holdable"] = @(item.revoke != nil);
    return true;
}

+ (bool)account:(NSMutableDictionary *)row item:(TGSettingsAccountCollectionItem *)item
{
    TGAccountRecord *account = item.account;
    if (account == nil)
    {
        row[@"title"] = TGLocalized(@"Accounts.AddAccount");
        row[@"tone"] = @"accent";
        row[@"icon"] = @"add";
        return true;
    }
    row[@"avatarVisible"] = @true;
    row[@"title"] = TGMaterialFormString([account displayName]);
    row[@"initials"] = TGMaterialFormInitials(account.firstName, account.lastName);
    row[@"colorIndex"] = @((int)(llabs((int64_t)account.userId) % TGMaterialFormColorCount));
    row[@"avatar"] = [[TGMaterialImageSource sharedSource] uriForAvatarImage:TGMaterialFormAccountImage(account) side:TGMaterialFormAvatarSide];
    row[@"trailing"] = @"chevron";
    return true;
}

+ (bool)storyViewer:(NSMutableDictionary *)row item:(TGStoryViewerCollectionItem *)item
{
    TGMaterialFormSetPeer(row, item.user);
    NSString *date = item.date != 0 ? [TGDateUtils stringForMessageListDate:item.date] : @"";
    row[@"subtitle"] = item.blocked ? [[NSString alloc] initWithFormat:@"%@ · %@", date, TGLocalized(@"StoryViewers.Blocked")] : TGMaterialFormString(date);
    if (item.hasReaction)
    {
        NSString *reaction = item.reaction.length != 0 ? item.reaction : @"❤️";
        UIImage *image = TGMaterialFormEmojiImage(reaction);
        if (image != nil)
            row[@"valueImage"] = TGMaterialFormImageUri(image, TGMaterialFormValueSide);
        else
            row[@"value"] = reaction;
    }
    return true;
}

+ (bool)reactionPeer:(NSMutableDictionary *)row item:(TGMessageReactionPeerCollectionItem *)item
{
    UIImage *image = TGMaterialFormEmojiImage(item.reaction);
    if (item.reaction.length != 0 && image == nil)
    {
        [self native:row item:item];
        return true;
    }
    TGMaterialFormSetPeer(row, item.peer);
    row[@"title"] = TGMaterialFormString([TGMessageReactionAvatarsView titleForPeer:item.peer]);
    row[@"subtitle"] = TGMaterialFormString([TGMessageReactionPeerCollectionItem dateTextForDate:item.date]);
    row[@"valueImage"] = TGMaterialFormImageUri(image, TGMaterialFormValueSide);
    return true;
}

+ (bool)cachePeer:(NSMutableDictionary *)row item:(TGCachePeerItem *)item
{
    id peer = item.peer;
    if ([peer isKindOfClass:[TGConversation class]] && ((TGConversation *)peer).additionalProperties[@"user"] != nil)
        peer = ((TGConversation *)peer).additionalProperties[@"user"];
    else if ([peer isKindOfClass:[TGUser class]] && ((TGUser *)peer).uid == TGTelegraphInstance.clientUserId)
        row[@"saved"] = @true;
    TGMaterialFormSetPeer(row, peer);
    if ([row[@"saved"] boolValue])
        row[@"title"] = TGLocalized(@"DialogList.SavedMessages");
    row[@"value"] = TGMaterialFormString([TGStringUtils stringForFileSize:item.evaluatedPeerData.totalSize]);
    row[@"trailing"] = @"chevron";
    return true;
}

+ (bool)inviteLink:(NSMutableDictionary *)row item:(TGInviteLinkCollectionItem *)item
{
    int32_t time = (int32_t)OGRemoteClockTime();
    TGInviteLinkCollectionItemState state = [TGInviteLinkCollectionItem stateForLink:item.link time:time];
    bool inactive = state == TGInviteLinkCollectionItemStateRevoked || state == TGInviteLinkCollectionItemStateExpired;
    row[@"title"] = TGMaterialFormString([item.link displayTitle]);
    row[@"subtitle"] = TGMaterialFormString([TGInviteLinkCollectionItem statusForLink:item.link time:time]);
    row[@"icon"] = inactive ? @"link_off" : @"link";
    row[@"trailing"] = @"chevron";
    return true;
}

+ (bool)filter:(NSMutableDictionary *)row item:(TGDialogFilterCollectionItem *)item
{
    row[@"title"] = TGMaterialFormString(item.title);
    row[@"subtitle"] = TGMaterialFormString(item.subtitle);
    row[@"image"] = TGMaterialFormImageUri(item.icon, TGMaterialFormLeadingSide);
    row[TGMaterialFormRowRemovable] = @(item.enableEditing && item.deletePressed != nil);
    row[@"holdable"] = @(item.enableEditing && item.deletePressed != nil);
    if (item.addButtonTitle.length != 0)
    {
        row[@"trailing"] = @"button";
        row[@"buttonTitle"] = item.addButtonTitle;
    }
    else if (item.showsDisclosure)
        row[@"trailing"] = @"chevron";
    return true;
}

+ (bool)filterCategory:(NSMutableDictionary *)row item:(TGDialogFilterCategoryCollectionItem *)item
{
    row[@"title"] = TGMaterialFormString([item displayTitle]);
    row[@"icon"] = item.iconName ?: TGMaterialFormCategoryIcon(item.category);
    row[TGMaterialFormRowRemovable] = @(item.canDelete);
    if (item.displayCheck)
    {
        row[@"trailing"] = @"check";
        row[@"on"] = @(item.checkIsOn);
    }
    else if (item.canDelete)
    {
        row[@"trailing"] = @"accessory";
        row[@"accessoryIcon"] = @"close";
    }
    return true;
}

+ (bool)proxy:(NSMutableDictionary *)row item:(TGProxyCollectionItem *)item
{
    TGProxyCachedAvailability *availability = item.availability;
    NSString *ping = [[NSString alloc] initWithFormat:TGLocalized(@"SocksProxySetup.ProxyStatusPing"), [[NSString alloc] initWithFormat:@"%d", (int)(availability.rtt * 1000)]];
    NSString *status = nil;
    if (item.state == TGConnectionStateNotConnected)
    {
        status = TGLocalized(@"SocksProxySetup.ProxyStatusChecking");
        if (availability.availability == TGProxyAvailable)
            status = ping;
        else if (availability.availability == TGProxyUnavailable)
        {
            status = TGLocalized(@"SocksProxySetup.ProxyStatusUnavailable");
            row[@"subtitleTone"] = @"error";
        }
        status = [[NSString alloc] initWithFormat:@"%@, %@", TGLocalized(item.proxy.isMTProxy ? @"SocksProxySetup.ProxyTelegram" : @"SocksProxySetup.ProxySocks5"), status];
    }
    else if (item.state == TGConnectionStateNormal)
    {
        status = TGLocalized(@"SocksProxySetup.ProxyStatusConnected");
        if (availability.rtt > 0)
            status = [[NSString alloc] initWithFormat:@"%@, %@", status, ping];
        row[@"subtitleTone"] = @"accent";
    }
    else
        status = TGLocalized(@"SocksProxySetup.ProxyStatusConnecting");
    row[@"title"] = TGMaterialFormString([TGOnegramProxyTools nameForProxy:item.proxy]);
    row[@"subtitle"] = TGMaterialFormString(status);
    row[@"icon"] = item.selected ? @"check_circle" : @"vpn_key";
    row[@"trailing"] = item.infoPressed != nil ? @"accessory" : @"";
    row[@"accessoryIcon"] = @"info";
    row[TGMaterialFormRowRemovable] = @(item.removeRequested != nil);
    row[@"holdable"] = @(item.removeRequested != nil);
    return true;
}

+ (bool)authSession:(NSMutableDictionary *)row item:(TGAuthSessionItem *)item
{
    TGAuthSession *session = item.authSession;
    NSString *title = [[NSString alloc] initWithFormat:@"%@ %@", session.appName, session.appVersion];
    if ((session.flags & 2) == 0)
        title = [title stringByAppendingFormat:@" %@", [[NSString alloc] initWithFormat:TGLocalized(@"AuthSessions.AppUnofficial"), [[NSString alloc] initWithFormat:@"%d", (int)session.apiId]]];
    NSMutableString *device = [[NSMutableString alloc] initWithString:TGMaterialFormString(session.deviceModel)];
    if (session.platform.length != 0)
        [device appendFormat:@", %@", session.platform];
    if (session.systemVersion.length != 0)
        [device appendFormat:@" %@", session.systemVersion];
    bool current = session.sessionHash == 0 || (session.flags & 1) != 0;
    row[@"title"] = title;
    row[@"subtitle"] = [[NSString alloc] initWithFormat:@"%@\n%@ • %@", device, TGMaterialFormString(session.ip), TGMaterialFormString(session.country)];
    row[@"icon"] = TGMaterialFormDeviceIcon(session);
    row[@"value"] = current ? TGLocalized(@"Presence.online") : TGMaterialFormString([TGDateUtils stringForMessageListDate:session.dateActive]);
    row[@"valueTone"] = current ? @"accent" : @"";
    [self removableSession:row removable:!current && item.removeRequested != nil];
    return true;
}

+ (bool)appSession:(NSMutableDictionary *)row item:(TGAppSessionItem *)item
{
    TGAppSession *session = item.appSession;
    NSMutableString *info = [[NSMutableString alloc] initWithString:TGMaterialFormString(session.domain)];
    if (session.browser.length != 0)
        [info appendFormat:@", %@", session.browser];
    if (session.platform.length != 0)
        [info appendFormat:@", %@", session.platform];
    TGMaterialFormSetPeer(row, session.bot);
    row[@"subtitle"] = [[NSString alloc] initWithFormat:@"%@\n%@ • %@", info, TGMaterialFormString(session.ip), TGMaterialFormString(session.region)];
    row[@"value"] = TGMaterialFormString([TGDateUtils stringForMessageListDate:session.dateActive]);
    [self removableSession:row removable:item.removeRequested != nil];
    return true;
}

+ (bool)connectedBot:(NSMutableDictionary *)row item:(TGConnectedBotItem *)item
{
    TGMaterialFormSetPeer(row, [item user]);
    row[@"subtitle"] = [[NSString alloc] initWithFormat:@"%@\n%@", [item subtitle], [item connectionText]];
    return true;
}

+ (void)removableSession:(NSMutableDictionary *)row removable:(bool)removable
{
    if (!removable)
        return;
    row[TGMaterialFormRowRemovable] = @true;
    row[@"holdable"] = @true;
    row[@"trailing"] = @"accessory";
    row[@"accessoryIcon"] = @"logout";
}

+ (bool)stickerPack:(NSMutableDictionary *)row item:(TGStickerPackCollectionItem *)item
{
    TGStickerPack *pack = item.stickerPack;
    if (item.searchStatus != TGStickerPackItemSearchStatusNone || pack == nil)
    {
        [self native:row item:item];
        return true;
    }
    bool builtin = [pack.packReference isKindOfClass:[TGStickerPackBuiltinReference class]];
    row[@"title"] = builtin ? TGLocalized(@"StickerPack.BuiltinPackName") : TGMaterialFormString(pack.title);
    if (!item.hidesStickerCount)
        row[@"subtitle"] = [[NSString alloc] initWithFormat:TGLocalized([TGStringUtils integerValueFormat:@"StickerPack.StickerCount_" value:pack.documents.count]), [[NSString alloc] initWithFormat:@"%d", (int)pack.documents.count]];
    row[@"tone"] = item.unread ? @"accent" : @"";
    row[@"icon"] = @"emoji_emotions";
    if (pack.documents.count != 0)
    {
        TGDocumentMediaAttachment *document = pack.documents[0];
        if (![TGAnimatedStickerView isAnimatedStickerDocument:document] && ![document.mimeType isEqualToString:@"video/webm"])
            row[@"image"] = [TGStickerPackCollectionItemView previewUriForDocument:document];
        else
        {
            for (id attribute in document.attributes)
            {
                if ([attribute isKindOfClass:[TGDocumentAttributeSticker class]])
                    row[@"image"] = TGMaterialFormImageUri(TGMaterialFormEmojiImage(((TGDocumentAttributeSticker *)attribute).alt), TGMaterialFormLeadingSide);
            }
        }
    }
    row[TGMaterialFormRowRemovable] = @(item.enableEditing);
    row[@"holdable"] = @(item.enableEditing && item.deleteStickerPack != nil);
    if (item.status == TGStickerPackItemStatusNotInstalled)
    {
        row[@"trailing"] = @"accessory";
        row[@"accessoryIcon"] = @"add_circle";
    }
    else if (item.status == TGStickerPackItemStatusInstalled || item.isChecked)
    {
        row[@"trailing"] = @"check";
        row[@"on"] = @true;
    }
    return true;
}

+ (void)selectItem:(TGCollectionItem *)item target:(id)target
{
    if ([item isKindOfClass:[TGCommentCollectionItem class]])
    {
        TGCommentCollectionItem *comment = (TGCommentCollectionItem *)item;
        if (comment.action != nil)
            comment.action();
        return;
    }
    [item itemSelected:target];
}

+ (void)toggleItem:(TGCollectionItem *)item
{
    if ([item isKindOfClass:[TGSwitchCollectionItem class]])
    {
        TGSwitchCollectionItem *toggle = (TGSwitchCollectionItem *)item;
        [(id<TGSwitchCollectionItemViewDelegate>)toggle switchCollectionItemViewChangedValue:(TGSwitchCollectionItemView *)[toggle boundView] isOn:!toggle.isOn];
    }
    else if ([item isKindOfClass:[TGConversationSwitchCollectionItem class]])
    {
        TGConversationSwitchCollectionItem *toggle = (TGConversationSwitchCollectionItem *)item;
        [(id<TGConversationSwitchCollectionItemViewDelegate>)toggle switchCollectionItemViewChangedValue:(TGConversationSwitchCollectionItemView *)[toggle boundView] isOn:!toggle.isOn];
    }
    else if ([item isKindOfClass:[TGGroupInfoUserCollectionItem class]])
    {
        TGGroupInfoUserCollectionItem *member = (TGGroupInfoUserCollectionItem *)item;
        bool value = !member.switchIsOn;
        [member setSwitchIsOn:value animated:true];
        [(id<TGGroupInfoUserCollectionItemViewDelegate>)member switchValueChanged:value];
    }
}

+ (void)removeItem:(TGCollectionItem *)item
{
    void (^handler)(void) = nil;
    if ([item isKindOfClass:[TGGroupInfoUserCollectionItem class]])
    {
        TGGroupInfoUserCollectionItem *member = (TGGroupInfoUserCollectionItem *)item;
        if (member.requestDelete != nil)
            member.requestDelete();
        [(id<TGGroupInfoUserCollectionItemViewDelegate>)member groupInfoUserItemViewRequestedDeleteAction:(TGGroupInfoUserCollectionItemView *)[member boundView]];
    }
    else if ([item isKindOfClass:[TGUserCollectionItem class]])
        [(id<TGUserCollectionItemViewDelegate>)item userCollectionItemViewRequestedDeleteAction:(TGUserCollectionItemView *)[item boundView]];
    else if ([item isKindOfClass:[TGRevokeLinkConversationItem class]])
        handler = ((TGRevokeLinkConversationItem *)item).revoke;
    else if ([item isKindOfClass:[TGDialogFilterCollectionItem class]])
        handler = ((TGDialogFilterCollectionItem *)item).deletePressed;
    else if ([item isKindOfClass:[TGDialogFilterCategoryCollectionItem class]])
        handler = ((TGDialogFilterCategoryCollectionItem *)item).deletePressed;
    else if ([item isKindOfClass:[TGProxyCollectionItem class]])
        handler = ((TGProxyCollectionItem *)item).removeRequested;
    else if ([item isKindOfClass:[TGAuthSessionItem class]])
        handler = ((TGAuthSessionItem *)item).removeRequested;
    else if ([item isKindOfClass:[TGAppSessionItem class]])
        handler = ((TGAppSessionItem *)item).removeRequested;
    else if ([item isKindOfClass:[TGStickerPackCollectionItem class]])
        handler = ((TGStickerPackCollectionItem *)item).deleteStickerPack;
    if (handler != nil)
        handler();
}

+ (void)performAccessoryForItem:(TGCollectionItem *)item
{
    void (^handler)(void) = nil;
    if ([item isKindOfClass:[TGDialogFilterCollectionItem class]])
        handler = ((TGDialogFilterCollectionItem *)item).addPressed;
    else if ([item isKindOfClass:[TGProxyCollectionItem class]])
        handler = ((TGProxyCollectionItem *)item).infoPressed;
    else if ([item isKindOfClass:[TGStickerPackCollectionItem class]])
        handler = ((TGStickerPackCollectionItem *)item).addStickerPack;
    else
    {
        [self removeItem:item];
        return;
    }
    if (handler != nil)
        handler();
}

+ (void)performAction:(NSString *)action forItem:(TGCollectionItem *)item
{
    if ([item isKindOfClass:[TGProfileActionsCollectionItem class]])
    {
        TGProfileActionsCollectionItem *actionsItem = (TGProfileActionsCollectionItem *)item;
        NSArray *actions = [actionsItem displayedActions];
        NSInteger index = [action integerValue];
        if (index >= 0 && index < (NSInteger)actions.count)
            [actionsItem performAction:actions[index]];
        return;
    }
    if (![item isKindOfClass:[TGUserInfoCollectionItem class]])
        return;
    TGUserInfoCollectionItem *profile = (TGUserInfoCollectionItem *)item;
    if ([action isEqualToString:TGMaterialFormActionMusic])
        [profile actionStageActionRequested:@"profileMusicTapped" options:profile.profileMusicDocument];
    else if ([action isEqualToString:TGMaterialFormActionRating])
        [profile actionStageActionRequested:@"starsRatingTapped" options:nil];
    else if ([action isEqualToString:TGMaterialFormActionWallet])
        [profile actionStageActionRequested:@"walletBalanceTapped" options:[self viewOfAction:action forItem:item]];
}

+ (void)tapAvatarOfItem:(TGCollectionItem *)item target:(id)target
{
    if ([item isKindOfClass:[TGGroupInfoCollectionItem class]])
        [(id<TGGroupInfoCollectionItemViewDelegate>)item groupInfoViewHasTappedAvatar:(TGGroupInfoCollectionItemView *)[item boundView]];
    else if ([item isKindOfClass:[TGUserInfoCollectionItem class]])
        [(TGUserInfoCollectionItem *)item actionStageActionRequested:@"avatarTapped" options:nil];
    if (item.selectable)
        [item itemSelected:target];
}

+ (UIView *)avatarViewOfItem:(TGCollectionItem *)item
{
    if ([item isKindOfClass:[TGGroupInfoCollectionItem class]])
        return [(TGGroupInfoCollectionItem *)item avatarView];
    if ([item isKindOfClass:[TGUserInfoCollectionItem class]])
        return [(TGUserInfoCollectionItem *)item avatarView];
    return nil;
}

+ (UIView *)viewOfAction:(NSString *)action forItem:(TGCollectionItem *)item
{
    if ([action isEqualToString:TGMaterialFormActionWallet] && [item isKindOfClass:[TGUserInfoCollectionItem class]])
        return [(TGUserInfoCollectionItem *)item walletBalanceView];
    return nil;
}

+ (void)adjustItem:(TGCollectionItem *)item value:(NSInteger)value finished:(bool)finished
{
    if (![item isKindOfClass:[TGOnegramSliderCollectionItem class]])
        return;
    TGOnegramSliderCollectionItem *slider = (TGOnegramSliderCollectionItem *)item;
    NSInteger step = MAX(1, slider.step);
    NSInteger stepped = slider.minimumValue + ((value - slider.minimumValue + step / 2) / step) * step;
    stepped = MAX(slider.minimumValue, MIN(slider.maximumValue, stepped));
    if (stepped != slider.value)
    {
        slider.value = stepped;
        if (slider.valueChanged != nil)
            slider.valueChanged(stepped);
    }
    if (finished && slider.valueCommitted != nil)
        slider.valueCommitted(slider.value);
}

+ (void)openLink:(NSString *)link forItem:(TGCollectionItem *)item held:(bool)held
{
    NSString *text = nil;
    void (^handler)(NSString *) = nil;
    if ([item isKindOfClass:[TGUserInfoTextCollectionItem class]])
    {
        TGUserInfoTextCollectionItem *textItem = (TGUserInfoTextCollectionItem *)item;
        text = textItem.text;
        handler = held ? textItem.holdLink : textItem.followLink;
    }
    else if ([item isKindOfClass:[TGCollectionStaticMultilineTextItem class]])
    {
        TGCollectionStaticMultilineTextItem *textItem = (TGCollectionStaticMultilineTextItem *)item;
        text = textItem.text;
        handler = held ? textItem.holdLink : textItem.followLink;
    }
    if (handler == nil || text.length == 0)
        return;
    NSArray *links = TGMaterialFormLinks(text);
    NSInteger index = [link integerValue];
    if (index >= 0 && index < (NSInteger)links.count)
        handler(links[index][@"link"]);
}

+ (NSString *)removeTitleForItem:(TGCollectionItem *)item
{
    if ([item isKindOfClass:[TGUserCollectionItem class]])
        return ((TGUserCollectionItem *)item).deleteActionTitle;
    if ([item isKindOfClass:[TGRevokeLinkConversationItem class]])
        return TGLocalized(@"GroupInfo.InviteLink.RevokeAlert.Revoke");
    if ([item isKindOfClass:[TGAuthSessionItem class]])
        return ((TGAuthSessionItem *)item).removeRequested != nil ? TGLocalized(@"Common.Close") : nil;
    if ([item isKindOfClass:[TGAppSessionItem class]])
        return TGLocalized(@"AuthSessions.LogOut");
    if ([item isKindOfClass:[TGProxyCollectionItem class]] || [item isKindOfClass:[TGDialogFilterCollectionItem class]])
        return TGLocalized(@"Common.Delete");
    if ([item isKindOfClass:[TGStickerPackCollectionItem class]])
    {
        id reference = ((TGStickerPackCollectionItem *)item).stickerPack.packReference;
        bool named = [reference isKindOfClass:[TGStickerPackIdReference class]] && ((TGStickerPackIdReference *)reference).shortName.length != 0;
        return TGLocalized(named ? @"Common.Delete" : @"StickerSettings.ContextHide");
    }
    return nil;
}

+ (NSArray *)menuActionsForItem:(TGCollectionItem *)item
{
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    if ([item isKindOfClass:[TGGroupInfoUserCollectionItem class]])
    {
        TGGroupInfoUserCollectionItem *member = (TGGroupInfoUserCollectionItem *)item;
        if (member.canPromote && member.requestPromote != nil)
            [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"GroupInfo.ActionPromote") action:TGMaterialFormMenuPromote]];
        if (member.canRestrict && member.requestRestrict != nil)
            [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"GroupInfo.ActionRestrict") action:TGMaterialFormMenuRestrict]];
        if (member.canDelete)
            [actions addObject:[[TGActionSheetAction alloc] initWithTitle:member.optionTitle.length != 0 ? member.optionTitle : TGLocalized(@"Common.Delete") action:TGMaterialFormMenuDelete type:TGActionSheetActionTypeDestructive]];
    }
    else if ([item itemWantsMenu] && [item itemCanPerformAction:@selector(copy:)])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.ContextMenuCopy") action:TGMaterialFormMenuCopy]];
    else if (item.linkAlias.length != 0)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.ContextMenuCopyLink") action:TGMaterialFormMenuCopyLink]];
    else
    {
        NSString *title = [self removeTitleForItem:item];
        if (title.length != 0)
            [actions addObject:[[TGActionSheetAction alloc] initWithTitle:title action:TGMaterialFormMenuDelete type:TGActionSheetActionTypeDestructive]];
    }
    return actions;
}

+ (void)performMenuAction:(NSString *)action forItem:(TGCollectionItem *)item
{
    if ([action isEqualToString:TGMaterialFormMenuCopy])
        [item itemPerformAction:@selector(copy:)];
    else if ([action isEqualToString:TGMaterialFormMenuCopyLink])
        [UIPasteboard generalPasteboard].string = TGOnegramSettingsLinkForAlias(item.linkAlias);
    else if ([action isEqualToString:TGMaterialFormMenuDelete])
        [self removeItem:item];
    else if ([item isKindOfClass:[TGGroupInfoUserCollectionItem class]])
    {
        TGGroupInfoUserCollectionItem *member = (TGGroupInfoUserCollectionItem *)item;
        if ([action isEqualToString:TGMaterialFormMenuPromote] && member.requestPromote != nil)
            member.requestPromote();
        else if ([action isEqualToString:TGMaterialFormMenuRestrict] && member.requestRestrict != nil)
            member.requestRestrict();
    }
}

@end
