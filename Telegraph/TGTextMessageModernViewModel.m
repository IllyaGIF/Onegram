#import "TGOnegramSettings.h"
#import "TGTextMessageModernViewModel.h"
#import "TGStoryMediaAttachment.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTelegraphConversationMessageAssetsSource.h"

#import "TGModernConversationItem.h"
#import "TGModernView.h"

#import "TGModernFlatteningViewModel.h"
#import "TGModernImageViewModel.h"
#import "TGModernTextViewModel.h"
#import "TGModernLabelViewModel.h"
#import "TGModernDateViewModel.h"
#import "TGModernRemoteImageViewModel.h"
#import "TGModernClockProgressViewModel.h"
#import "TGTextMessageBackgroundViewModel.h"

#import "TGReusableLabel.h"

#import "TGReplyHeaderModel.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGDoubleTapGestureRecognizer.h"

#import "TGWebpageFooterModel.h"

#import "TGPresentation.h"
#import "TGGlossyMessagesStyle.h"
#import "TGMessagesStyle.h"
#import "TGCustomEmojiTextAttributes.h"
#import "TGFormattedDate.h"
#import "TGRichMessageInlineImageStore.h"
#import "../OnegramUI/Core/OGConversationAppearance.h"
#import "TGOnegramMessageFilters.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageViewCountContentProperty.h"

static NSString *const TGTextMessageModernViewModelSpoilersKey = @"spoilers";
static NSString *const TGTextMessageModernViewModelFilterKey = @"onegramFilter";
static NSString *const TGTextMessageModernViewModelFilterLink = @"onegram-filter:expand";

@interface TGTextMessageModernViewModel () <UIGestureRecognizerDelegate, TGDoubleTapGestureRecognizerDelegate>
{
    TGModernTextViewModel *_textModel;
    bool _textIsRTL;
    
    NSArray *_currentLinkSelectionViews;
    bool _isBot;
    
    NSArray *_currentSearchHighlightViews;
    NSString *_text;
    bool _emojiOnly;
    bool _centerText;
    bool _isGame;
    bool _isInvoice;
    int64_t _peerId;
    bool _spoilersRevealed;
    bool _ogFilterCollapsed;
    NSArray *_customEmojiEntities;
    NSSet *_customEmojiImageKeys;
}

@end

@implementation TGTextMessageModernViewModel

static CTFontRef textFontForSize(CGFloat size)
{
    if ([TGPresentation brandedIOS6Style])
    {
        static CTFontRef brandedFont = NULL;
        static int brandedSize = 0;
        if (brandedFont == NULL || (int)size != brandedSize)
        {
            if (brandedFont != NULL)
                CFRelease(brandedFont);
            brandedFont = OGCompatCreateCTFont([[TGPresentation brandedIOS6ConversationAppearance].messageFont fontWithSize:OGInterfaceFontSize(size)]);
            brandedSize = (int)size;
        }
        return brandedFont;
    }

    static CTFontRef font = NULL;
    static int cachedSize = 0;
    
    if ((int)size != cachedSize || font == NULL)
    {
        font = TGCoreTextSystemFontOfSize(size);
        cachedSize = (int)size;
    }
    
    return font;
}

static CGFloat TGClassicTextLineHeight(CTFontRef font)
{
    return CGFloor(CTFontGetSize(font));
}

- (instancetype)initWithMessage:(TGMessage *)message hasGame:(bool)hasGame hasInvoice:(bool)hasInvoice authorPeer:(id)authorPeer viaUser:(TGUser *)viaUser context:(TGModernViewContext *)context
{
    self = [super initWithMessage:message authorPeer:authorPeer viaUser:viaUser context:context];
    if (self != nil)
    {
        _authorPeerId = message.fromUid;
        _peerId = message.cid;
        _spoilersRevealed = [self storedSpoilersRevealed];
        _isGame = hasGame;
        _isInvoice = hasInvoice;
        NSArray *textCheckingResults = nil;
        if (hasGame) {
            _text = @"";
            textCheckingResults = nil;
        } else {
            textCheckingResults = message.textCheckingResults;
            _customEmojiEntities = message.entities;
            _text = TGOnegramDisplayText([TGStoryMediaAttachment displayTextForMessage:message]);
            NSString *filteredText = _text;
            NSArray *renderedEntities = [TGTextMessageModernViewModel renderDatesOfMessage:message text:&filteredText results:&textCheckingResults];
            if (renderedEntities != nil)
                _customEmojiEntities = renderedEntities;
            _ogFilterCollapsed = [self og_applyFilterToMessage:message text:&filteredText results:&textCheckingResults];
            if (!_ogFilterCollapsed)
                [TGTextMessageModernViewModel og_appendFactCheckOfMessage:message text:&filteredText results:&textCheckingResults];
            _text = filteredText;
        }
        
        CTFontRef font = textFontForSize(TGGetMessageViewModelLayoutConstants()->textFontSize);
        
        _textModel = [[TGModernTextViewModel alloc] initWithText:_text font:font];
        _textModel.underlineAllLinks = _incomingAppearance ? _context.presentation.pallete.underlineAllIncomingLinks : _context.presentation.pallete.underlineAllOutgoingLinks;
        _textModel.textCheckingResults = _isGame ? nil : textCheckingResults;
        _textModel.textColor = _incomingAppearance ? _context.presentation.pallete.chatIncomingTextColor : _context.presentation.pallete.chatOutgoingTextColor;
        _textModel.linkColor = _incomingAppearance ? _context.presentation.pallete.chatIncomingLinkColor : _context.presentation.pallete.chatOutgoingLinkColor;
        if ([TGPresentation brandedIOS6Style])
        {
            OGConversationAppearance *appearance = [TGPresentation brandedIOS6ConversationAppearance];
            _textModel.shadowColor = appearance.messageShadowColor;
            _textModel.shadowOffset = appearance.messageShadowOffset;
        }
        if ([TGPresentation glossyMessagesStyle])
        {
            _textModel.shadowColor = [TGGlossyMessagesStyle balloonTextShadowColorOutgoing:!_incomingAppearance];
            _textModel.shadowOffset = CGSizeMake(0.0f, 1.0f);
        }
        if (message.isBroadcast)
            _textModel.additionalTrailingWidth += 10.0f;
        _customEmojiEntities = hasGame || _ogFilterCollapsed ? nil : TGCustomEmojiEntities(_customEmojiEntities);
        [self updateCustomEmojiAttributes];
        [_contentModel addSubmodel:_textModel];

        if ([authorPeer isKindOfClass:[TGUser class]]) {
            TGUser *author = authorPeer;
            _isBot = author.kind == TGUserKindBot || author.kind == TGUserKindSmartBot;
        }
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self name:TGRichMessageInlineImageLoadedNotification object:nil];
}

