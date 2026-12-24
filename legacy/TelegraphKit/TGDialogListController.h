#import <UIKit/UIKit.h>
#import "../../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "../../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../../submodules/LegacyComponents/LegacyComponents/ActionStage.h"
#import "TGTelegraphDialogListCompanion.h"

extern NSString *authorNameYou;

@class TGModernConversationTitlePanel;

@class TGPresentation;
@class TGConversation;
@class TGDialogFilter;

@interface TGDialogListController : TGViewController <ASWatcher>

@property (nonatomic, copy) void (^debugReady)(void);

@property (nonatomic, strong, readonly) ASHandle *actionHandle;

@property (nonatomic, strong) TGDialogListCompanion *dialogListCompanion;

@property (nonatomic) bool canLoadMore;

@property (nonatomic) bool doNotHideSearchAutomatically;

@property (nonatomic) bool isDisplayingSearch;
@property (nonatomic, strong) NSString *customSearchPlaceholder;

@property (nonatomic, strong) TGPresentation *presentation;

@property (nonatomic) bool externallyPresented;
@property (nonatomic, weak) UIViewController *externalHostController;
@property (nonatomic, readonly) bool dialogsLoaded;
@property (nonatomic, copy) void (^searchResultsChanged)(NSArray *sections, NSString *query);

+ (void)setLastAppearedConversationId:(int64_t)conversationId;

+ (void)setDebugDoNotJump:(bool)debugDoNotJump;
+ (bool)debugDoNotJump;

- (id)initWithCompanion:(TGDialogListCompanion *)companion;

- (void)startSearch;

- (void)resetState;
- (void)dialogListFullyReloaded:(NSArray *)items;
- (void)updateConversations:(NSDictionary *)dict;
- (void)dialogListItemsChanged:(NSArray *)insertedIndices insertedItems:(NSArray *)insertedItems updatedIndices:(NSArray *)updatedIndices updatedItems:(NSArray *)updatedItems removedIndices:(NSArray *)removedIndices;

- (void)requestSavedMessagesTooltip;

- (void)selectConversationWithId:(int64_t)conversationId;

- (void)searchResultsReloaded:(NSDictionary *)items searchString:(NSString *)searchString;
- (void)maybeDismissSearchResults;

- (void)setTitleUnreadCount:(int)titleUnreadCount;
- (void)titleStateUpdated:(NSString *)text state:(TGDialogListState)state;
- (void)ios6SynchronizeDialogState;
- (bool)dialogListIsFastScrolling;
- (bool)dialogListOnScreen;

- (void)userTypingInConversationUpdated:(int64_t)conversationId typingString:(NSString *)typingString;

- (void)updateDatabasePassword;

- (void)updateSearchConversations:(NSArray *)conversations;

- (void)setCurrentTitlePanel:(TGModernConversationTitlePanel *)titlePanel;

- (void)setDimmed:(bool)dimmed animated:(bool)animated keyboardSnapshot:(UIView *)keyboardSnapshot restoringFocus:(bool)restoringFocus;

- (void)scrollToConversationWithId:(int64_t)conversationId;
- (void)scrollToTop;

- (SSignal *)atTopSignal;
- (SSignal *)visibleUnreadDialogsCountSignal;
- (SSignal *)displayedConversationsSignal;
- (SSignal *)typingStatesSignal;
- (SSignal *)titleStateSignal;

- (NSArray *)dialogFolders;
- (NSInteger)selectedDialogFolderIndex;
- (void)selectDialogFolderAtIndex:(NSInteger)index;

- (int64_t)currentVisibleUnreadConversation;

- (NSArray *)dialogFilterConversations;
- (bool)dialogFilter:(TGDialogFilter *)filter matchesConversation:(TGConversation *)conversation;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 90000
- (UIPreviewAction *)previewReadActionForPeerId:(int64_t)peerId;
#endif
- (bool)canAddPeerIdToDialogFilter:(int64_t)peerId;
- (void)presentAddToDialogFilterForPeerId:(int64_t)peerId;
- (void)presentActionsForConversation:(TGConversation *)conversation fromRect:(CGRect)sourceRect;

@end
