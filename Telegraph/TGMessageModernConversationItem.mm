#import "TGDocumentMediaAttachment+Telegraph.h"
#import "TGTelegraph.h"
#import "TGMessageModernConversationItem.h"
#import "TGReplyHeaderModel.h"
#import "../OnegramRuntime/OGPluginAvailability.h"
#if OG_PLUGINS_AVAILABLE
#import "../OnegramPlugins/OGPluginUI.h"
#endif

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "TGDatabase.h"
#import "TGTelegramNetworking.h"

#import "TGMessageViewModel.h"
#import "TGPhotoMessageViewModel.h"
#import "TGVideoMessageViewModel.h"
#import "TGLocationMessageViewModel.h"
#import "TGLiveLocationMessageViewModel.h"
#import "TGContactMessageViewModel.h"
#import "TGDocumentMessageViewModel.h"
#import "TGNotificationMessageViewModel.h"
#import "TGAudioMessageViewModel.h"
#import "TGAnimatedImageMessageViewModel.h"
#import "TGStickerMessageViewModel.h"
#import "TGAnimatedEmojiStore.h"
#import "TGAnimatedStickerView.h"
#import "TGOnegramSettings.h"
#import "../OnegramPlatform/OGPlatformMedia.h"
#import "TGMusicAudioMessageModel.h"
#import "TGCallMessageViewModel.h"
#import "TGRoundMessageViewModel.h"
#import "TGHoleMessageViewModel.h"

#import "TGPreparedLocalDocumentMessage.h"

#import "TGTextMessageModernViewModel.h"

#import "TGModernCollectionCell.h"

#import "TGInterfaceAssets.h"

#import <map>
#import <CommonCrypto/CommonDigest.h>

#import "TGModernViewContext.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGAnimationUtils.h"

#import "TGPresentation.h"
#import "TGMessagesStyle.h"
#import "TGRichMessageMediaAttachment.h"
#import "TGPollMediaAttachment.h"
#import "TGDiceMediaAttachment.h"
#import "TGDiceMessageViewModel.h"
#import "TGPollMessageViewModel.h"
#import "TGRichMessageModernViewModel.h"
#import "../OnegramRuntime/OGRemoteClock.h"

#import "../OnegramPlatform/OGPlatformDispatch.h"
#import "TGCopyProtectionRequestViewModel.h"
#import "TGSuggestedPhotoViewModel.h"
#import "TGStoryMediaAttachment.h"
#import "TGStoryMentionViewModel.h"
#import <mach/mach.h>
#import <pthread.h>

typedef struct
{
    CFAbsoluteTime wallTime;
    double threadTime;
    int64_t faults;
    int64_t pageins;
    int64_t contextSwitches;
} TGMessageModernConversationItemSample;

static TGMessageModernConversationItemSample TGMessageModernConversationItemTakeSample(void)
{
    TGMessageModernConversationItemSample sample;
    sample.wallTime = CFAbsoluteTimeGetCurrent();
    sample.threadTime = 0.0;
    thread_basic_info_data_t basicInfo;
    mach_msg_type_number_t count = THREAD_BASIC_INFO_COUNT;
    if (thread_info(pthread_mach_thread_np(pthread_self()), THREAD_BASIC_INFO, (thread_info_t)&basicInfo, &count) == KERN_SUCCESS)
        sample.threadTime = (double)basicInfo.user_time.seconds + (double)basicInfo.user_time.microseconds / 1000000.0 + (double)basicInfo.system_time.seconds + (double)basicInfo.system_time.microseconds / 1000000.0;
    sample.faults = 0;
    sample.pageins = 0;
    sample.contextSwitches = 0;
    task_events_info_data_t eventsInfo;
    count = TASK_EVENTS_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_EVENTS_INFO, (task_info_t)&eventsInfo, &count) == KERN_SUCCESS)
    {
        sample.faults = eventsInfo.faults;
        sample.pageins = eventsInfo.pageins;
        sample.contextSwitches = eventsInfo.csw;
    }
    return sample;
}

static void TGMessageModernConversationItemReportModel(TGModernViewModel *viewModel, TGMessage *message, TGMessageModernConversationItemSample start, TGMessageModernConversationItemSample created, TGMessageModernConversationItemSample laidOut, TGMessageModernConversationItemSample finished)
{
    if (finished.wallTime - start.wallTime < 0.04)
        return;
    OGPlatformDiagnosticLog(@"MODELSLOW %@ mid=%d thread=%s media=%d text=%d create=%.0f/%.0f layout=%.0f/%.0f availability=%.0f/%.0f faults=%d pageins=%d csw=%d", viewModel == nil ? @"?" : NSStringFromClass([viewModel class]), message.mid, pthread_main_np() != 0 ? "main" : "background", (int)message.mediaAttachments.count, (int)message.text.length, (created.wallTime - start.wallTime) * 1000.0, (created.threadTime - start.threadTime) * 1000.0, (laidOut.wallTime - created.wallTime) * 1000.0, (laidOut.threadTime - created.threadTime) * 1000.0, (finished.wallTime - laidOut.wallTime) * 1000.0, (finished.threadTime - laidOut.threadTime) * 1000.0, (int)(finished.faults - start.faults), (int)(finished.pageins - start.pageins), (int)(finished.contextSwitches - start.contextSwitches));
}

typedef enum {
    TGCachedMessageTypeUnknown = 0,
    TGCachedMessageTypeText = 1,
    TGCachedMessageTypeImage = 2,
    TGCachedMessageTypeNotification = 3
} TGCachedMessageType;

int64_t TGMessageModernConversationItemLocalUserId = 0;

static TGVideoMediaAttachment *TGMessageItemRoundVideoFromDocument(TGDocumentMediaAttachment *document)
{
    TGVideoMediaAttachment *roundVideo = [document videoAttachmentFromVideoAttribute];
    roundVideo.roundMessage = true;
    roundVideo.localVideoId = document.localDocumentId;
    roundVideo.originInfo = document.originInfo;
    roundVideo.caption = document.caption;
    return roundVideo;
}

static bool OGCompatDocumentIsAnimation(TGDocumentMediaAttachment *document, bool flaggedAnimated)
{
    if (flaggedAnimated || [document.mimeType isEqualToString:@"image/gif"])
        return true;

    NSString *fileName = [[document safeFileName] lowercaseString];
    return [fileName.pathExtension isEqualToString:@"gif"] || ([document.mimeType isEqualToString:@"video/mp4"] && [fileName isEqualToString:@"animation.mp4"]);
}

static UIColor *coloredNameForUser(TGUser *user, bool dark)
{
    int colorIndex = user.nameColorId >= 0 && user.nameColorId < 7 ? user.nameColorId : [[TGInterfaceAssets instance] userColorIndexForId:user.uid];
    return [[TGInterfaceAssets instance] userColorForIndex:colorIndex dark:dark];
}

static UIColor *coloredNameForConversation(TGConversation *conversation, bool dark)
{
    int colorIndex = conversation.nameColorId >= 0 && conversation.nameColorId < 7 ? conversation.nameColorId : [[TGInterfaceAssets instance] groupColorIndex:conversation.conversationId];
    return [[TGInterfaceAssets instance] userColorForIndex:colorIndex dark:dark];
}

@interface TGMessageModernConversationItem () <TGModernCollectionRelativeBoundsObserver, TGModernCollectionPointInsideSolver>
{
    TGMessageViewModel *_viewModel;
    TGModernViewContext *_context;
    
    TGCachedMessageType _cachedMessageType;
    bool _layoutIsInvalid;
    
    TGUser *_syntheticAuthor;
    
    TGMessageGroupedLayout *_groupedLayout;
    NSUInteger _groupedLayoutRevision;
    CGFloat _groupedMediaOffsetX;
    CGFloat _groupedMediaOffsetY;
    
    bool _isExpiredLiveLocation;
}

@end

@implementation TGMessageModernConversationItem