- (void)updateCustomEmojiAttributes
{
    NSMutableSet *imageKeys = [[NSMutableSet alloc] init];
    _textModel.additionalAttributes = TGCustomEmojiAdditionalAttributes(_text, _customEmojiEntities, _textModel.font, imageKeys);
    bool observing = _customEmojiImageKeys.count != 0;
    _customEmojiImageKeys = imageKeys.count != 0 ? imageKeys : nil;
    if (_customEmojiImageKeys != nil && !observing)
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(customEmojiImageLoaded:) name:TGRichMessageInlineImageLoadedNotification object:nil];
    else if (_customEmojiImageKeys == nil && observing)
        [[NSNotificationCenter defaultCenter] removeObserver:self name:TGRichMessageInlineImageLoadedNotification object:nil];
}

- (void)customEmojiImageLoaded:(NSNotification *)notification
{
    NSString *key = notification.userInfo[@"key"];
    if (key == nil || ![_customEmojiImageKeys containsObject:key])
        return;
    [_contentModel setNeedsSubmodelContentsUpdate];
    [_contentModel updateSubmodelContentsIfNeeded];
}

- (bool)og_applyFilterToMessage:(TGMessage *)message text:(NSString **)text results:(NSArray **)results
{
    if ((*text).length == 0)
        return false;
    TGOnegramFilterVerdict verdict = [TGOnegramMessageFilters verdictForMessage:message];
    if (verdict == TGOnegramFilterVerdictSpoiler)
    {
        NSMutableArray *updatedResults = [[NSMutableArray alloc] initWithArray:*results ?: @[]];
        [updatedResults addObject:[[TGTextCheckingResult alloc] initWithRange:NSMakeRange(0, (*text).length) type:TGTextCheckingResultTypeSpoiler contents:nil]];
        *results = updatedResults;
        return false;
    }
    if (verdict == TGOnegramFilterVerdictCollapse && ![[_context richMessageExpandedKeysForMessageId:_mid peerId:_peerId] containsObject:TGTextMessageModernViewModelFilterKey])
    {
        NSString *placeholder = TGLocalized(@"OnegramFilters.CollapsedMessage");
        *text = placeholder;
        *results = @[[[TGTextCheckingResult alloc] initWithRange:NSMakeRange(0, placeholder.length) type:TGTextCheckingResultTypeLink contents:TGTextMessageModernViewModelFilterLink value:nil highlightAsLink:true]];
        return true;
    }
    return false;
}

+ (NSArray *)renderDatesOfMessage:(TGMessage *)message text:(NSString **)text results:(NSArray **)results
{
    NSArray *renderedEntities = [TGFormattedDate entitiesByRenderingDatesInText:text entities:message.entities];
    if (renderedEntities != nil)
        *results = [TGMessage textCheckingResultsForText:*text highlightMentionsAndTags:true highlightCommands:true entities:renderedEntities];
    return renderedEntities;
}

+ (void)og_appendFactCheckOfMessage:(TGMessage *)message text:(NSString **)text results:(NSArray **)results
{
    if (![TGOnegramSettings boolForKey:TGOnegramSettingMessagesFactCheckInline])
        return;
    TGMessageFactCheckContentProperty *factCheck = message.contentProperties[TGMessageFactCheckContentPropertyKey];
    if (![factCheck isKindOfClass:[TGMessageFactCheckContentProperty class]] || factCheck.text.length == 0)
        return;
    NSString *header = factCheck.country.length != 0 ? [[NSString alloc] initWithFormat:TGLocalized(@"OnegramFactCheck.TitleCountry"), factCheck.country] : TGLocalized(@"OnegramFactCheck.Title");
    NSString *prefix = (*text).length == 0 ? @"" : [*text stringByAppendingString:@"\n\n"];
    NSUInteger headerStart = prefix.length;
    NSString *combined = [[NSString alloc] initWithFormat:@"%@%@\n%@", prefix, header, factCheck.text];
    NSMutableArray *updatedResults = [[NSMutableArray alloc] initWithArray:*results ?: @[]];
    [updatedResults addObject:[[TGTextCheckingResult alloc] initWithRange:NSMakeRange(headerStart, header.length) type:TGTextCheckingResultTypeBold contents:nil]];
    [updatedResults addObject:[[TGTextCheckingResult alloc] initWithRange:NSMakeRange(headerStart + header.length + 1, factCheck.text.length) type:TGTextCheckingResultTypeItalic contents:nil]];
    *text = combined;
    *results = updatedResults;
}

- (void)og_expandFilteredMessage
{
    NSMutableSet *keys = [[NSMutableSet alloc] initWithSet:[_context richMessageExpandedKeysForMessageId:_mid peerId:_peerId]];
    [keys addObject:TGTextMessageModernViewModelFilterKey];
    [_context setRichMessageExpandedKeys:keys forMessageId:_mid peerId:_peerId];
    [_context.companionHandle requestAction:@"richMessageStateChanged" options:@{@"mid": @(_mid), @"peerId": @(_peerId)}];
}

- (bool)storedSpoilersRevealed
{
    return [[_context richMessageExpandedKeysForMessageId:_mid peerId:_peerId] containsObject:TGTextMessageModernViewModelSpoilersKey];
}

- (void)revealSpoilers
{
    NSMutableSet *keys = [[NSMutableSet alloc] initWithSet:[_context richMessageExpandedKeysForMessageId:_mid peerId:_peerId]];
    [keys addObject:TGTextMessageModernViewModelSpoilersKey];
    [_context setRichMessageExpandedKeys:keys forMessageId:_mid peerId:_peerId];
    [_context.companionHandle requestAction:@"richMessageStateChanged" options:@{@"mid": @(_mid), @"peerId": @(_peerId)}];
}

- (void)refreshMetrics
{
    [_textModel setFont:textFontForSize(TGGetMessageViewModelLayoutConstants()->textFontSize)];
    if (_customEmojiEntities.count != 0)
        [self updateCustomEmojiAttributes];
}

- (void)updateSearchText:(bool)animated
{
    [self updateSearchHighlight:animated];
}

- (void)setIsUnsupported:(bool)isUnsupported
{
    if (isUnsupported)
    {
        _textModel.text = TGLocalized(@"Conversation.UnsupportedMedia");
        NSRange range = [_textModel.text rangeOfString:@"http://telegram.org/update"];
        if (range.location != NSNotFound)
        {
            _textModel.textCheckingResults = @[[NSTextCheckingResult linkCheckingResultWithRange:range URL:[NSURL URLWithString:@"http://telegram.org/update"]]];
        }
    }
}

- (void)bindViewToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage
{
    [super bindViewToContainer:container viewStorage:viewStorage];

    [self updateSearchHighlight:false];
}

- (void)unbindView:(TGModernViewStorage *)viewStorage
{
    [self clearLinkSelection];
    [self clearSearchHighlights:false];
    
    [super unbindView:viewStorage];
}

- (NSString *)linkAtPoint:(CGPoint)point {
    point.x -= _contentModel.frame.origin.x;
    point.y -= _contentModel.frame.origin.y;
    return [_textModel linkAtPoint:CGPointMake(point.x - _textModel.frame.origin.x, point.y - _textModel.frame.origin.y) regionData:NULL];
}

- (void)messageDoubleTapGesture:(TGDoubleTapGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateBegan)
    {
        [self clearLinkSelection];
        
        if (recognizer.state == UIGestureRecognizerStateRecognized)
        {
            CGPoint point = [recognizer locationInView:[_contentModel boundView]];
            bool hiddenLink = false;
            NSString *linkCandidateText = nil;
            NSString *linkCandidate = [_textModel linkAtPoint:CGPointMake(point.x - _textModel.frame.origin.x, point.y - _textModel.frame.origin.y) regionData:NULL hiddenLink:&hiddenLink linkText:&linkCandidateText];
            if ([linkCandidate isEqualToString:TGTextMessageModernViewModelFilterLink])
            {
                if (!recognizer.longTapped && !recognizer.doubleTapped)
                {
                    [self og_expandFilteredMessage];
                    return;
                }
                linkCandidate = nil;
            }
            if ([linkCandidate isEqualToString:TGReusableLabelSpoilerLink])
            {
                if (!recognizer.longTapped && !recognizer.doubleTapped)
                {
                    [self revealSpoilers];
                    return;
                }
                linkCandidate = nil;
            }
            if ([linkCandidate hasPrefix:@"http://telegra.ph/"] || [linkCandidate hasPrefix:@"https://telegra.ph/"]) {
                hiddenLink = false;
            }
            TGWebPageMediaAttachment *webPage = nil;
            bool activateWebpageContents = false;
            TGWebpageFooterModelAction webpageAction = TGWebpageFooterModelActionNone;
            bool webpageIsVideo = false;
            bool webpageIsGame = false;
            bool webpageIsInvoice = false;
            if ([_webPage.pageType isEqualToString:@"game"]) {
                webpageIsGame = true;
            } else if ([_webPage.pageType isEqualToString:@"invoice"]) {
                webpageIsInvoice = true;
            } else if (_webPage.document != nil) {
                bool isVideo = false;
                bool isAnimation = false;
                for (id attribute in _webPage.document.attributes) {
                    if ([attribute isKindOfClass:[TGDocumentAttributeVideo class]]) {
                        isVideo = true;
                    } else if ([attribute isKindOfClass:[TGDocumentAttributeAnimated class]]) {
                        isAnimation = true;
                    }
                }
                webpageIsVideo = isVideo && !isAnimation;
            }
        
            bool isCoub = [_webPage.siteName.lowercaseString isEqualToString:@"coub"];
            bool isInstagram = [_webPage.siteName.lowercaseString isEqualToString:@"instagram"];
            bool isTwitter = [_webPage.siteName.lowercaseString isEqualToString:@"twitter"];
            bool isInstantGallery = [_webPage.pageType isEqualToString:@"telegram_album"] || ((isTwitter || isInstagram) && _webPage.instantPage != nil);
            
            bool activateVideo = false;
            bool activateGame = false;
            bool activateInvoice = false;
            bool activateInstantPage = false;
            bool activateRoundMessage = false;
            
            bool isArticleLink = false;
            if (linkCandidate == nil)
            {
                if (_webPageFooterModel != nil && CGRectContainsPoint(_webPageFooterModel.frame, point))
                {
                    webpageAction = [_webPageFooterModel webpageActionAtPoint:CGPointMake(point.x - _webPageFooterModel.frame.origin.x, point.y - _webPageFooterModel.frame.origin.y)];
                    if (webpageAction != TGWebpageFooterModelActionNone)
                    {
                        if (webpageIsGame) {
                            activateGame = true;
                        } else if (webpageIsInvoice) {
                            activateInvoice = true;
                        } else if (_webPage.instantPage != nil && webpageAction != TGWebpageFooterModelActionDownload && !isInstantGallery) {
                            activateInstantPage = true;
                        } else if (_webPage.document.isRoundVideo && webpageAction != TGWebpageFooterModelActionDownload) {
                            activateRoundMessage = true;
                        } else {
                            if ([_webPage.pageType isEqualToString:@"photo"] || [_webPage.pageType isEqualToString:@"article"] || (isInstantGallery && _webPage.instantPage != nil))
                                webPage = _webPage;
                            
                            activateWebpageContents = _webPage.embedUrl.length != 0;
                            if (webpageAction == TGWebpageFooterModelActionDownload || webpageAction == TGWebpageFooterModelActionCancel) {
                            } else if (_webPageFooterModel.mediaIsAvailable) {
                                if (webpageIsVideo && !isInstantGallery) {
                                    activateVideo = true;
                                }
                            }
                            
                            if (isInstantGallery || isInstagram)
                                webpageAction = TGWebpageFooterModelActionNone;
                            else if ((webpageAction == TGWebpageFooterModelActionDownload || (webpageAction == TGWebpageFooterModelActionPlay && (_context.autoplayAnimations || isCoub))) && _webPageFooterModel.mediaIsAvailable) {
                                webpageAction = TGWebpageFooterModelActionNone;
                            }
                            linkCandidate = _webPage.url;
                        }
                        isArticleLink = true;
                    }
                    else
                    {
                        linkCandidate = [_webPageFooterModel linkAtPoint:CGPointMake(point.x - _webPageFooterModel.frame.origin.x, point.y - _webPageFooterModel.frame.origin.y) regionData:NULL];
                        isArticleLink = true;
                    }
                }
            }
            if (_webPage.instantPage != nil && !isInstantGallery && ([linkCandidate hasPrefix:@"http://telegra.ph/"] || [linkCandidate hasPrefix:@"https://telegra.ph/"] || [linkCandidate hasPrefix:@"http://t.me/iv?"] || [linkCandidate hasPrefix:@"https://t.me/iv?"]) && webpageAction != TGWebpageFooterModelActionDownload) {
                if ([_webPage.url isEqualToString:linkCandidate] || (linkCandidateText != nil && [_webPage.url isEqualToString:linkCandidateText])) {
                    activateInstantPage = true;
                }
            }
            
            if (_webPage.displayUrl != nil && isArticleLink) {
                if ([linkCandidate hasPrefix:@"hashtag://"]) {
                    NSString *hashtag = [linkCandidate substringFromIndex:@"hashtag://".length];
                    if ([_webPage.displayUrl rangeOfString:@"instagram.com"].location != NSNotFound) {
                        linkCandidate = [NSString stringWithFormat:@"https://instagram.com/explore/tags/%@", hashtag];
                    } else if ([_webPage.displayUrl rangeOfString:@"twitter.com"].location != NSNotFound) {
                        linkCandidate = [NSString stringWithFormat:@"https://twitter.com/hashtag/%@", hashtag];
                    }
                } else if ([linkCandidate hasPrefix:@"mention://"]) {
                    NSString *mention = [linkCandidate substringFromIndex:@"mention://".length];
                    if ([_webPage.displayUrl rangeOfString:@"instagram.com"].location != NSNotFound) {
                        linkCandidate = [NSString stringWithFormat:@"https://instagram.com/%@", mention];
                    } else if ([_webPage.displayUrl rangeOfString:@"twitter.com"].location != NSNotFound) {
                        linkCandidate = [NSString stringWithFormat:@"https://twitter.com/%@", mention];
                    }
                }
            }
            
            if (hiddenLink && ([linkCandidate hasPrefix:@"http://telegram.me/"] || [linkCandidate hasPrefix:@"http://t.me/"] || [linkCandidate hasPrefix:@"https://telegram.me/"] || [linkCandidate hasPrefix:@"https://t.me/"])) {
                hiddenLink = false;
            }
            
            if (recognizer.longTapped)
            {
                if (linkCandidate != nil) {
                    if (_webPage != nil) {
                        [_context.companionHandle requestAction:@"openLinkWithOptionsRequested" options:@{@"url": linkCandidate, @"webPage": _webPage, @"mid": @(_mid)}];
                    } else {
                        [_context.companionHandle requestAction:@"openLinkWithOptionsRequested" options:@{@"url": linkCandidate, @"mid": @(_mid)}];
                    }
                }
                else
                    [_context.companionHandle requestAction:@"messageSelectionRequested" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
            }
            else if (recognizer.doubleTapped) {
                [_context.companionHandle requestAction:@"messageDoubleTapped" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
            } else if (activateRoundMessage) {
                [_webPageFooterModel activateMediaPlayback];
            } else if (activateVideo) {
                [_context.companionHandle requestAction:@"openMediaRequested" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
            } else if (activateGame) {
                [_context.companionHandle requestAction:@"openLinkRequested" options:@{@"url": [NSString stringWithFormat:@"activate-app://%d", _mid]}];
            } else if (activateInvoice) {
                [_context.companionHandle requestAction:@"openMediaRequested" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
            } else if (activateInstantPage) {
                [self instantPageButtonPressed];
            } else if (webpageAction == TGWebpageFooterModelActionDownload) {
                [_context.companionHandle requestAction:@"mediaDownloadRequested" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
            } else if (webpageAction == TGWebpageFooterModelActionCancel) {
                [_context.companionHandle requestAction:@"mediaProgressCancelRequested" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
            } else if (webpageAction == TGWebpageFooterModelActionPlay) {
                [_webPageFooterModel activateWebpageContents];
            } else if (webpageAction == TGWebpageFooterModelActionOpenMedia) {
                [_context.companionHandle requestAction:@"openMediaRequested" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
            }
            else if (webpageAction == TGWebpageFooterModelActionCustom) {
                [_webPageFooterModel activateWebpageContents];
            } else if (webpageAction == TGWebpageFooterModelActionOpenURL && linkCandidate != nil) {
                [_context.companionHandle requestAction:@"openLinkRequested" options:@{@"url": linkCandidate, @"mid": @(_mid)}];
            }
            else if (activateWebpageContents)
                [_context.companionHandle requestAction:@"openEmbedRequested" options:@{@"webPage": _webPage, @"mid": @(_mid)}];
            else if (webPage != nil)
                [_context.companionHandle requestAction:@"openMediaRequested" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
            else if (linkCandidate != nil)
                [_context.companionHandle requestAction:@"openLinkRequested" options:@{@"url": linkCandidate, @"mid": @(_mid), @"hidden": @(hiddenLink)}];
            else if (_forwardedHeaderModel && CGRectContainsPoint(_forwardedHeaderModel.frame, point)) {
                if (_viaUser != nil && [_forwardedHeaderModel linkAtPoint:CGPointMake(point.x - _forwardedHeaderModel.frame.origin.x, point.y - _forwardedHeaderModel.frame.origin.y) regionData:NULL]) {
                    [_context.companionHandle requestAction:@"useContextBot" options:@{@"uid": @(_viaUser.uid), @"username": _viaUser.userName == nil ? @"" : _viaUser.userName}];
                } else {
                    if (TGPeerIdIsChannel(_forwardedPeerId)) {
                        [_context.companionHandle requestAction:@"peerAvatarTapped" options:@{@"peerId": @(_forwardedPeerId), @"messageId": @(_forwardedMessageId)}];
                    } else {
                        [_context.companionHandle requestAction:@"userAvatarTapped" options:@{@"uid": @(_forwardedPeerId)}];
                    }
                }
            }
            else if (_viaUserModel != nil && CGRectContainsPoint(_viaUserModel.frame, point)) {
                [_context.companionHandle requestAction:@"useContextBot" options:@{@"uid": @(_viaUser.uid), @"username": _viaUser.userName == nil ? @"" : _viaUser.userName}];
            }
            else if (_replyHeaderModel && CGRectContainsPoint(_replyHeaderModel.frame, point))
                [_context.companionHandle requestAction:@"navigateToMessage" options:@{@"mid": @(_replyMessageId), @"sourceMid": @(_mid)}];
        }
    }
}

- (void)instantPageButtonPressed {
    if (_webPage.instantPage != nil) {
        NSString *fragment = nil;
        NSURL *pageUrl = [[NSURL alloc] initWithString:_webPage.url];
        for (id result in _textModel.textCheckingResults) {
            if ([result isKindOfClass:[NSTextCheckingResult class]]) {
                NSTextCheckingResult *urlResult = result;
                if (urlResult.resultType == NSTextCheckingTypeLink) {
                    if (TGObjectCompare(pageUrl.scheme, urlResult.URL.scheme) && TGObjectCompare(pageUrl.host, urlResult.URL.host) && TGObjectCompare(pageUrl.path, urlResult.URL.path) && TGObjectCompare(pageUrl.query, urlResult.URL.query)) {
                        fragment = urlResult.URL.fragment;
                        break;
                    }
                }
            }
        }
        [_context.companionHandle requestAction:@"activateInstantPage" options:@{@"webpage": _webPage, @"mid": @(_mid), @"fragment": fragment == nil ? @"" : fragment}];
    }
}

- (UIScrollView *)findScrollView {
    UIView *superview = [_backgroundModel.boundView superview];
    while (superview != nil) {
        if ([superview isKindOfClass:[UIScrollView class]]) {
            return (UIScrollView *)superview;
        }
        superview = [superview superview];
    }
    return nil;
}

- (void)gestureRecognizer:(TGDoubleTapGestureRecognizer *)__unused recognizer didBeginAtPoint:(CGPoint)point
{
    if (![self findScrollView].isDecelerating) {
        [self updateLinkSelection:point];
    }
}

- (void)gestureRecognizerDidFail:(TGDoubleTapGestureRecognizer *)__unused recognizer
{
    [self clearLinkSelection];
}

- (void)clearHighlights
{
    [self clearLinkSelection];
}

- (bool)gestureRecognizerShouldHandleLongTap:(TGDoubleTapGestureRecognizer *)__unused recognizer
{
    return true;
}

- (BOOL)gestureRecognizer1:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    if ([gestureRecognizer isKindOfClass:[TGDoubleTapGestureRecognizer class]]) {
        CGPoint point = [touch locationInView:[_contentModel boundView]];
        
        if (_webPageFooterModel != nil && CGRectContainsPoint(_webPageFooterModel.frame, point))
        {
            if ([_webPageFooterModel webpageActionAtPoint:CGPointMake(point.x - _webPageFooterModel.frame.origin.x, point.y - _webPageFooterModel.frame.origin.y)] == TGWebpageFooterModelActionCustom) {
                return false;
            }
        }
    }
    return true;
}

- (int)gestureRecognizer:(TGDoubleTapGestureRecognizer *)recognizer shouldFailTap:(CGPoint)point
{
    point = [recognizer locationInView:[_contentModel boundView]];
    
    if ([_textModel linkAtPoint:CGPointMake(point.x - _textModel.frame.origin.x, point.y - _textModel.frame.origin.y) regionData:NULL] != nil ||
        (_forwardedHeaderModel && CGRectContainsPoint(_forwardedHeaderModel.frame, point)) || (_replyHeaderModel && CGRectContainsPoint(_replyHeaderModel.frame, point)) ||
        (_viaUserModel && CGRectContainsPoint(_viaUserModel.frame, point)))
        return 3;
    
    if (_webPageFooterModel != nil && CGRectContainsPoint(_webPageFooterModel.frame, point))
    {
        if ([_webPageFooterModel webpageActionAtPoint:CGPointMake(point.x - _webPageFooterModel.frame.origin.x, point.y - _webPageFooterModel.frame.origin.y)] != TGWebpageFooterModelActionNone)
        {
            return 3;
        }
        
        if ([_webPageFooterModel linkAtPoint:CGPointMake(point.x - _webPageFooterModel.frame.origin.x, point.y - _webPageFooterModel.frame.origin.y) regionData:NULL] != nil)
        {
            return 3;
        }
        
        if (_webPage.instantPage != nil) {
            return 3;
        }
    }
    
    return false;
}

- (void)clearLinkSelection
{
    for (UIView *linkView in _currentLinkSelectionViews)
    {
        [linkView removeFromSuperview];
    }
    _currentLinkSelectionViews = nil;
}

- (void)clearSearchHighlights:(bool)animated
{
    if (_currentSearchHighlightViews != nil)
    {
        if (animated)
        {
            NSArray *views = _currentSearchHighlightViews;
            [UIView animateWithDuration:0.3 animations:^
             {
                 for (UIView *view in views)
                 {
                     view.alpha = 0.0f;
                 }
             } completion:^(__unused BOOL finished)
             {
                 for (UIView *view in views)
                 {
                     [view removeFromSuperview];
                 }
             }];
        }
        else
        {
            for (UIView *view in _currentSearchHighlightViews)
            {
                [view removeFromSuperview];
            }
        }
        _currentSearchHighlightViews = nil;
    }
}

- (void)updateLinkSelection:(CGPoint)point
{
    if ([_contentModel boundView] != nil)
    {
        [self clearLinkSelection];
        
        CGPoint offset = CGPointMake(_contentModel.frame.origin.x - _backgroundModel.frame.origin.x, _contentModel.frame.origin.y - _backgroundModel.frame.origin.y);
        
        NSArray *regionData = nil;
        NSString *link = [_textModel linkAtPoint:CGPointMake(point.x - _textModel.frame.origin.x - offset.x, point.y - _textModel.frame.origin.y - offset.y) regionData:&regionData];
        
        CGPoint regionOffset = CGPointZero;
        
        if (link == NULL)
        {
            if (_webPageFooterModel != nil)
            {
                CGFloat heightOffset = _textModel.frame.origin.y;
                
                link = [_webPageFooterModel linkAtPoint:CGPointMake(point.x - _webPageFooterModel.frame.origin.x - offset.x, point.y - _webPageFooterModel.frame.origin.y - offset.y) regionData:&regionData];
                regionOffset = _webPageFooterModel.frame.origin;
                
                regionOffset.y -= heightOffset;
            }
        }
        
        if (link != nil)
        {
            CGRect topRegion = regionData.count > 0 ? [regionData[0] CGRectValue] : CGRectZero;
            CGRect middleRegion = regionData.count > 1 ? [regionData[1] CGRectValue] : CGRectZero;
            CGRect bottomRegion = regionData.count > 2 ? [regionData[2] CGRectValue] : CGRectZero;
            
            topRegion.origin = CGPointMake(topRegion.origin.x + regionOffset.x, topRegion.origin.y + regionOffset.y);
            middleRegion.origin = CGPointMake(middleRegion.origin.x + regionOffset.x, middleRegion.origin.y + regionOffset.y);
            bottomRegion.origin = CGPointMake(bottomRegion.origin.x + regionOffset.x, bottomRegion.origin.y + regionOffset.y);
            
            UIImageView *topView = nil;
            UIImageView *middleView = nil;
            UIImageView *bottomView = nil;
            
            UIImageView *topCornerLeft = nil;
            UIImageView *topCornerRight = nil;
            UIImageView *bottomCornerLeft = nil;
            UIImageView *bottomCornerRight = nil;
            
            NSMutableArray *linkHighlightedViews = [[NSMutableArray alloc] init];
            
            topView = [[UIImageView alloc] init];
            middleView = [[UIImageView alloc] init];
            bottomView = [[UIImageView alloc] init];
            
            topCornerLeft = [[UIImageView alloc] init];
            topCornerRight = [[UIImageView alloc] init];
            bottomCornerLeft = [[UIImageView alloc] init];
            bottomCornerRight = [[UIImageView alloc] init];
            
            if (topRegion.size.height != 0)
            {
                topView.hidden = false;
                topView.frame = topRegion;
                if (middleRegion.size.height == 0 && bottomRegion.size.height == 0)
                    topView.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkFull];
                else
                    topView.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkFull];
            }
            else
            {
                topView.hidden = true;
                topView.frame = CGRectZero;
            }
            
            if (middleRegion.size.height != 0)
            {
                middleView.hidden = false;
                middleView.frame = middleRegion;
                if (bottomRegion.size.height == 0)
                    middleView.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkFull];
                else
                    middleView.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkFull];
            }
            else
            {
                middleView.hidden = true;
                middleView.frame = CGRectZero;
            }
            
            if (bottomRegion.size.height != 0)
            {
                bottomView.hidden = false;
                bottomView.frame = bottomRegion;
                bottomView.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkFull];
            }
            else
            {
                bottomView.hidden = true;
                bottomView.frame = CGRectZero;
            }
            
            topCornerLeft.hidden = true;
            topCornerRight.hidden = true;
            bottomCornerLeft.hidden = true;
            bottomCornerRight.hidden = true;
            
            if (topRegion.size.height != 0 && middleRegion.size.height != 0)
            {
                if (topRegion.origin.x == middleRegion.origin.x)
                {
                    topCornerLeft.hidden = false;
                    topCornerLeft.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkCornerLR];
                    topCornerLeft.frame = CGRectMake(topRegion.origin.x, topRegion.origin.y + topRegion.size.height - 3.5f, 4, 7);
                }
                else if (topRegion.origin.x < middleRegion.origin.x + middleRegion.size.width - 3.5f)
                {
                    topCornerLeft.hidden = false;
                    topCornerLeft.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkCornerBT];
                    topCornerLeft.frame = CGRectMake(topRegion.origin.x - 3.5f, topRegion.origin.y + topRegion.size.height - 4, 7, 4);
                }
                
                if (topRegion.origin.x + topRegion.size.width == middleRegion.origin.x + middleRegion.size.width)
                {
                    topCornerRight.hidden = false;
                    topCornerRight.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkCornerRL];
                    topCornerRight.frame = CGRectMake(topRegion.origin.x + topRegion.size.width - 4, topRegion.origin.y + topRegion.size.height - 3.5f, 4, 7);
                }
                else if (topRegion.origin.x + topRegion.size.width < middleRegion.origin.x + middleRegion.size.width - 3.5f)
                {
                    topCornerRight.hidden = false;
                    topCornerRight.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkCornerBT];
                    topCornerRight.frame = CGRectMake(topRegion.origin.x + topRegion.size.width - 3.5f, topRegion.origin.y + topRegion.size.height - 4, 7, 4);
                }
                else if (bottomRegion.size.height == 0 && topRegion.origin.x < middleRegion.origin.x + middleRegion.size.width - 3.5f && topRegion.origin.x + topRegion.size.width > middleRegion.origin.x + middleRegion.size.width + 3.5f)
                {
                    topCornerRight.hidden = false;
                    topCornerRight.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkCornerTB];
                    topCornerRight.frame = CGRectMake(middleRegion.origin.x + middleRegion.size.width - 3.5f, middleRegion.origin.y, 7, 4);
                }
            }
            
            if (middleRegion.size.height != 0 && bottomRegion.size.height != 0)
            {
                if (middleRegion.origin.x == bottomRegion.origin.x)
                {
                    bottomCornerLeft.hidden = false;
                    bottomCornerLeft.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkCornerLR];
                    bottomCornerLeft.frame = CGRectMake(middleRegion.origin.x, middleRegion.origin.y + middleRegion.size.height - 3.5f, 4, 7);
                }
                
                if (bottomRegion.origin.x + bottomRegion.size.width < middleRegion.origin.x + middleRegion.size.width - 3.5f)
                {
                    bottomCornerRight.hidden = false;
                    bottomCornerRight.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkCornerTB];
                    bottomCornerRight.frame = CGRectMake(bottomRegion.origin.x + bottomRegion.size.width - 3.5f, bottomRegion.origin.y, 7, 4);
                }
            }
            
            if (!topView.hidden)
                [linkHighlightedViews addObject:topView];
            if (!middleView.hidden)
                [linkHighlightedViews addObject:middleView];
            if (!bottomView.hidden)
                [linkHighlightedViews addObject:bottomView];
            
            if (!topCornerLeft.hidden)
                [linkHighlightedViews addObject:topCornerLeft];
            if (!topCornerRight.hidden)
                [linkHighlightedViews addObject:topCornerRight];
            if (!bottomCornerLeft.hidden)
                [linkHighlightedViews addObject:bottomCornerLeft];
            if (!bottomCornerRight.hidden)
                [linkHighlightedViews addObject:bottomCornerRight];
            
            for (UIView *partView in linkHighlightedViews)
            {
                partView.frame = CGRectOffset(partView.frame, _textModel.frame.origin.x, _textModel.frame.origin.y + 1);
                [[_contentModel boundView] addSubview:partView];
            }
            
            _currentLinkSelectionViews = linkHighlightedViews;
        }
    }
}