- (instancetype)initWithMessage:(TGMessage *)message context:(TGModernViewContext *)context
{
    self = [super init];
    if (self != nil)
    {
        _message = message;
        _context = context;
        _byAdmin = [context isByAdmin:message];
        
        [self _updateLiveLocationExpiration];
        
        _mediaAvailabilityStatus = true;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)__unused zone
{
    TGMessageModernConversationItem *copyItem = [[TGMessageModernConversationItem alloc] initWithMessage:_message context:_context];
    copyItem->_viewModel = _viewModel;
    copyItem->_author = _author;
    copyItem->_additionalUsers = _additionalUsers;
    copyItem->_additionalConversations = _additionalConversations;
    copyItem->_additionalDate = _additionalDate;
    copyItem->_collapseFlags = _collapseFlags;
    copyItem->_cachedMessageType = _cachedMessageType;
    copyItem->_mediaAvailabilityStatus = _mediaAvailabilityStatus;
    copyItem->_automaticMediaDownloadChecked = _automaticMediaDownloadChecked;
    copyItem->_groupedMediaOffsetX = _groupedMediaOffsetX;
    copyItem->_groupedMediaOffsetY = _groupedMediaOffsetY;
    
    [copyItem _updateLiveLocationExpiration];
    
    return copyItem;
}

- (id)deepCopy
{
    TGMessageModernConversationItem *copyItem = [[TGMessageModernConversationItem alloc] initWithMessage:[_message copy] context:_context];
    copyItem->_viewModel = _viewModel;
    copyItem->_author = _author;
    copyItem->_additionalUsers = _additionalUsers;
    copyItem->_additionalConversations = _additionalConversations;
    copyItem->_additionalDate = _additionalDate;
    copyItem->_collapseFlags = _collapseFlags;
    copyItem->_cachedMessageType = _cachedMessageType;
    copyItem->_mediaAvailabilityStatus = _mediaAvailabilityStatus;
    copyItem->_automaticMediaDownloadChecked = _automaticMediaDownloadChecked;
    copyItem->_groupedMediaOffsetX = _groupedMediaOffsetX;
    copyItem->_groupedMediaOffsetY = _groupedMediaOffsetY;
    
    [copyItem _updateLiveLocationExpiration];
    
    return copyItem;
}

- (Class)cellClass
{
    return [TGModernCollectionCell class];
}

- (void)bindCell:(TGModernCollectionCell *)cell viewStorage:(TGModernViewStorage *)viewStorage
{
    [super bindCell:cell viewStorage:viewStorage];
    
    if (cell != nil)
    {
        cell->_needsRelativeBoundsUpdateNotifications = _viewModel.needsRelativeBoundsUpdates;
        cell->_relativeBoundsUpdatePending = cell->_needsRelativeBoundsUpdateNotifications;
    }
    
    cell.clipsToBounds = !(_positionFlags & TGMessageGroupPositionBottom && _positionFlags & TGMessageGroupPositionRight);
    
    [_viewModel bindViewToContainer:[cell contentViewForBinding] viewStorage:viewStorage];
}

- (void)unbindCell:(TGModernViewStorage *)viewStorage
{
    [_viewModel unbindView:viewStorage];
    
    [super unbindCell:viewStorage];
}

- (void)moveToCell:(TGModernCollectionCell *)cell
{
    [super moveToCell:cell];
    
    if ([self boundCell] == cell)
    {
        [_viewModel moveViewToContainer:[cell contentViewForBinding]];
        
        if (cell != nil)
        {
            cell->_needsRelativeBoundsUpdateNotifications = _viewModel.needsRelativeBoundsUpdates;
            cell->_relativeBoundsUpdatePending = cell->_needsRelativeBoundsUpdateNotifications;
        }
        
        cell.clipsToBounds = !(_positionFlags & TGMessageGroupPositionBottom && _positionFlags & TGMessageGroupPositionRight);
    }
}

- (void)temporaryMoveToView:(UIView *)view
{
    [_viewModel moveViewToContainer:view];
    
    [super temporaryMoveToView:view];
}

- (void)drawInContext:(CGContextRef)context
{
    [_viewModel drawInContext:context];
}

- (void)relativeBoundsUpdated:(TGModernCollectionCell *)cell bounds:(CGRect)bounds
{
    if (cell == [self boundCell])
    {
        if ([_viewModel needsRelativeBoundsUpdates])
            [_viewModel relativeBoundsUpdated:bounds];
    }
}

- (void)updateAssets
{
    [_viewModel updateAssets];
}

- (void)refreshMetrics
{
    _layoutIsInvalid = true;
    
    [_viewModel refreshMetrics];
}

- (void)updateSearchText:(bool)animated
{
    [_viewModel updateSearchText:animated];
}

- (bool)viewModelMatchesInteractiveContentOfMessage:(TGMessage *)message
{
    bool hasDice = [TGDiceMediaAttachment attachmentInMessage:message] != nil;
    bool hasPoll = !hasDice && [TGPollMediaAttachment pollInMediaAttachments:message.mediaAttachments] != nil;
    return hasDice == [_viewModel isKindOfClass:[TGDiceMessageViewModel class]] && hasPoll == [_viewModel isKindOfClass:[TGPollMessageViewModel class]];
}

- (void)updateMessage:(TGMessage *)message fromMessage:(TGMessage *)__unused fromMessage viewStorage:(TGModernViewStorage *)viewStorage sizeUpdated:(bool *)sizeUpdated containerSize:(CGSize)containerSize
{
    [_groupedLayout updateDocumentMessage:message];
    TGModernCollectionCell *rebindCell = nil;
    
    if (message.mid != fromMessage.mid && _groupedLayout != nil)
    {
        TGMessageGroupedLayout *updatedLayout = [_groupedLayout groupedLayoutAfterMessageUpdate:message previousMessage:fromMessage];
        [self updateGroupedLayout:updatedLayout];
    }
#if OG_PLUGINS_AVAILABLE
    if (!TGPluginMessageIsProtected(message) && _viewModel != nil && ([_viewModel isKindOfClass:[TGPluginServiceMessageViewModel class]] ||
        OGPluginUIServiceMessageCandidate(message.text.length != 0 ? message.text : message.caption)) &&
        (message.mid != fromMessage.mid || !TGStringCompare(message.text, fromMessage.text) || !TGStringCompare(message.caption, fromMessage.caption)))
    {
        if ([self boundCell] != nil)
        {
            rebindCell = [self boundCell];
            [self unbindCell:viewStorage];
        }
        _viewModel = nil;
    }
#endif
    
    if (_viewModel != nil && !TGPeerIdIsSecretChat(_message.cid) && _message.messageLifetime > 0) {
        bool replaceModel = false;
        if ([_viewModel isKindOfClass:[TGImageMessageViewModel class]]) {
            for (id media in _message.mediaAttachments) {
                if ([media isKindOfClass:[TGImageMediaAttachment class]]) {
                    TGImageMediaAttachment *imageMedia = media;
                    if (imageMedia.imageId == 0 && imageMedia.localImageId == 0) {
                        replaceModel = true;
                        break;
                    }
                } else if ([media isKindOfClass:[TGVideoMediaAttachment class]]) {
                    TGVideoMediaAttachment *videoMedia = media;
                    if (videoMedia.videoId == 0 && videoMedia.localVideoId == 0) {
                        replaceModel = true;
                        break;
                    }
                } if ([media isKindOfClass:[TGDocumentMediaAttachment class]]) {
                    TGDocumentMediaAttachment *documentMedia = media;
                    if (documentMedia.documentId == 0 && documentMedia.localDocumentId == 0) {
                        replaceModel = true;
                        break;
                    }
                }
            }
        }
        
        if (replaceModel) {
            if ([self boundCell] != nil) {
                if ([_viewModel isKindOfClass:[TGImageMessageViewModel class]]) {
                    TGImageMessageViewModel *containerModel = _viewModel.submodels.firstObject;
                    if (containerModel != nil && containerModel.boundView != nil) {
                        UIView *copyView = [containerModel.boundView snapshotViewAfterScreenUpdates:false];
                        if (copyView != nil) {
                            copyView.frame = containerModel.boundView.frame;
                            [containerModel.boundView.superview insertSubview:copyView aboveSubview:containerModel.boundView];
                            
                            [UIView animateWithDuration:0.2 animations:^{
                                copyView.alpha = 0.0f;
                                copyView.transform = CGAffineTransformMakeScale(0.1f, 0.1f);
                            } completion:^(__unused BOOL finished) {
                                [copyView removeFromSuperview];
                            }];
                        }
                    }
                }
                rebindCell = [self boundCell];
                [self unbindCell:viewStorage];
            }
            _viewModel = nil;
        }
    }
    
    if (_viewModel != nil && ![self viewModelMatchesInteractiveContentOfMessage:message]) {
        if ([self boundCell] != nil) {
            rebindCell = [self boundCell];
            [self unbindCell:viewStorage];
        }
        _viewModel = nil;
    }
    
    TGStoryMediaAttachment *previousStory = [TGStoryMediaAttachment storyInMediaAttachments:_message.mediaAttachments];
    TGStoryMediaAttachment *updatedStory = [TGStoryMediaAttachment storyInMediaAttachments:message.mediaAttachments];
    if (_viewModel != nil && previousStory != updatedStory && ![updatedStory isEqual:previousStory]) {
        if ([self boundCell] != nil) {
            rebindCell = [self boundCell];
            [self unbindCell:viewStorage];
        }
        _viewModel = nil;
    }
    
    _message = message;
    
    if (_viewModel == nil) {
        _viewModel = [self createMessageViewModel:_message containerSize:containerSize];

        bool discussionLayoutChanged = [self _ios6ApplyDiscussionFooterToModel:_viewModel];
        if (discussionLayoutChanged)
        {
            _layoutIsInvalid = false;
            [_viewModel layoutForContainerSize:containerSize];
        }

        if (sizeUpdated) {
           *sizeUpdated = true;
        }
        
        if (rebindCell) {
            [self bindCell:rebindCell viewStorage:viewStorage];
            
            if ([_viewModel isKindOfClass:[TGNotificationMessageViewModel class]]) {
                for (TGModernViewModel *model in _viewModel.submodels) {
                    if (model.boundView != nil) {
                        [model.boundView.layer animateAlphaFrom:0.0f to:model.boundView.alpha duration:0.2 timingFunction:kCAMediaTimingFunctionEaseIn removeOnCompletion:true completion:nil];
                    }
                }
            }
        }
    } else {
        if (sizeUpdated) {
           *sizeUpdated = true;
        }
        [_viewModel updateMessage:message viewStorage:viewStorage sizeUpdated:sizeUpdated];

        bool discussionLayoutChanged = [self _ios6ApplyDiscussionFooterToModel:_viewModel];
        if (discussionLayoutChanged)
        {
            _layoutIsInvalid = true;
            if (sizeUpdated)
                *sizeUpdated = true;

            TGModernCollectionCell *boundCell = [self boundCell];
            if (boundCell != nil)
            {
                [self unbindCell:viewStorage];
                [_viewModel layoutForContainerSize:containerSize];
                [self bindCell:boundCell viewStorage:viewStorage];
            }
        }
    }
}

- (void)updateMediaVisibility
{
    [_viewModel updateMediaVisibility];
}

- (void)updateMessageFocus
{
    [_viewModel updateMessageFocus];
}

- (void)updateMessageAttributes
{
    [_viewModel updateMessageAttributes];
}

- (void)updateMessageVisibility
{
    [_viewModel updateMessageVisibility];
}

- (void)updateEditingState:(TGModernViewStorage *)viewStorage animationDelay:(NSTimeInterval)animationDelay
{
    [_viewModel updateEditingState:[[self boundCell] contentViewForBinding] viewStorage:viewStorage animationDelay:animationDelay];
}

- (void)imageDataInvalidated:(NSString *)imageUrl
{
    [_viewModel imageDataInvalidated:imageUrl];
}

- (void)setTemporaryHighlighted:(bool)temporaryHighlighted viewStorage:(TGModernViewStorage *)viewStorage
{
    [_viewModel setTemporaryHighlighted:temporaryHighlighted viewStorage:viewStorage];
}

- (void)clearHighlights
{
    [_viewModel clearHighlights];
}

- (CGRect)effectiveContentFrame
{
    return [_viewModel effectiveContentFrame];
}

- (CGRect)fullContentFrame
{
    return [_viewModel fullContentFrame];
}

- (UIView *)referenceViewForImageTransition
{
    return [_viewModel referenceViewForImageTransition];
}

- (void)collectBoundModelViewFramesRecursively:(NSMutableDictionary *)dict
{
    [_viewModel collectBoundModelViewFramesRecursively:dict];
}

- (void)collectBoundModelViewFramesRecursively:(NSMutableDictionary *)dict ifPresentInDict:(NSMutableDictionary *)anotherDict
{
    [_viewModel collectBoundModelViewFramesRecursively:dict ifPresentInDict:anotherDict];
}

- (void)restoreBoundModelViewFramesRecursively:(NSMutableDictionary *)dict
{
    [_viewModel restoreBoundModelViewFramesRecursively:dict];
}

- (void)setExplicitReplyPanOffset:(CGFloat)replyPanOffset ended:(bool)ended
{
    [_viewModel setExplicitReplyPanOffset:replyPanOffset ended:ended];
}

- (void)updateReplySwipeInteraction:(TGModernViewStorage *)viewStorage ended:(bool)ended
{
    [_viewModel updateReplySwipeInteraction:[[self boundCell] contentViewForBinding] viewStorage:viewStorage ended:ended];
}

- (void)resetViewModel
{
    TGDispatchOnMainThread(^
    {
        if ([self boundCell] != nil)
            [self unbindCell:nil];
        
        _viewModel = nil;
    });
}

- (TGModernViewModel *)viewModel
{
    return _viewModel;
}

- (TGModernViewModel *)viewModelForContainerSize:(CGSize)containerSize viewStorage:(TGModernViewStorage *)viewStorage
{
    bool updateCell = false;
    TGModernCollectionCell *rebindCell = nil;
    
    if (_viewModel != nil && !TGPeerIdIsSecretChat(_message.cid) && _message.messageLifetime > 0) {
        bool replaceModel = false;
        if ([_viewModel isKindOfClass:[TGImageMessageViewModel class]]) {
            for (id media in _message.mediaAttachments) {
                if ([media isKindOfClass:[TGImageMediaAttachment class]]) {
                    TGImageMediaAttachment *imageMedia = media;
                    if (imageMedia.imageId == 0 && imageMedia.localImageId == 0) {
                        replaceModel = true;
                        break;
                    }
                } else if ([media isKindOfClass:[TGVideoMediaAttachment class]]) {
                    TGVideoMediaAttachment *videoMedia = media;
                    if (videoMedia.videoId == 0 && videoMedia.localVideoId == 0) {
                        replaceModel = true;
                        break;
                    }
                } if ([media isKindOfClass:[TGDocumentMediaAttachment class]]) {
                    TGDocumentMediaAttachment *documentMedia = media;
                    if (documentMedia.documentId == 0 && documentMedia.localDocumentId == 0) {
                        replaceModel = true;
                        break;
                    }
                }
            }
        }
        
        if (replaceModel) {
            if ([self boundCell] != nil) {
                rebindCell = [self boundCell];
                [self unbindCell:viewStorage];
            }
            _viewModel = nil;
        }
    }
    else if (_viewModel != nil)
    {
        if ([_viewModel isKindOfClass:[TGImageMessageViewModel class]]) {
            bool replaceModel = false;
            for (id media in _message.mediaAttachments) {
                if ([media isKindOfClass:[TGImageMediaAttachment class]] && ![_viewModel isMemberOfClass:[TGPhotoMessageViewModel class]]) {
                    replaceModel = true;
                    break;
                } else if ([media isKindOfClass:[TGVideoMediaAttachment class]] && !((TGVideoMediaAttachment *)media).roundMessage && ![_viewModel isMemberOfClass:[TGVideoMessageViewModel class]]) {
                    replaceModel = true;
                    break;
                } else if ([media isKindOfClass:[TGDocumentMediaAttachment class]]) {
                    TGDocumentMediaAttachment *documentMedia = (TGDocumentMediaAttachment *)media;
                    bool isAnimatedDocument = OGCompatDocumentIsAnimation(documentMedia, documentMedia.isAnimated);
                    if ([_viewModel isKindOfClass:[TGAnimatedImageMessageViewModel class]] && !isAnimatedDocument) {
                        replaceModel = true;
                        break;
                    } else if ([_viewModel isKindOfClass:[TGDocumentMessageViewModel class]] && isAnimatedDocument) {
                        replaceModel = true;
                        break;
                    }
                }
            }
            
            if (replaceModel) {
                if ([self boundCell] != nil) {
                    rebindCell = [self boundCell];
                    [self unbindCell:viewStorage];
                }
                _viewModel = nil;
            }
        }
    }
    
    if (_viewModel == nil)
    {
        bool diagnostics = OGDiagnosticsEnabled();
        TGMessageModernConversationItemSample diagnosticStart = {};
        if (diagnostics)
            diagnosticStart = TGMessageModernConversationItemTakeSample();
        _viewModel = [self createMessageViewModel:_message containerSize:containerSize];
        bool discussionLayoutChanged = [self _ios6ApplyDiscussionFooterToModel:_viewModel];
        _layoutIsInvalid = false;
        TGMessageModernConversationItemSample diagnosticCreated = {};
        if (diagnostics)
            diagnosticCreated = TGMessageModernConversationItemTakeSample();
        if (discussionLayoutChanged || ABS(_viewModel.frame.size.width - containerSize.width) > FLT_EPSILON)
            [_viewModel layoutForContainerSize:containerSize];
        TGMessageModernConversationItemSample diagnosticLaidOut = {};
        if (diagnostics)
            diagnosticLaidOut = TGMessageModernConversationItemTakeSample();
        [_viewModel updateMediaAvailability:_mediaAvailabilityStatus viewStorage:nil delayDisplay:false];
        if (diagnostics)
            TGMessageModernConversationItemReportModel(_viewModel, _message, diagnosticStart, diagnosticCreated, diagnosticLaidOut, TGMessageModernConversationItemTakeSample());
        updateCell = true;
    }
    else
    {
        bool discussionLayoutChanged = [self _ios6ApplyDiscussionFooterToModel:_viewModel];
        if (ABS(_viewModel.frame.size.width - containerSize.width) > FLT_EPSILON || _viewModel.collapseFlags != _collapseFlags || _viewModel.positionFlags != _positionFlags || _layoutIsInvalid || discussionLayoutChanged)
        {
            _layoutIsInvalid = false;
            
            _viewModel.collapseFlags = _collapseFlags;
            _viewModel.positionFlags = _positionFlags;
            [_viewModel layoutForContainerSize:containerSize];
            updateCell = true;
        }
    }
    
    if (rebindCell) {
        [self bindCell:rebindCell viewStorage:viewStorage];
    }
    
    if (updateCell)
    {
        TGModernCollectionCell *boundCell = [self boundCell];
        if (boundCell != nil)
        {
            boundCell->_needsRelativeBoundsUpdateNotifications = _viewModel.needsRelativeBoundsUpdates;
            boundCell->_relativeBoundsUpdatePending = boundCell->_needsRelativeBoundsUpdateNotifications;
        }
    }
    
    return _viewModel;
}

- (bool)hasValidLayoutForContainerWidth:(CGFloat)containerWidth height:(CGFloat)height
{
    if (_viewModel == nil || _layoutIsInvalid || _message.messageLifetime > 0)
        return false;
    
    CGRect frame = _viewModel.frame;
    return ABS(frame.size.width - containerWidth) < FLT_EPSILON && ABS(frame.size.height - height) < FLT_EPSILON && _viewModel.collapseFlags == _collapseFlags && _viewModel.positionFlags == _positionFlags;
}

- (CGSize)sizeForContainerSize:(CGSize)containerSize viewStorage:(TGModernViewStorage *)viewStorage
{
    CGSize size = CGSizeMake(containerSize.width, [self viewModelForContainerSize:containerSize viewStorage:viewStorage].frame.size.height);
#if OG_PLUGINS_AVAILABLE
    CGFloat pluginHeight = 0.0f;
    if (OGPluginUIMessageHeight(_message.cid, _message.mid, &pluginHeight))
        size.height = pluginHeight;
#endif
    return size;
}

- (void)updateToItem:(TGMessageModernConversationItem *)updatedItem viewStorage:(TGModernViewStorage *)viewStorage sizeChanged:(bool *)sizeChanged delayAvailability:(bool)delayAvailability containerSize:(CGSize)containerSize force:(bool)force
{
    if ([updatedItem isKindOfClass:[TGMessageModernConversationItem class]])
    {
        _automaticMediaDownloadChecked = updatedItem->_automaticMediaDownloadChecked;
        if (_message != updatedItem->_message || force)
        {
            TGMessage *previousMessage = _message;
            _message = updatedItem->_message;
            bool sizeUpdated = false;
            [self updateMessage:_message fromMessage:previousMessage viewStorage:viewStorage sizeUpdated:&sizeUpdated containerSize:containerSize];
            if (sizeUpdated)
            {
                if (sizeChanged)
                   *sizeChanged = true;
                _layoutIsInvalid = true;
            }
        }
        
        if (_mediaAvailabilityStatus != updatedItem->_mediaAvailabilityStatus)
        {
            _mediaAvailabilityStatus = updatedItem->_mediaAvailabilityStatus;
            [_viewModel updateMediaAvailability:_mediaAvailabilityStatus viewStorage:viewStorage delayDisplay:delayAvailability];
        }
    }
}

- (void)updateProgress:(float)progress viewStorage:(TGModernViewStorage *)viewStorage animated:(bool)animated
{
    [_viewModel updateProgress:progress > -FLT_EPSILON progress:MAX(0.0f, progress) viewStorage:viewStorage animated:animated];
}

- (void)updateInlineMediaContext
{
    [_viewModel updateInlineMediaContext];
}

- (void)updateAnimationsEnabled
{
    [_viewModel updateAnimationsEnabled];
}

- (void)stopInlineMedia:(int32_t)excludeMid
{
    [_viewModel stopInlineMedia:excludeMid];
}

- (void)activateDeferredInlineMedia
{
    [_viewModel activateDeferredInlineMedia];
}

- (void)resumeInlineMedia {
    [_viewModel resumeInlineMedia];
}

- (void)bindSpecialViewsToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage atItemPosition:(CGPoint)itemPosition
{
    [_viewModel bindSpecialViewsToContainer:container viewStorage:viewStorage atItemPosition:itemPosition];
}

- (NSDictionary *)parseMimeArguments:(NSString *)string
{
    NSMutableDictionary *dict = [[NSMutableDictionary alloc] init];
    NSUInteger rangeStart = 0;
    while (rangeStart < string.length && rangeStart != NSNotFound)
    {
        NSUInteger rangeEnd = [string rangeOfString:@";" options:0 range:NSMakeRange(rangeStart, string.length - rangeStart)].location;
        NSString *pairString = nil;
        if (rangeEnd == NSNotFound)
        {
            pairString = [string substringWithRange:NSMakeRange(rangeStart, string.length - rangeStart)];
            rangeStart = rangeEnd;
        }
        else
        {
            pairString = [string substringWithRange:NSMakeRange(rangeStart, rangeEnd - rangeStart)];
            rangeStart = rangeEnd + 1;
        }
        
        pairString = [pairString stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        
        if (pairString.length != 0)
        {
            NSUInteger eqRange = [pairString rangeOfString:@"="].location;
            if (eqRange != NSNotFound)
            {
                NSString *key = [[pairString substringWithRange:NSMakeRange(0, eqRange)] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                NSString *value = [[pairString substringWithRange:NSMakeRange(eqRange + 1, pairString.length - eqRange - 1)] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                dict[key] = value;
            }
        }
    }
    
    return dict;
}

- (id)currentAuthorPeer {
    TGConversation *conversation = [_context conversation];
    if (conversation.isChannel && !conversation.isChannelGroup && TGMessageSortKeySpace(_message.sortKey) == TGMessageSpaceImportant) {
        TGConversation *conversation = [_context conversation];
        return conversation;
    }
    
    if (_context.isSavedMessages)
    {
        TGForwardedMessageMediaAttachment *forwardAttachment = nil;
        for (TGMediaAttachment *attachment in _message.mediaAttachments)
        {
            if (attachment.type == TGForwardedMessageMediaAttachmentType)
            {
                forwardAttachment = (TGForwardedMessageMediaAttachment *)attachment;
                break;
            }
        }
        
        if (forwardAttachment.forwardSourcePeerId != _message.cid)
        {
            if (TGPeerIdIsUser(forwardAttachment.forwardPeerId))
            {
                for (TGUser *user in _additionalUsers)
                {
                    if (user.uid == forwardAttachment.forwardPeerId)
                        return user;
                }
            }
            else
            {
                for (TGConversation *conversation in _additionalConversations)
                {
                    if (conversation.conversationId == forwardAttachment.forwardPeerId)
                        return conversation;
                }
            }
        }
    }
    
    if (_author != nil) {
        return _author;
    } else {
        TGConversation *conversation = [_context conversation];
        return conversation;
    }
    
    return nil;
}

- (bool)isFeedItem
{
    return _context.isFeed;
}

- (void)_setupMessageAuthor:(TGMessageViewModel *)model {
    id author = [self currentAuthorPeer];
    if ([author isKindOfClass:[TGConversation class]]) {
        TGConversation *conversation = author;
        [model setAuthorAvatarUrl:conversation.chatPhotoFullSmall groupId:conversation.conversationId];
        [model setAuthorNameColor:coloredNameForConversation(conversation, _context.presentation.pallete.isDark)];
        if (_author != nil && [_author isKindOfClass:[TGUser class]]) {
            [model setAuthorSignature:[_author displayName]];
        } else {
            [model setAuthorSignature:_message.authorSignature];
        }
    } else if ([author isKindOfClass:[TGUser class]]) {
        TGUser *user = author;
        [model setAuthorAvatarUrl:user.photoFullUrlSmall];
        [model setAuthorNameColor:coloredNameForUser(user, _context.presentation.pallete.isDark)];
    } else if (_message.authorSignature != nil) {
        [model setAuthorSignature:_message.authorSignature];
    }
}

- (bool)_ios6ApplyDiscussionFooterToModel:(TGMessageViewModel *)model
{
    if (model == nil)
        return false;

    TGMessageDiscussionContentProperty *discussion = nil;
    id property = _message.contentProperties[@"ios6Discussion"];
    if ([property isKindOfClass:[TGMessageDiscussionContentProperty class]])
        discussion = property;

    int32_t discussionMessageId = _message.mid;
    if (_groupedLayout != nil)
    {
        [_groupedLayout updateDiscussion:discussion messageId:_message.mid];
        TGMessageGroupPositionFlags position = [_groupedLayout positionForMessageId:_message.mid];
        bool primary = (position & TGMessageGroupPositionTop) && (position & TGMessageGroupPositionLeft);
        discussion = primary ? _groupedLayout.discussion : nil;
        discussionMessageId = _groupedLayout.discussionMessageId;
    }

    bool enabled = discussion != nil && discussion.comments && discussionMessageId > 0;
    bool changed = [model setDiscussionCommentsEnabled:enabled
                                                  count:discussion != nil ? discussion.replies : 0
                                              channelId:discussion != nil ? discussion.channelId : 0
                                         recentRepliers:discussion != nil ? discussion.recentRepliers : nil
                                              messageId:discussionMessageId];
    return changed;
}

- (TGMessageViewModel *)createMessageViewModel:(TGMessage *)message containerSize:(CGSize)containerSize
{
#if OG_PLUGINS_AVAILABLE
    if (!TGPluginMessageIsProtected(message) && message.hole == nil && message.group == nil)
    {
        NSString *serviceText = message.text.length != 0 ? message.text : message.caption;
        bool hasDocument = false;
        for (TGMediaAttachment *attachment in message.mediaAttachments)
        {
            if (attachment.type == TGDocumentMediaAttachmentType)
            {
                hasDocument = true;
                break;
            }
        }
        NSDictionary *description = OGPluginUIServiceMessageDescription(message.cid, message.mid, serviceText, message.outgoing, hasDocument);
        if (description != nil)
        {
            TGPluginServiceMessageViewModel *model = [[TGPluginServiceMessageViewModel alloc] initWithMessage:message description:description context:_context];
            model.collapseFlags = _collapseFlags;
            [model layoutForContainerSize:containerSize];
            return model;
        }
    }
#endif
    bool useAuthor = ([self currentAuthorPeer] != nil) && (!message.outgoing || _context.isSavedMessages);
    if (message.outgoing) {
        if ([[self currentAuthorPeer] isKindOfClass:[TGConversation class]]) {
            useAuthor = true;
        }
    }
    
    int contactIndex = -1;
    int webpageIndex = -1;
    int gameIndex = -1;
    int invoiceIndex = -1;
    int64_t contactUid = 0;
    bool unsupportedMessage = false;
    TGUser *viaUser = nil;
    
    TGMessage *replyMessage = nil;
    id replyPeer = nil;
    
    id forwardPeer = nil;
    id forwardAuthor = nil;
    int32_t forwardMessageId = 0;
    
    if (message.hole != nil || message.group != nil)
    {
        TGHoleMessageViewModel *model = [[TGHoleMessageViewModel alloc] initWithMessage:_message context:_context];
        model.collapseFlags = _collapseFlags;
        [model layoutForContainerSize:containerSize];
        return model;
    }
    
    if (message.actionInfo != nil &&
        message.actionInfo.actionType == TGMessageActionPhoneCall)
    {

        TGCallMessageViewModel *model =
            [[TGCallMessageViewModel alloc]
                initWithMessage:message
                actionMedia:message.actionInfo
                authorPeer:[self currentAuthorPeer]
                additionalUsers:_additionalUsers
                context:_context];

        model.collapseFlags = _collapseFlags;
        [model layoutForContainerSize:containerSize];

        return model;
    }

    if (message.storyReplyStoryId != 0)
    {
        int64_t storyPeerId = message.storyReplyPeerId;
        replyMessage = [[TGMessage alloc] init];
        replyMessage.text = TGLocalized(@"StoryReply.Header");
        replyMessage.fromUid = storyPeerId;
        for (TGUser *user in _additionalUsers)
        {
            if (user.uid == storyPeerId)
            {
                replyPeer = user;
                break;
            }
        }
        if (replyPeer == nil)
            replyPeer = TGPeerIdIsUser(storyPeerId) ? (id)[TGDatabaseInstance() loadUser:storyPeerId] : (id)[TGDatabaseInstance() loadConversationWithId:storyPeerId];
    }

    if (message.mediaAttachments.count != 0)
    {
        int index = -1;
        for (TGMediaAttachment *attachment in message.mediaAttachments)
        {
            index++;
            
            if (attachment.type == TGForwardedMessageMediaAttachmentType) {
                TGForwardedMessageMediaAttachment *forwardAttachment = (TGForwardedMessageMediaAttachment *)attachment;
                forwardMessageId = forwardAttachment.forwardPostId;
                int64_t forwardPeerId = forwardAttachment.forwardPeerId;
                if (TGPeerIdIsChannel(forwardPeerId)) {
                    for (TGConversation *conversation in _additionalConversations) {
                        if (conversation.conversationId == forwardPeerId) {
                            forwardPeer = conversation;
                            break;
                        }
                    }
                } else {
                    for (TGUser *user in _additionalUsers) {
                        if (user.uid == forwardPeerId) {
                            forwardPeer = user;
                            break;
                        }
                    }
                }
                if (forwardPeer == nil && forwardAttachment.forwardName.length != 0)
                    forwardPeer = forwardAttachment.forwardName;
                if (forwardAttachment.forwardAuthorUserId != 0) {
                    for (TGUser *user in _additionalUsers) {
                        if (user.uid == forwardAttachment.forwardAuthorUserId) {
                            forwardAuthor = user;
                            break;
                        }
                    }
                }
            }
            else if (attachment.type == TGReplyMessageMediaAttachmentType) {
                TGReplyMessageMediaAttachment *replyAttachment = (TGReplyMessageMediaAttachment *)attachment;
                int64_t replyPeerId = replyAttachment.replyMessage.fromUid;
                if (TGPeerIdIsChannel(message.cid) && TGMessageSortKeySpace(message.sortKey) == TGMessageSpaceImportant) {
                    replyPeerId = message.cid;
                }
                
                if (_context.isSavedMessages)
                {
                    for (TGMediaAttachment *attachment in replyAttachment.replyMessage.mediaAttachments)
                    {
                        if (attachment.type == TGForwardedMessageMediaAttachmentType)
                        {
                            replyPeerId = ((TGForwardedMessageMediaAttachment *)attachment).forwardPeerId;
                            break;
                        }
                    }
                }
                
                if (TGPeerIdIsChannel(replyPeerId)) {
                    for (TGConversation *conversation in _additionalConversations) {
                        if (conversation.conversationId == replyPeerId) {
                            replyPeer = conversation;
                            break;
                        }
                    }
                } else {
                    for (TGUser *user in _additionalUsers) {
                        if (user.uid == replyPeerId) {
                            replyPeer = user;
                            break;
                        }
                    }
                }
                if (replyAttachment.replyMessage.actionInfo.actionType == TGMessageActionClearChat) {
                    replyMessage = nil;
                } else {
                    replyMessage = replyAttachment.replyMessage;
                    NSString *replyFragment = replyAttachment.quoteText;
                    if (replyFragment.length == 0 && replyAttachment.pollOption.length != 0)
                    {
                        for (id replyMedia in replyMessage.mediaAttachments)
                        {
                            if ([replyMedia isKindOfClass:[TGPollMediaAttachment class]])
                                replyFragment = [(TGPollMediaAttachment *)replyMedia answerForOption:replyAttachment.pollOption].text;
                        }
                    }
                    if (replyMessage != nil)
                    {
                        TGReplyHeaderContentProperty *headerProperty = [[TGReplyHeaderContentProperty alloc] init];
                        TGMessage *headerMessage = nil;
                        if (replyFragment.length != 0)
                        {
                            headerMessage = [replyMessage copy];
                            headerMessage.mediaAttachments = @[];
                            headerMessage.text = replyFragment;
                            headerProperty.quote = true;
                            headerProperty.quoteEntities = replyAttachment.quoteText.length != 0 ? replyAttachment.quoteEntities : nil;
                        }

                        int64_t replySourcePeerId = replyAttachment.replyPeerId;
                        if (replySourcePeerId != 0 && replySourcePeerId != message.cid && !TGPeerIdIsUser(replySourcePeerId))
                        {
                            TGConversation *sourceConversation = nil;
                            for (TGConversation *conversation in _additionalConversations)
                            {
                                if (conversation.conversationId == replySourcePeerId)
                                {
                                    sourceConversation = conversation;
                                    break;
                                }
                            }
                            if (sourceConversation == nil)
                                sourceConversation = [TGDatabaseInstance() loadConversationWithId:replySourcePeerId];
                            if (sourceConversation.chatTitle.length != 0)
                            {
                                if ([replyPeer isKindOfClass:[TGUser class]])
                                {
                                    headerProperty.sourceTitle = sourceConversation.chatTitle;
                                    headerProperty.sourceIsChannel = TGPeerIdIsChannel(replySourcePeerId) && !sourceConversation.isChannelGroup;
                                }
                                else
                                    replyPeer = sourceConversation;
                            }
                        }

                        if (headerProperty.quote || headerProperty.sourceTitle.length != 0)
                        {
                            if (headerMessage == nil)
                                headerMessage = [replyMessage copy];
                            NSMutableDictionary *headerProperties = headerMessage.contentProperties != nil ? [headerMessage.contentProperties mutableCopy] : [[NSMutableDictionary alloc] init];
                            headerProperties[@"onegramReplyHeader"] = headerProperty;
                            headerMessage.contentProperties = headerProperties;
                            replyMessage = headerMessage;
                        }
                    }
                }
                if (replyMessage == nil) {
                    replyPeer = nil;
                }
            }
            else if (attachment.type == TGWebPageMediaAttachmentType)
                webpageIndex = index;
            else if (attachment.type == TGGameAttachmentType)
                gameIndex = index;
            else if (attachment.type == TGInvoiceMediaAttachmentType)
                invoiceIndex = index;
            else if (attachment.type == TGViaUserAttachmentType) {
                int64_t userId = ((TGViaUserAttachment *)attachment).userId;
                if (userId == 0) {
                    NSString *username = ((TGViaUserAttachment *)attachment).username;
                    if (username.length != 0) {
                        viaUser = [[TGUser alloc] init];
                        viaUser.userName = username;
                    }
                } else {
                    for (TGUser *user in _additionalUsers) {
                        if (userId == user.uid) {
                            viaUser = user;
                            break;
                        }
                    }
                }
            }
        }
        
        TGWebPageMediaAttachment *webPage = nil;
        if (webpageIndex != -1) {
            webPage = message.mediaAttachments[webpageIndex];
        }
        
        for (TGMediaAttachment *attachment in message.mediaAttachments)
        {
            if (attachment.type == TGRichMessageMediaAttachmentType && ((TGRichMessageMediaAttachment *)attachment).richMessage != nil)
            {
                TGRichMessageModernViewModel *model = [[TGRichMessageModernViewModel alloc] initWithMessage:message richMessage:((TGRichMessageMediaAttachment *)attachment).richMessage authorPeer:useAuthor ? [self currentAuthorPeer] : nil viaUser:viaUser context:_context];
                if (forwardPeer != nil)
                    [model setForwardHeader:forwardPeer forwardAuthor:forwardAuthor messageId:forwardMessageId forwardSignature:message.forwardAuthorSignature];
                if (replyMessage != nil)
                    [model setReplyHeader:replyMessage peer:replyPeer];
                if (useAuthor)
                    [self _setupMessageAuthor:model];
                model.collapseFlags = _collapseFlags;
                [model layoutForContainerSize:containerSize];
                return model;
            }
        }
        
        TGDiceMediaAttachment *diceAttachment = [TGDiceMediaAttachment attachmentInMessage:message];
        if (diceAttachment != nil)
        {
            TGDiceMessageViewModel *model = [[TGDiceMessageViewModel alloc] initWithMessage:message dice:diceAttachment authorPeer:useAuthor ? [self currentAuthorPeer] : nil context:_context replyHeader:replyMessage replyPeer:replyPeer viaUser:viaUser];
            if (useAuthor)
                [self _setupMessageAuthor:model];
            model.collapseFlags = _collapseFlags;
            [model layoutForContainerSize:containerSize];
            return model;
        }
        
        TGPollMediaAttachment *pollAttachment = [TGPollMediaAttachment pollInMediaAttachments:message.mediaAttachments];
        if (pollAttachment != nil)
        {
            TGPollMessageViewModel *model = [[TGPollMessageViewModel alloc] initWithMessage:message poll:pollAttachment authorPeer:useAuthor ? [self currentAuthorPeer] : nil viaUser:viaUser context:_context];
            if (forwardPeer != nil)
                [model setForwardHeader:forwardPeer forwardAuthor:forwardAuthor messageId:forwardMessageId forwardSignature:message.forwardAuthorSignature];
            if (replyMessage != nil)
                [model setReplyHeader:replyMessage peer:replyPeer];
            if (useAuthor)
                [self _setupMessageAuthor:model];
            model.collapseFlags = _collapseFlags;
            [model layoutForContainerSize:containerSize];
            return model;
        }
        
        index = -1;
        for (TGMediaAttachment *attachment in message.mediaAttachments)
        {
            index++;
            
            switch (attachment.type)
            {
                case TGImageMediaAttachmentType:
                {
                    if (((TGImageMediaAttachment *)attachment).imageId == 0 && ((TGImageMediaAttachment *)attachment).localImageId == 0 && message.messageLifetime > 0) {
                        TGActionMediaAttachment *action = [[TGActionMediaAttachment alloc] init];
                        action.actionType = TGMessageActionCustom;
                        action.actionData = @{@"expiredMedia": attachment};
                        TGNotificationMessageViewModel *model = [[TGNotificationMessageViewModel alloc] initWithMessage:_message actionMedia:action authorPeer:[self currentAuthorPeer] additionalUsers:_additionalUsers context:_context];
                        model.collapseFlags = _collapseFlags;
                        [model layoutForContainerSize:containerSize];
                        return model;
                    } else {
                        TGPhotoMessageViewModel *model = [[TGPhotoMessageViewModel alloc] initWithMessage:message imageMedia:(TGImageMediaAttachment *)attachment authorPeer:useAuthor ? [self currentAuthorPeer] : nil context:_context forwardPeer:forwardPeer forwardAuthor:forwardAuthor forwardMessageId:forwardMessageId replyHeader:replyMessage replyAuthor:replyPeer viaUser:viaUser webPage:webPage];
                        if (useAuthor) {
                            [self _setupMessageAuthor:model];
                        }
                        if (webpageIndex != -1) {
                            TGWebPageMediaAttachment *webPage = message.mediaAttachments[webpageIndex];
                            if (webPage.title.length != 0 || webPage.pageDescription.length != 0 || webPage.siteName.length != 0 || [webPage.photo.imageInfo imageUrlForLargestSize:NULL] != nil || [webPage.document.thumbnailInfo imageUrlForLargestSize:NULL] != nil || webPage.document != nil) {
                                [model setWebPageFooter:webPage invoice:nil viewStorage:nil];
                            }
                        }

                        model.collapseFlags = _collapseFlags;
                        model.groupedLayout = _groupedLayout;
                        model.positionFlags = _positionFlags;
                        [model setGroupedMediaOffsetX:_groupedMediaOffsetX y:_groupedMediaOffsetY];
                        [model layoutForContainerSize:containerSize];
                        return model;
                    }
                }
                case TGVideoMediaAttachmentType:
                {
                    if (((TGVideoMediaAttachment *)attachment).videoId == 0 && ((TGVideoMediaAttachment *)attachment).localVideoId == 0 && message.messageLifetime > 0) {
                        TGActionMediaAttachment *action = [[TGActionMediaAttachment alloc] init];
                        action.actionType = TGMessageActionCustom;
                        action.actionData = @{@"expiredMedia": attachment};
                        TGNotificationMessageViewModel *model = [[TGNotificationMessageViewModel alloc] initWithMessage:_message actionMedia:action authorPeer:[self currentAuthorPeer] additionalUsers:_additionalUsers context:_context];
                        model.collapseFlags = _collapseFlags;
                        [model layoutForContainerSize:containerSize];
                        return model;
                    } else {
                        if (!((TGVideoMediaAttachment *)attachment).roundMessage)
                        {
                            TGVideoMessageViewModel *model = [[TGVideoMessageViewModel alloc] initWithMessage:message imageInfo:((TGVideoMediaAttachment *)attachment).thumbnailInfo video:(TGVideoMediaAttachment *)attachment authorPeer:useAuthor ? [self currentAuthorPeer] : nil context:_context forwardPeer:forwardPeer forwardAuthor:forwardAuthor forwardMessageId:forwardMessageId replyHeader:replyMessage replyAuthor:replyPeer viaUser:viaUser webPage:webPage];
                            if (useAuthor) {
                                [self _setupMessageAuthor:model];
                            }
                            if (webpageIndex != -1) {
                                TGWebPageMediaAttachment *webPage = message.mediaAttachments[webpageIndex];
                                if (webPage.title.length != 0 || webPage.pageDescription.length != 0 || webPage.siteName.length != 0 || [webPage.photo.imageInfo imageUrlForLargestSize:NULL] != nil || [webPage.document.thumbnailInfo imageUrlForLargestSize:NULL] != nil || webPage.document != nil) {
                                    [model setWebPageFooter:webPage invoice:nil viewStorage:nil];
                                }
                            }
                            model.collapseFlags = _collapseFlags;
                            model.groupedLayout = _groupedLayout;
                            model.positionFlags = _positionFlags;
                            [model setGroupedMediaOffsetX:_groupedMediaOffsetX y:_groupedMediaOffsetY];
                            [model layoutForContainerSize:containerSize];
                            return model;
                        }
                        else
                        {
                            TGRoundMessageViewModel *model = [[TGRoundMessageViewModel alloc] initWithMessage:_message video:(TGVideoMediaAttachment *)attachment authorPeer:useAuthor ? [self currentAuthorPeer] : nil context:_context forwardPeer:forwardPeer forwardAuthor:forwardAuthor forwardMessageId:forwardMessageId replyHeader:replyMessage replyPeer:replyPeer];
                            if (useAuthor) {
                                [self _setupMessageAuthor:model];
                            }
                            model.collapseFlags = _collapseFlags;
                            [model layoutForContainerSize:containerSize];
                            return model;
                        }
                    }
                }
                case TGLocationMediaAttachmentType:
                {
                    TGLocationMediaAttachment *locationAttachment = (TGLocationMediaAttachment *)attachment;
                    if (locationAttachment.period > 0)
                    {
                        id authorPeer = [self currentAuthorPeer];
                        if (authorPeer == nil)
                        {
                            if (TGPeerIdIsUser(message.fromUid))
                                authorPeer = [TGDatabaseInstance() loadUser:message.fromUid];
                            else
                                authorPeer = [TGDatabaseInstance() loadConversationWithId:message.fromUid];
                        }
                        
                        TGLiveLocationMessageViewModel *model = [[TGLiveLocationMessageViewModel alloc] initWithLatitude:locationAttachment.latitude longitude:locationAttachment.longitude period:locationAttachment.period message:message authorPeer:authorPeer useAuthor:useAuthor context:_context viaUser:viaUser];
                        if (useAuthor) {
                            [self _setupMessageAuthor:model];
                        }
                        
                        if (replyMessage != nil)
                        {
                            [model setReplyHeader:replyMessage peer:replyPeer];
                        }
                        
                        model.collapseFlags = _collapseFlags;
                        [model layoutForContainerSize:containerSize];
                        return model;
                    }
                    else
                    {
                        TGLocationMessageViewModel *model = [[TGLocationMessageViewModel alloc] initWithLatitude:locationAttachment.latitude longitude:locationAttachment.longitude venue:locationAttachment.venue message:message authorPeer:useAuthor ? [self currentAuthorPeer] : nil context:_context forwardPeer:forwardPeer forwardAuthor:forwardAuthor forwardMessageId:forwardMessageId replyHeader:replyMessage replyAuthor:replyPeer viaUser:viaUser];
                        if (useAuthor) {
                            [self _setupMessageAuthor:model];
                        }

                        model.collapseFlags = _collapseFlags;
                        [model layoutForContainerSize:containerSize];
                        return model;
                    }
                }
                case TGContactMediaAttachmentType:
                {
                    contactIndex = index;
                    contactUid = ((TGContactMediaAttachment *)attachment).uid;
                    break;
                }
                case TGActionMediaAttachmentType:
                {
                    TGMessageAction actionType = ((TGActionMediaAttachment *)attachment).actionType;
                    if (actionType == TGMessageActionStarGift || actionType == TGMessageActionStarGiftUnique || actionType == TGMessageActionStarGiftPurchaseOffer || actionType == TGMessageActionStarGiftPurchaseOfferDeclined)
                    {
                        TGStarGiftMessageViewModel *model = [[TGStarGiftMessageViewModel alloc] initWithMessage:_message actionMedia:(TGActionMediaAttachment *)attachment authorPeer:[self currentAuthorPeer] context:_context];
                        model.collapseFlags = _collapseFlags;
                        [model layoutForContainerSize:containerSize];
                        return model;
                    }
                    else if (actionType == TGMessageActionCopyProtectionRequest)
                    {
                        TGCopyProtectionRequestViewModel *model = [[TGCopyProtectionRequestViewModel alloc] initWithMessage:_message context:_context];
                        model.collapseFlags = _collapseFlags;
                        [model layoutForContainerSize:containerSize];
                        return model;
                    }
                    else if (actionType == TGMessageActionSuggestedPhoto)
                    {
                        TGSuggestedPhotoViewModel *model = [[TGSuggestedPhotoViewModel alloc] initWithMessage:_message context:_context];
                        model.collapseFlags = _collapseFlags;
                        [model layoutForContainerSize:containerSize];
                        return model;
                    }
                    else if (actionType == TGMessageActionPhoneCall)
                    {

                        TGCallMessageViewModel *model = [[TGCallMessageViewModel alloc] initWithMessage:_message actionMedia:(TGActionMediaAttachment *)attachment authorPeer:[self currentAuthorPeer] additionalUsers:_additionalUsers context:_context];
                        model.collapseFlags = _collapseFlags;
                        [model layoutForContainerSize:containerSize];
                        return model;
                    }
                    else
                    {
                        TGNotificationMessageViewModel *model = [[TGNotificationMessageViewModel alloc] initWithMessage:_message actionMedia:(TGActionMediaAttachment *)attachment authorPeer:[self currentAuthorPeer] additionalUsers:_additionalUsers context:_context];
                        model.collapseFlags = _collapseFlags;
                        [model layoutForContainerSize:containerSize];
                        return model;
                    }
                }
                case TGDocumentMediaAttachmentType:
                {
                    TGDocumentMediaAttachment *documentAttachment = (TGDocumentMediaAttachment *)attachment;
                    
                    if (documentAttachment.documentId == 0 && documentAttachment.localDocumentId == 0 && message.messageLifetime > 0) {
                        TGActionMediaAttachment *action = [[TGActionMediaAttachment alloc] init];
                        action.actionType = TGMessageActionCustom;
                        action.actionData = @{@"expiredMedia": attachment};
                        TGNotificationMessageViewModel *model = [[TGNotificationMessageViewModel alloc] initWithMessage:_message actionMedia:action authorPeer:[self currentAuthorPeer] additionalUsers:_additionalUsers context:_context];
                        model.collapseFlags = _collapseFlags;
                        [model layoutForContainerSize:containerSize];
                        return model;
                    } else {
                        TGVideoMediaAttachment *roundVideo = [documentAttachment isRoundVideo] ? TGMessageItemRoundVideoFromDocument(documentAttachment) : nil;
                        if (roundVideo != nil)
                        {
                            TGRoundMessageViewModel *model = [[TGRoundMessageViewModel alloc] initWithMessage:_message video:roundVideo authorPeer:useAuthor ? [self currentAuthorPeer] : nil context:_context forwardPeer:forwardPeer forwardAuthor:forwardAuthor forwardMessageId:forwardMessageId replyHeader:replyMessage replyPeer:replyPeer];
                            if (useAuthor) {
                                [self _setupMessageAuthor:model];
                            }
                            model.collapseFlags = _collapseFlags;
                            [model layoutForContainerSize:containerSize];
                            return model;
                        }

                        bool isAnimated = false;
                        CGSize imageSize = CGSizeZero;
                        bool isSticker = false;
                        bool isAudio = false;
                        bool isVoice = false;
                        int32_t duration = 0;
                        for (id attribute in documentAttachment.attributes)
                        {
                            if ([attribute isKindOfClass:[TGDocumentAttributeAnimated class]])
                            {
                                isAnimated = true;
                            }
                            else if ([attribute isKindOfClass:[TGDocumentAttributeImageSize class]])
                            {
                                imageSize = ((TGDocumentAttributeImageSize *)attribute).size;
                            }
                            else if ([attribute isKindOfClass:[TGDocumentAttributeVideo class]]) {
                                imageSize = ((TGDocumentAttributeVideo *)attribute).size;
                            }
                            else if ([attribute isKindOfClass:[TGDocumentAttributeSticker class]])
                            {
                                isSticker = true;
                            }
                            else if ([attribute isKindOfClass:[TGDocumentAttributeAudio class]])
                            {
                                TGDocumentAttributeAudio *audio = attribute;
                                if (audio.isVoice) {
                                    isVoice = true;
                                } else {
                                    isAudio = true;
                                }
                                duration = audio.duration;
                            }
                        }
                        
                        if (isSticker)
                        {
                            if (imageSize.width <= FLT_EPSILON || imageSize.height <= FLT_EPSILON)
                            {
                                CGSize size = CGSizeZero;
                                [documentAttachment.thumbnailInfo imageUrlForLargestSize:&size];
                                if (size.width > FLT_EPSILON && size.height > FLT_EPSILON)
                                {
                                    imageSize = TGFillSize(TGFitSize(size, CGSizeMake(512.0f, 512.0f)), CGSizeMake(512.0f, 512.0f));
                                }
                                else
                                    imageSize = CGSizeMake(512.0f, 512.0f);
                            }
                            
                            if (imageSize.width > FLT_EPSILON && imageSize.height > FLT_EPSILON)
                            {
                                TGStickerMessageViewModel *model = [[TGStickerMessageViewModel alloc] initWithMessage:_message document:documentAttachment size:imageSize authorPeer:useAuthor ? [self currentAuthorPeer] : nil context:_context replyHeader:replyMessage replyPeer:replyPeer viaUser:viaUser];
                                if (useAuthor) {
                                    [self _setupMessageAuthor:model];
                                }
                                model.collapseFlags = _collapseFlags;
                                [model layoutForContainerSize:containerSize];
                                return model;
                            }
                        }
                        
                        if (TGPeerIdIsSecretChat(message.cid) && message.layer < 45) {
                            if ([documentAttachment.mimeType isEqualToString:@"video/mp4"] && ((imageSize.width > FLT_EPSILON && imageSize.height > FLT_EPSILON) || (documentAttachment.thumbnailInfo != nil && ![documentAttachment.thumbnailInfo empty]))) {
                                isAnimated = true;
                            }
                        }
                        
                        bool isAnimatedDocument = OGCompatDocumentIsAnimation(documentAttachment, isAnimated);
                        if (isAnimatedDocument && ((imageSize.width > FLT_EPSILON && imageSize.height > FLT_EPSILON) || (documentAttachment.thumbnailInfo != nil && ![documentAttachment.thumbnailInfo empty])))
                        {
                            TGAnimatedImageMessageViewModel *model = [[TGAnimatedImageMessageViewModel alloc] initWithMessage:_message imageInfo:documentAttachment.thumbnailInfo document:documentAttachment authorPeer:useAuthor ? [self currentAuthorPeer] : nil context:_context forwardPeer:forwardPeer forwardAuthor:forwardAuthor forwardMessageId:forwardMessageId replyHeader:replyMessage replyAuthor:replyPeer viaUser:viaUser caption:_message.caption textCheckingResults:documentAttachment.textCheckingResults];
                            if (useAuthor) {
                                [self _setupMessageAuthor:model];
                            }
                            
                            model.collapseFlags = _collapseFlags;
                            [model layoutForContainerSize:containerSize];
                            return model;
                        }
                        
                        if (isAudio)
                        {
                            TGMusicAudioMessageModel *model = [[TGMusicAudioMessageModel alloc] initWithMessage:_message authorPeer:useAuthor ? [self currentAuthorPeer] : nil viaUser:viaUser context:_context];
                            if (useAuthor) {
                                [self _setupMessageAuthor:model];
                            }
                            
                            if (forwardPeer != nil && [forwardPeer isKindOfClass:[TGConversation class]]) {
                                [model setForwardHeader:forwardPeer forwardAuthor:forwardAuthor messageId:forwardMessageId forwardSignature:message.authorSignature];
                            }
                            
                            if (replyMessage != nil)
                            {
                                [model setReplyHeader:replyMessage peer:replyPeer];
                            }
                            
                            model.collapseFlags = _collapseFlags;
                            [model layoutForContainerSize:containerSize];
                            return model;
                        }
                        
                        if (isVoice) {
                            TGAudioMessageViewModel *model = [[TGAudioMessageViewModel alloc] initWithMessage:_message duration:duration size:documentAttachment.size fileType:@"" authorPeer:useAuthor ? [self currentAuthorPeer] : nil viaUser:viaUser context:_context];
                            if (useAuthor) {
                                [self _setupMessageAuthor:model];
                            }
                            if (forwardPeer != nil)
                            {
                                [model setForwardHeader:forwardPeer forwardAuthor:forwardAuthor messageId:forwardMessageId forwardSignature:message.authorSignature];
                            }
                            if (replyMessage != nil)
                            {
                                [model setReplyHeader:replyMessage peer:replyPeer];
                            }
                            if (webpageIndex != -1) {
                                TGWebPageMediaAttachment *webPage = message.mediaAttachments[webpageIndex];
                                if (webPage.title.length != 0 || webPage.pageDescription.length != 0 || webPage.siteName.length != 0 || [webPage.photo.imageInfo imageUrlForLargestSize:NULL] != nil || [webPage.document.thumbnailInfo imageUrlForLargestSize:NULL] != nil || webPage.document != nil) {
                                    [model setWebPageFooter:webPage invoice:nil viewStorage:nil];
                                }
                            }
                            model.collapseFlags = _collapseFlags;
                            [model layoutForContainerSize:containerSize];
                            return model;
                        }
                        
                        TGDocumentMessageViewModel *model = [[TGDocumentMessageViewModel alloc] initWithMessage:_message document:(TGDocumentMediaAttachment *)attachment authorPeer:useAuthor ? [self currentAuthorPeer] : nil viaUser:viaUser context:_context];
                        model.groupedLayout = _groupedLayout;
                        model.positionFlags = _positionFlags;
                        if (useAuthor) {
                            [self _setupMessageAuthor:model];
                        }
                        
                        if (forwardPeer != nil)
                        {
                            [model setForwardHeader:forwardPeer forwardAuthor:forwardAuthor messageId:forwardMessageId forwardSignature:message.authorSignature];
                        }
                        
                        if (replyMessage != nil)
                        {
                            [model setReplyHeader:replyMessage peer:replyPeer];
                        }
                        
                        if (webpageIndex != -1) {
                            TGWebPageMediaAttachment *webPage = message.mediaAttachments[webpageIndex];
                            if (webPage.title.length != 0 || webPage.pageDescription.length != 0 || webPage.siteName.length != 0 || [webPage.photo.imageInfo imageUrlForLargestSize:NULL] != nil || [webPage.document.thumbnailInfo imageUrlForLargestSize:NULL] != nil || webPage.document != nil) {
                                [model setWebPageFooter:webPage invoice:nil viewStorage:nil];
                            }
                        }
                        
                        model.collapseFlags = _collapseFlags;
                        [model layoutForContainerSize:containerSize];
                        return model;
                    }
                }
                case TGAudioMediaAttachmentType:
                {
                    TGAudioMediaAttachment *audioAttachment = (TGAudioMediaAttachment *)attachment;
                    if (audioAttachment.audioId == 0 && audioAttachment.localAudioId == 0 && audioAttachment.audioUri.length == 0 && message.messageLifetime > 0) {
                        TGActionMediaAttachment *action = [[TGActionMediaAttachment alloc] init];
                        action.actionType = TGMessageActionCustom;
                        action.actionData = @{@"expiredMedia": attachment};
                        TGNotificationMessageViewModel *expiredModel = [[TGNotificationMessageViewModel alloc] initWithMessage:_message actionMedia:action authorPeer:[self currentAuthorPeer] additionalUsers:_additionalUsers context:_context];
                        expiredModel.collapseFlags = _collapseFlags;
                        [expiredModel layoutForContainerSize:containerSize];
                        return expiredModel;
                    }
                    TGAudioMessageViewModel *model = [[TGAudioMessageViewModel alloc] initWithMessage:_message duration:audioAttachment.duration size:audioAttachment.fileSize fileType:@"" authorPeer:useAuthor ? [self currentAuthorPeer] : nil viaUser:viaUser context:_context];
                    if (useAuthor) {
                        [self _setupMessageAuthor:model];
                    }
                    if (forwardPeer != nil)
                    {
                        [model setForwardHeader:forwardPeer forwardAuthor:forwardAuthor messageId:forwardMessageId forwardSignature:message.authorSignature];
                    }
                    if (replyMessage != nil)
                    {
                        [model setReplyHeader:replyMessage peer:replyPeer];
                    }
                    
                    if (webpageIndex != -1) {
                        TGWebPageMediaAttachment *webPage = message.mediaAttachments[webpageIndex];
                        if (webPage.title.length != 0 || webPage.pageDescription.length != 0 || webPage.siteName.length != 0 || [webPage.photo.imageInfo imageUrlForLargestSize:NULL] != nil || [webPage.document.thumbnailInfo imageUrlForLargestSize:NULL] != nil || webPage.document != nil) {
                            [model setWebPageFooter:webPage invoice:nil viewStorage:nil];
                        }
                    }
                    
                    model.collapseFlags = _collapseFlags;
                    [model layoutForContainerSize:containerSize];
                    return model;
                }
                case TGStoryMediaAttachmentType:
                {
                    TGStoryMediaAttachment *storyAttachment = (TGStoryMediaAttachment *)attachment;
                    if (storyAttachment.viaMention)
                    {
                        TGStoryMentionViewModel *model = [[TGStoryMentionViewModel alloc] initWithMessage:_message context:_context];
                        model.collapseFlags = _collapseFlags;
                        [model layoutForContainerSize:containerSize];
                        return model;
                    }
                    if (storyAttachment.state == TGStoryMediaStateLoaded)
                        forwardPeer = TGPeerIdIsUser(storyAttachment.peerId) ? (id)[TGDatabaseInstance() loadUser:storyAttachment.peerId] : (id)[TGDatabaseInstance() loadConversationWithId:storyAttachment.peerId];
                    break;
                }
                case TGUnsupportedMediaAttachmentType:
                {
                    unsupportedMessage = true;
                    break;
                }
                default:
                    break;
            }
        }
    }
    
    if (contactIndex != -1)
    {
        TGUser *contactUser = nil;
        for (TGUser *user in _additionalUsers)
        {
            if (user.uid == contactUid)
            {
                contactUser = user;
                break;
            }
        }
        
        TGContactMessageViewModel *model = [[TGContactMessageViewModel alloc] initWithMessage:_message contact:contactUser authorPeer:useAuthor ? [self currentAuthorPeer] : nil context:_context viaUser:viaUser];
        
        if (contactUser != nil)
        {
            if (forwardPeer != nil)
            {
                [model setForwardHeader:forwardPeer forwardAuthor:forwardAuthor messageId:forwardMessageId];
            }
            
            if (replyMessage != nil)
            {
                [model setReplyHeader:replyMessage peer:replyPeer];
            }
        }
        if (useAuthor) {
            [self _setupMessageAuthor:model];
        }
        
        model.collapseFlags = _collapseFlags;
        [model layoutForContainerSize:containerSize];
        return model;
    }
    
    if (!unsupportedMessage && gameIndex == -1 && invoiceIndex == -1 && webpageIndex == -1 && forwardPeer == nil && [TGOnegramSettings boolForKey:TGOnegramSettingMessagesAnimatedEmoji])
    {
        TGDocumentMediaAttachment *emojiDocument = [TGAnimatedEmojiStore documentForText:message.text];
        if (emojiDocument != nil && (!OGPlatformMediaDownloadsRequireUserAction() || [[NSFileManager defaultManager] fileExistsAtPath:[TGAnimatedStickerView filePathForDocument:emojiDocument]]))
        {
            TGStickerMessageViewModel *model = [[TGStickerMessageViewModel alloc] initWithMessage:message document:emojiDocument size:CGSizeMake(224.0f, 224.0f) authorPeer:useAuthor ? [self currentAuthorPeer] : nil context:_context replyHeader:replyMessage replyPeer:replyPeer viaUser:viaUser];
            model.animatedEmoji = true;
            if (useAuthor)
                [self _setupMessageAuthor:model];
            model.collapseFlags = _collapseFlags;
            [model layoutForContainerSize:containerSize];
            return model;
        }
    }
    
    TGTextMessageModernViewModel *model = [[TGTextMessageModernViewModel alloc] initWithMessage:message hasGame:(gameIndex != -1) hasInvoice:invoiceIndex != -1 authorPeer:useAuthor ? [self currentAuthorPeer] : nil viaUser:viaUser context:_context];
    if (unsupportedMessage)
        [model setIsUnsupported:true];
    
    if (forwardPeer != nil)
    {
        [model setForwardHeader:forwardPeer forwardAuthor:forwardAuthor messageId:forwardMessageId forwardSignature:message.forwardAuthorSignature];
    }
    if (replyMessage != nil)
    {
        [model setReplyHeader:replyMessage peer:replyPeer];
    }
    if (useAuthor) {
        [self _setupMessageAuthor:model];
    }
    if (webpageIndex != -1) {
        TGWebPageMediaAttachment *webPage = message.mediaAttachments[webpageIndex];
        if (webPage.title.length != 0 || webPage.pageDescription.length != 0 || webPage.siteName.length != 0 || [webPage.photo.imageInfo imageUrlForLargestSize:NULL] != nil || [webPage.document.thumbnailInfo imageUrlForLargestSize:NULL] != nil || webPage.document != nil) {
            [model setWebPageFooter:webPage invoice:nil viewStorage:nil];
        }
    } else if (gameIndex != -1) {
        TGGameMediaAttachment *game = message.mediaAttachments[gameIndex];
        [model setWebPageFooter:[game webPageWithText:message.text entities:message.entities] invoice:nil viewStorage:nil];
    }
    else if (invoiceIndex != -1) {
        TGInvoiceMediaAttachment *invoice = message.mediaAttachments[invoiceIndex];
        [model setWebPageFooter:[invoice webpage] invoice:invoice viewStorage:nil];
    }
    model.collapseFlags = _collapseFlags;
    [model layoutForContainerSize:containerSize];
    return model;
}

static inline TGCachedMessageType getMessageType(TGMessageModernConversationItem *item)
{
    if (item->_cachedMessageType == TGCachedMessageTypeUnknown)
    {
        if (item->_message.mediaAttachments.count != 0)
        {
            int index = -1;
            for (TGMediaAttachment *attachment in item->_message.mediaAttachments)
            {
                index++;
                
                switch (attachment.type)
                {
                    case TGStoryMediaAttachmentType:
                    {
                        if (((TGStoryMediaAttachment *)attachment).viaMention)
                        {
                            item->_cachedMessageType = TGCachedMessageTypeNotification;
                            return item->_cachedMessageType;
                        }
                        break;
                    }
                    case TGImageMediaAttachmentType:
                    case TGVideoMediaAttachmentType:
                    case TGLocationMediaAttachmentType:
                    {
                        item->_cachedMessageType = TGCachedMessageTypeImage;
                        return item->_cachedMessageType;
                    }
                    case TGActionMediaAttachmentType:
                    {
                        item->_cachedMessageType = TGCachedMessageTypeNotification;
                        return item->_cachedMessageType;
                    }
                    default:
                        break;
                }
            }
        }
        
        item->_cachedMessageType = TGCachedMessageTypeText;
        return item->_cachedMessageType;
    }
    
    return item->_cachedMessageType;
}

- (int)deliveryStatusFlags
{
    if (!_message.outgoing || _message.deliveryState != TGMessageDeliveryStateDelivered || _message.hole != nil || _message.group != nil || getMessageType(self) == TGCachedMessageTypeNotification)
        return 0;
    if (_context.isSavedMessages || _context.isFeed || _context.isAdminLog)
        return 0;
    TGConversation *conversation = _context.conversation;
    if (conversation.isChannel && !conversation.isChannelGroup)
        return 0;
    if (_context.outgoingMessagesAreAlwaysRead || [_context isMessageUnread:_message])
        return TGModernConversationItemStatusDelivered;
    return TGModernConversationItemStatusRead;
}

- (void)updateTimeDrawerOffset:(CGFloat)offset ended:(bool)ended
{
    if (_message.hole != nil || _message.group != nil || getMessageType(self) == TGCachedMessageTypeNotification)
        return;
    [_viewModel updateTimeDrawerOffset:offset text:[TGMessagesStyle timeTextForDate:(int32_t)_message.date] container:[[self boundCell] contentViewForBinding] ended:ended];
}

- (bool)collapseWithItem:(TGMessageModernConversationItem *)item forContainerSize:(CGSize)__unused containerSize
{
    bool glossyMessagesStyle = [TGPresentation glossyMessagesStyle];
    if (!glossyMessagesStyle && [TGPresentation messagesStyle] && ABS(_message.date - item->_message.date) > [TGMessagesStyle contiguousMessageInterval])
        return false;
    
    bool itemOutgoing = item->_message.outgoing;
    bool outgoing = _message.outgoing;
    
    int64_t itemFromUid = item->_message.fromUid;
    int64_t fromUid = _message.fromUid;
    if (_context.isSavedMessages)
    {
        for (TGMediaAttachment *attachment in item->_message.mediaAttachments)
        {
            if (attachment.type == TGForwardedMessageMediaAttachmentType)
            {
                int64_t forwardPeerId = ((TGForwardedMessageMediaAttachment *)attachment).forwardPeerId;
                if (((TGForwardedMessageMediaAttachment *)attachment).forwardSourcePeerId != item->_message.cid)
                {
                    itemOutgoing = false;
                    itemFromUid = forwardPeerId;
                }
                break;
            }
        }
        
        for (TGMediaAttachment *attachment in _message.mediaAttachments)
        {
            if (attachment.type == TGForwardedMessageMediaAttachmentType)
            {
                int64_t forwardPeerId = ((TGForwardedMessageMediaAttachment *)attachment).forwardPeerId;
                if (((TGForwardedMessageMediaAttachment *)attachment).forwardSourcePeerId != _message.cid)
                {
                    outgoing = false;
                    fromUid = forwardPeerId;
                }
                break;
            }
        }
    }
    
    if (itemOutgoing == outgoing)
    {
        id itemAuthorPeer = itemOutgoing ? nil : [item currentAuthorPeer];
        bool groupsChannelSenders = glossyMessagesStyle && [_context conversation].isChannelGroup;
        if (itemAuthorPeer != nil && !groupsChannelSenders && !([TGPresentation messagesStyle] && [itemAuthorPeer isKindOfClass:[TGUser class]]))
            return false;
        
        TGCachedMessageType currentType = getMessageType(self);
        TGCachedMessageType anotherType = getMessageType(item);
        
        if (glossyMessagesStyle)
        {
            if (currentType == TGCachedMessageTypeNotification || anotherType == TGCachedMessageTypeNotification)
                return false;
            return outgoing || fromUid == itemFromUid;
        }
        
        if ((currentType == TGCachedMessageTypeText || currentType == TGCachedMessageTypeImage) == (anotherType == TGCachedMessageTypeText || anotherType == TGCachedMessageTypeImage))
        {
            if (!outgoing && (fromUid != itemFromUid))
                return false;
            return true;
        }
    }
    
    return false;
}

- (void)_updateLiveLocationExpiration
{
    if (_message.locationAttachment.period > 0)
    {
        int32_t currentTime = (int32_t)OGRemoteClockTime();
        if (_message.date + _message.locationAttachment.period <= currentTime)
            _isExpiredLiveLocation = true;
    }
}

- (bool)isExpiredLiveLocation
{
    return _isExpiredLiveLocation;
}

- (void)setGroupedMediaOffsetX:(CGFloat)x y:(CGFloat)y
{
    if (ABS(_groupedMediaOffsetX - x) < FLT_EPSILON && ABS(_groupedMediaOffsetY - y) < FLT_EPSILON)
        return;
    
    _groupedMediaOffsetX = x;
    _groupedMediaOffsetY = y;
    [_viewModel setGroupedMediaOffsetX:x y:y];
    _layoutIsInvalid = true;
}

- (CGFloat)groupedMediaOffsetX
{
    return _viewModel != nil ? [_viewModel groupedMediaOffsetX] : _groupedMediaOffsetX;
}

- (CGFloat)groupedMediaOffsetY
{
    return _viewModel != nil ? [_viewModel groupedMediaOffsetY] : _groupedMediaOffsetY;
}

- (bool)groupedHeaderVisible
{
    return [_viewModel groupedHeaderVisible];
}

- (bool)groupedTopCornersHidden
{
    return [_viewModel groupedTopCornersHidden];
}

- (TGMessageGroupedLayout *)groupedLayout
{
    return _groupedLayout;
}

- (void)updateGroupedLayout:(TGMessageGroupedLayout *)groupedLayout
{
    TGMessageGroupPositionFlags positionFlags = groupedLayout != nil ? [groupedLayout positionForMessageId:_message.mid] : TGMessageGroupPositionNone;
    NSUInteger groupedLayoutRevision = [groupedLayout revisionForMessageId:_message.mid];
    if (groupedLayoutRevision == _groupedLayoutRevision && groupedLayout == _groupedLayout && positionFlags == _positionFlags && (_viewModel == nil || (_viewModel.groupedLayout == groupedLayout && _viewModel.positionFlags == positionFlags)))
    {
        if ([self _ios6ApplyDiscussionFooterToModel:_viewModel])
            _layoutIsInvalid = true;
        return;
    }
    
    _groupedLayout = groupedLayout;
    _groupedLayoutRevision = groupedLayoutRevision;
    if (groupedLayout != nil)
        _positionFlags = [groupedLayout positionForMessageId:_message.mid];
    else
    {
        _positionFlags = TGMessageGroupPositionNone;
        _groupedMediaOffsetX = 0.0f;
        _groupedMediaOffsetY = 0.0f;
    }

    _viewModel.positionFlags = _positionFlags;
    _viewModel.groupedLayout = groupedLayout;
    [_viewModel setGroupedMediaOffsetX:_groupedMediaOffsetX y:_groupedMediaOffsetY];
    [self _ios6ApplyDiscussionFooterToModel:_viewModel];
    
    _layoutIsInvalid = true;
}

- (bool (^)(CGPoint))pointInside
{
    if (_viewModel != nil)
        return _viewModel.pointInside;
    
    return nil;
}

@end