- (void)updateSearchHighlight:(bool)animated
{
    if ([_contentModel boundView] != nil)
    {
        [self clearSearchHighlights:animated];
        
        if (_context.searchText != nil && _context.searchText.length != 0)
        {
            if (_context.searchAuthorId != 0) {
                if (_authorPeerId != _context.searchAuthorId) {
                    return;
                }
            }
            
            UIImage *highlightImage = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkFull];
            
            NSMutableArray *currentSearchHighlightViews = [[NSMutableArray alloc] init];
            
            [_textModel enumerateSearchRegionsForString:_context.searchText withBlock:^(CGRect region)
             {
                 CGPoint regionOffset = CGPointZero;
                 
                 region.size.width = MAX(8.0f, region.size.width - 1.0f);
                 
                 CGRect topRegion = region;
                 CGRect middleRegion = CGRectZero;
                 CGRect bottomRegion = CGRectZero;
                 
                 topRegion.origin = CGPointMake(topRegion.origin.x + regionOffset.x, topRegion.origin.y + regionOffset.y);
                 middleRegion.origin = CGPointMake(middleRegion.origin.x + regionOffset.x, middleRegion.origin.y + regionOffset.y);
                 bottomRegion.origin = CGPointMake(bottomRegion.origin.x + regionOffset.x, bottomRegion.origin.y + regionOffset.y);
                 
                 UIImageView *topView = nil;
                 UIImageView *middleView = nil;
                 UIImageView *bottomView = nil;
                 
                 UIImageView *topCornerLeft = nil;
                 UIImageView *topCornerRight = nil;
                 UIImageView *bottomCornerLeft = nil;
                 UIImageView *bottomCornerRight = nil;
                 
                 NSMutableArray *linkHighlightedViews = [[NSMutableArray alloc] init];
                 
                 topView = [[UIImageView alloc] init];
                 middleView = [[UIImageView alloc] init];
                 bottomView = [[UIImageView alloc] init];
                 
                 topCornerLeft = [[UIImageView alloc] init];
                 topCornerRight = [[UIImageView alloc] init];
                 bottomCornerLeft = [[UIImageView alloc] init];
                 bottomCornerRight = [[UIImageView alloc] init];
                 
                 if (topRegion.size.height != 0)
                 {
                     topView.hidden = false;
                     topView.frame = topRegion;
                     if (middleRegion.size.height == 0 && bottomRegion.size.height == 0)
                         topView.image = highlightImage;
                     else
                         topView.image = highlightImage;
                 }
                 else
                 {
                     topView.hidden = true;
                     topView.frame = CGRectZero;
                 }
                 
                 if (middleRegion.size.height != 0)
                 {
                     middleView.hidden = false;
                     middleView.frame = middleRegion;
                     if (bottomRegion.size.height == 0)
                         middleView.image = highlightImage;
                     else
                         middleView.image = highlightImage;
                 }
                 else
                 {
                     middleView.hidden = true;
                     middleView.frame = CGRectZero;
                 }
                 
                 if (bottomRegion.size.height != 0)
                 {
                     bottomView.hidden = false;
                     bottomView.frame = bottomRegion;
                     bottomView.image = highlightImage;
                 }
                 else
                 {
                     bottomView.hidden = true;
                     bottomView.frame = CGRectZero;
                 }
                 
                 topCornerLeft.hidden = true;
                 topCornerRight.hidden = true;
                 bottomCornerLeft.hidden = true;
                 bottomCornerRight.hidden = true;
                 
                 if (topRegion.size.height != 0 && middleRegion.size.height != 0)
                 {
                     if (topRegion.origin.x == middleRegion.origin.x)
                     {
                         topCornerLeft.hidden = false;
                         topCornerLeft.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkCornerLR];
                         topCornerLeft.frame = CGRectMake(topRegion.origin.x, topRegion.origin.y + topRegion.size.height - 3.5f, 4, 7);
                     }
                     else if (topRegion.origin.x < middleRegion.origin.x + middleRegion.size.width - 3.5f)
                     {
                         topCornerLeft.hidden = false;
                         topCornerLeft.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkCornerBT];
                         topCornerLeft.frame = CGRectMake(topRegion.origin.x - 3.5f, topRegion.origin.y + topRegion.size.height - 4, 7, 4);
                     }
                     
                     if (topRegion.origin.x + topRegion.size.width == middleRegion.origin.x + middleRegion.size.width)
                     {
                         topCornerRight.hidden = false;
                         topCornerRight.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkCornerRL];
                         topCornerRight.frame = CGRectMake(topRegion.origin.x + topRegion.size.width - 4, topRegion.origin.y + topRegion.size.height - 3.5f, 4, 7);
                     }
                     else if (topRegion.origin.x + topRegion.size.width < middleRegion.origin.x + middleRegion.size.width - 3.5f)
                     {
                         topCornerRight.hidden = false;
                         topCornerRight.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkCornerBT];
                         topCornerRight.frame = CGRectMake(topRegion.origin.x + topRegion.size.width - 3.5f, topRegion.origin.y + topRegion.size.height - 4, 7, 4);
                     }
                     else if (bottomRegion.size.height == 0 && topRegion.origin.x < middleRegion.origin.x + middleRegion.size.width - 3.5f && topRegion.origin.x + topRegion.size.width > middleRegion.origin.x + middleRegion.size.width + 3.5f)
                     {
                         topCornerRight.hidden = false;
                         topCornerRight.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkCornerTB];
                         topCornerRight.frame = CGRectMake(middleRegion.origin.x + middleRegion.size.width - 3.5f, middleRegion.origin.y, 7, 4);
                     }
                 }
                 
                 if (middleRegion.size.height != 0 && bottomRegion.size.height != 0)
                 {
                     if (middleRegion.origin.x == bottomRegion.origin.x)
                     {
                         bottomCornerLeft.hidden = false;
                         bottomCornerLeft.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkCornerLR];
                         bottomCornerLeft.frame = CGRectMake(middleRegion.origin.x, middleRegion.origin.y + middleRegion.size.height - 3.5f, 4, 7);
                     }
                     
                     if (bottomRegion.origin.x + bottomRegion.size.width < middleRegion.origin.x + middleRegion.size.width - 3.5f)
                     {
                         bottomCornerRight.hidden = false;
                         bottomCornerRight.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkCornerTB];
                         bottomCornerRight.frame = CGRectMake(bottomRegion.origin.x + bottomRegion.size.width - 3.5f, bottomRegion.origin.y, 7, 4);
                     }
                 }
                 
                 if (!topView.hidden)
                     [linkHighlightedViews addObject:topView];
                 if (!middleView.hidden)
                     [linkHighlightedViews addObject:middleView];
                 if (!bottomView.hidden)
                     [linkHighlightedViews addObject:bottomView];
                 
                 if (!topCornerLeft.hidden)
                     [linkHighlightedViews addObject:topCornerLeft];
                 if (!topCornerRight.hidden)
                     [linkHighlightedViews addObject:topCornerRight];
                 if (!bottomCornerLeft.hidden)
                     [linkHighlightedViews addObject:bottomCornerLeft];
                 if (!bottomCornerRight.hidden)
                     [linkHighlightedViews addObject:bottomCornerRight];
                 
                 for (UIView *partView in linkHighlightedViews)
                 {
                     
                     partView.frame = CGRectOffset(partView.frame, _textModel.frame.origin.x, _textModel.frame.origin.y + 1);
                     partView.layer.zPosition = -1.0f;
                     [[_contentModel boundView] addSubview:partView];
                 }
                 
                 [currentSearchHighlightViews addObjectsFromArray:linkHighlightedViews];
             }];
            
            _currentSearchHighlightViews = currentSearchHighlightViews;
        }
    }
}

- (void)layoutContentForHeaderHeight:(CGFloat)headerHeight containerSize:(CGSize)containerSize
{
    CGRect textFrame = _textModel.frame;
    
    textFrame.origin = CGPointMake(1, headerHeight + TGGetMessageViewModelLayoutConstants()->textBubbleTextOffsetTop);
    if ([TGPresentation messagesStyle])
        textFrame.origin.y += [TGMessagesStyle textTopOffsetForFont:_textModel.font outgoing:!_incomingAppearance] - 6.0f;
    else if ([TGPresentation classicTelegramStyle])
        textFrame.origin.y += TGClassicTextLineHeight(_textModel.font) - TGReusableLabelFirstBaselineOffset(_textModel.font);
    if (_emojiOnly) {
        textFrame.origin.y -= 11.0f;
        if (_centerText) {
            textFrame.origin.x = CGFloor((containerSize.width - textFrame.size.width) / 2.0f);
        }
    }
    _textModel.frame = textFrame;

    if ([_contentModel needsSubmodelContentsUpdate])
        [self updateSearchHighlight:false];
}

- (CGSize)contentSizeForContainerSize:(CGSize)containerSize needsContentsUpdate:(bool *)needsContentsUpdate infoWidth:(CGFloat)infoWidth
{
    bool messagesStyle = [TGPresentation messagesStyle];
    if (messagesStyle)
        _textModel.additionalLineSpacing = [TGMessagesStyle textAdditionalLineSpacingForFont:_textModel.font];
    else if ([TGPresentation classicTelegramStyle])
        _textModel.additionalLineSpacing = CGFloor(TGClassicTextLineHeight(_textModel.font) * 1.2f) - TGReusableLabelFirstBaselineOffset(_textModel.font) * 1.12f + 0.01f;
    
    int layoutFlags = TGReusableLabelLayoutMultiline | TGReusableLabelLayoutHighlightLinks;
    
    if (_context.commandsEnabled || _isBot)
        layoutFlags |= TGReusableLabelLayoutHighlightCommands;
    if (!_spoilersRevealed)
        layoutFlags |= TGReusableLabelLayoutCoverSpoilers;
    
    CGFloat effectiveInfoWidth = [TGPresentation brandedIOS6Style] ? 0.0f : infoWidth;
    if (_emojiOnly) {
        effectiveInfoWidth = 0.0f;
    }
    bool updateContents = [_textModel layoutNeedsUpdatingForContainerSize:containerSize additionalTrailingWidth:effectiveInfoWidth layoutFlags:layoutFlags];
    _textModel.layoutFlags = layoutFlags;
    _textModel.additionalTrailingWidth = effectiveInfoWidth;
    if (updateContents)
        [_textModel layoutForContainerSize:containerSize];

    if (needsContentsUpdate != NULL && updateContents)
        *needsContentsUpdate = updateContents;
    
    CGSize size = _textModel.frame.size;
    size.height += [self timeRowSpacingForTextModel:_textModel];
    if (messagesStyle && size.height > FLT_EPSILON)
        size.height = [TGMessagesStyle textBottomForLayoutHeight:size.height font:_textModel.font outgoing:!_incomingAppearance];
    if (_emojiOnly) {
        size.height += 9.0f - 11.0f;
        if (size.width < infoWidth - 5.0f) {
            _centerText = true;
            size.width = infoWidth - 5.0f;
        }
    }
    
    size.width = MAX(size.width, infoWidth - (([TGPresentation brandedIOS6Style] || [self usesInlineMessageLayout]) ? 5.0f : 0.0f));
    if ([TGPresentation brandedIOS6Style] && ![self reactionsShareTimeRow] && !_isGame && !_isInvoice && !(_text.length == 0 && _webPage != nil))
        size.height += [TGPresentation brandedIOS6ConversationAppearance].bubbleTimeRowHeight;
    
    if (_isGame || _isInvoice || (_text.length == 0 && _webPage != nil)) {
        size.height = 0.0f;
    }
    
    return size;
}

- (void)updateMessage:(TGMessage *)message viewStorage:(TGModernViewStorage *)viewStorage sizeUpdated:(bool *)sizeUpdated {
    NSUInteger previousEntitiesCount = _textModel.textCheckingResults.count;
    
    [super updateMessage:message viewStorage:viewStorage sizeUpdated:sizeUpdated];
    
    bool hasGame = false;
    bool hasInvoice = false;
    NSArray *updatedTextCheckingResults = message.textCheckingResults;
    NSString *updatedText = TGOnegramDisplayText([TGStoryMediaAttachment displayTextForMessage:message]);

    for (id attachment in message.mediaAttachments) {
        if ([attachment isKindOfClass:[TGGameMediaAttachment class]]) {
            updatedText = @"";
            updatedTextCheckingResults = nil;
            hasGame = true;
            break;
        } else if ([attachment isKindOfClass:[TGInvoiceMediaAttachment class]]) {
            hasInvoice = true;
        }
    }
    
    NSArray *renderedEntities = hasGame ? nil : [TGTextMessageModernViewModel renderDatesOfMessage:message text:&updatedText results:&updatedTextCheckingResults];
    bool filterCollapsed = hasGame ? false : [self og_applyFilterToMessage:message text:&updatedText results:&updatedTextCheckingResults];
    if (!hasGame && !filterCollapsed)
        [TGTextMessageModernViewModel og_appendFactCheckOfMessage:message text:&updatedText results:&updatedTextCheckingResults];
    if (filterCollapsed != _ogFilterCollapsed) {
        _ogFilterCollapsed = filterCollapsed;
        _customEmojiEntities = nil;
    }

    bool spoilersRevealed = [self storedSpoilersRevealed];
    if (spoilersRevealed != _spoilersRevealed) {
        _spoilersRevealed = spoilersRevealed;
        [_contentModel setNeedsSubmodelContentsUpdate];
        *sizeUpdated = true;
    }
    
    bool forceUpdateText = false;
    if (previousEntitiesCount != updatedTextCheckingResults.count || ![_textModel hasContentEqualToTextCheckingResults:updatedTextCheckingResults]) {
        forceUpdateText = true;
    }
    
    NSArray *updatedCustomEmojiEntities = hasGame || _ogFilterCollapsed ? nil : TGCustomEmojiEntities(renderedEntities ?: message.entities);
    bool customEmojiChanged = !(updatedCustomEmojiEntities == _customEmojiEntities || [updatedCustomEmojiEntities isEqualToArray:_customEmojiEntities]);
    if (customEmojiChanged) {
        _customEmojiEntities = updatedCustomEmojiEntities;
        forceUpdateText = true;
    }
    
    if (!TGStringCompare(updatedText, _text) || forceUpdateText || _isGame != hasGame || _isInvoice != hasInvoice) {
        _text = updatedText;
        _isGame = hasGame;
        _isInvoice = hasInvoice;
        _textModel.text = @"";
        _textModel.text = _text;
        _textModel.textCheckingResults = updatedTextCheckingResults;
        [self updateCustomEmojiAttributes];
        [_contentModel setNeedsSubmodelContentsUpdate];
        *sizeUpdated = true;

    }
}

- (bool)isPreviewableAtPoint:(CGPoint)point {
    point = CGPointMake(point.x - _contentModel.frame.origin.x, point.y - _contentModel.frame.origin.y);
    if (_webPageFooterModel != nil && CGRectContainsPoint(_webPageFooterModel.frame, point))
        return [_webPageFooterModel isPreviewableAtPoint:point];
    
    return false;
}

@end
