#import <UIKit/UIKit.h>

@protocol OGMaterialShell;

typedef void (^OGMaterialImageCompletion)(UIImage *image);

@protocol OGMaterialImageSource <NSObject>
- (id)materialImageForUri:(NSString *)uri size:(CGSize)size completion:(OGMaterialImageCompletion)completion;
- (void)materialCancelImageRequest:(id)request;
@end

@protocol OGMaterialShellDelegate <NSObject>
- (void)materialShell:(UIView<OGMaterialShell> *)shell performAction:(NSString *)action payload:(NSDictionary *)payload;
@end

static NSString *const OGMaterialListDialogs = @"dialogs";
static NSString *const OGMaterialListContacts = @"contacts";
static NSString *const OGMaterialListSearch = @"search";
static NSString *const OGMaterialListMessages = @"messages";
static NSString *const OGMaterialListRows = @"rows";

static NSString *const OGMaterialPageChat = @"ChatPage";
static NSString *const OGMaterialPageForm = @"FormPage";

static NSString *const OGMaterialStateTheme = @"theme";
static NSString *const OGMaterialThemeDark = @"dark";
static NSString *const OGMaterialThemeAccent = @"accent";
static NSString *const OGMaterialThemeOnAccent = @"onAccent";
static NSString *const OGMaterialThemeBackground = @"background";
static NSString *const OGMaterialThemeBar = @"bar";
static NSString *const OGMaterialThemeText = @"text";
static NSString *const OGMaterialThemeSecondaryText = @"secondaryText";
static NSString *const OGMaterialThemeDestructive = @"destructive";
static NSString *const OGMaterialThemeEncrypted = @"encrypted";
static NSString *const OGMaterialThemeAppBar = @"appBar";
static NSString *const OGMaterialThemePage = @"page";
static NSString *const OGMaterialThemeCard = @"card";
static NSString *const OGMaterialThemeRaised = @"raised";
static NSString *const OGMaterialThemeContainer = @"container";
static NSString *const OGMaterialThemeOnContainer = @"onContainer";
static NSString *const OGMaterialThemeSecondaryContainer = @"secondaryContainer";
static NSString *const OGMaterialThemeAppBarText = @"appBarText";

static NSString *const OGMaterialStateSeedColor = @"seedColor";
static NSString *const OGMaterialStateDark = @"dark";
static NSString *const OGMaterialStateInsetTop = @"insetTop";
static NSString *const OGMaterialStateInsetBottom = @"insetBottom";
static NSString *const OGMaterialStateInsetLeft = @"insetLeft";
static NSString *const OGMaterialStateInsetRight = @"insetRight";
static NSString *const OGMaterialStateStrings = @"strings";
static NSString *const OGMaterialStateAccount = @"account";
static NSString *const OGMaterialStateConnectionTitle = @"connectionTitle";
static NSString *const OGMaterialStateSessionReview = @"sessionReview";
static NSString *const OGMaterialStateFolders = @"folders";
static NSString *const OGMaterialStateSelectedFolder = @"selectedFolder";
static NSString *const OGMaterialStateUnreadOnly = @"unreadOnly";
static NSString *const OGMaterialStateSettings = @"settings";
static NSString *const OGMaterialStateCurrentTab = @"currentTab";
static NSString *const OGMaterialStateMainTabs = @"mainTabs";
static NSString *const OGMaterialTabChats = @"chats";
static NSString *const OGMaterialTabContacts = @"contacts";
static NSString *const OGMaterialTabSettings = @"settings";
static NSString *const OGMaterialTabProfile = @"profile";
static NSString *const OGMaterialActionTabSelected = @"tabSelected";
static NSString *const OGMaterialActionNavigationHeight = @"navigationHeight";
static NSString *const OGMaterialStateDialogsLoading = @"dialogsLoading";
static NSString *const OGMaterialStateContactsLoading = @"contactsLoading";
static NSString *const OGMaterialStateSearching = @"searching";
static NSString *const OGMaterialStateArchiveShown = @"archiveShown";
static NSString *const OGMaterialStateUnreadCount = @"unreadCount";
static NSString *const OGMaterialStateEditing = @"editing";
static NSString *const OGMaterialStateAvatarRotation = @"avatarRotation";
static NSString *const OGMaterialStateReveal = @"reveal";
static NSString *const OGMaterialStatePan = @"pan";
static NSString *const OGMaterialStateReportsDisplay = @"reportsDisplay";
static NSString *const OGMaterialStateSearchHint = @"searchHint";
static NSString *const OGMaterialStateEmptyText = @"emptyText";
static NSString *const OGMaterialStateEmptyIcon = @"emptyIcon";
static NSString *const OGMaterialStateTabs = @"tabs";
static NSString *const OGMaterialStateSelectedTab = @"selectedTab";
static NSString *const OGMaterialStateLoading = @"loading";
static NSString *const OGMaterialStateEmptyComment = @"emptyComment";
static NSString *const OGMaterialStateChips = @"chips";
static NSString *const OGMaterialStateBottomAction = @"bottomAction";
static NSString *const OGMaterialStateFastScroll = @"fastScroll";
static NSString *const OGMaterialStateSearchCommand = @"searchCommand";

@protocol OGMaterialShell <NSObject>

- (id<OGMaterialShellDelegate>)delegate;
- (void)setDelegate:(id<OGMaterialShellDelegate>)delegate;

- (void)setRows:(NSArray *)rows forList:(NSString *)list;
- (void)setStateValue:(id)value forKey:(NSString *)key;

@end

@protocol OGMaterialPlayer;

@protocol OGMaterialPlayerDelegate <NSObject>
- (void)materialPlayer:(UIView<OGMaterialPlayer> *)player performAction:(NSString *)action payload:(NSDictionary *)payload;
@end

static NSString *const OGMaterialPlayerStateTitle = @"title";
static NSString *const OGMaterialPlayerStateDownload = @"trackDownload";
static NSString *const OGMaterialPlayerActionDownload = @"download";
static NSString *const OGMaterialPlayerStateFormat = @"audioFormat";
static NSString *const OGMaterialPlayerStatePerformer = @"performer";
static NSString *const OGMaterialPlayerStateSourceLabel = @"sourceLabel";
static NSString *const OGMaterialPlayerStateSourceTitle = @"sourceTitle";
static NSString *const OGMaterialPlayerStateDuration = @"duration";
static NSString *const OGMaterialPlayerStatePosition = @"position";
static NSString *const OGMaterialPlayerStatePositionTimestamp = @"positionTimestamp";
static NSString *const OGMaterialPlayerStatePlaying = @"playing";
static NSString *const OGMaterialPlayerStateRate = @"rate";
static NSString *const OGMaterialPlayerStateShuffle = @"shuffle";
static NSString *const OGMaterialPlayerStateReversed = @"reversed";
static NSString *const OGMaterialPlayerStateRepeat = @"repeat";
static NSString *const OGMaterialPlayerStateRepeatOne = @"repeatOne";
static NSString *const OGMaterialPlayerStatePlayOnce = @"playOnce";
static NSString *const OGMaterialPlayerStateDark = @"dark";
static NSString *const OGMaterialPlayerStateFallbackSeed = @"fallbackSeed";
static NSString *const OGMaterialPlayerStateInsetTop = @"insetTop";
static NSString *const OGMaterialPlayerStateInsetBottom = @"insetBottom";
static NSString *const OGMaterialPlayerStateInsetLeft = @"insetLeft";
static NSString *const OGMaterialPlayerStateInsetRight = @"insetRight";
static NSString *const OGMaterialPlayerStatePresented = @"presented";
static NSString *const OGMaterialPlayerStateTrackGeneration = @"trackGeneration";
static NSString *const OGMaterialPlayerStateQueueShown = @"queueShown";
static NSString *const OGMaterialPlayerStateLikeAvailable = @"likeAvailable";
static NSString *const OGMaterialPlayerStateLiked = @"liked";
static NSString *const OGMaterialPlayerStateLyricsShown = @"lyricsShown";
static NSString *const OGMaterialPlayerStateLyricsLabel = @"lyricsLabel";
static NSString *const OGMaterialPlayerStateQueueLabel = @"queueLabel";
static NSString *const OGMaterialPlayerStateStyle = @"style";

static NSString *const OGMaterialPlayerElementCover = @"cover";
static NSString *const OGMaterialPlayerElementTitle = @"title";
static NSString *const OGMaterialPlayerElementProgress = @"progress";
static NSString *const OGMaterialPlayerElementControls = @"controls";
static NSString *const OGMaterialPlayerElementActions = @"actions";

static NSString *const OGMaterialPaletteSurface = @"surface";
static NSString *const OGMaterialPaletteSurfaceLow = @"surfaceLow";
static NSString *const OGMaterialPaletteSurfaceContainer = @"surfaceContainer";
static NSString *const OGMaterialPaletteSurfaceHigh = @"surfaceHigh";
static NSString *const OGMaterialPaletteOnSurface = @"onSurface";
static NSString *const OGMaterialPaletteOnSurfaceVariant = @"onSurfaceVariant";
static NSString *const OGMaterialPaletteOutlineVariant = @"outlineVariant";
static NSString *const OGMaterialPalettePrimary = @"primary";
static NSString *const OGMaterialPaletteOnPrimary = @"onPrimary";
static NSString *const OGMaterialPalettePrimaryContainer = @"primaryContainer";
static NSString *const OGMaterialPaletteOnPrimaryContainer = @"onPrimaryContainer";
static NSString *const OGMaterialPaletteSecondaryContainer = @"secondaryContainer";
static NSString *const OGMaterialPaletteOnSecondaryContainer = @"onSecondaryContainer";
static NSString *const OGMaterialPaletteTertiaryContainer = @"tertiaryContainer";
static NSString *const OGMaterialPaletteOnTertiaryContainer = @"onTertiaryContainer";
static NSString *const OGMaterialPaletteSurfaceHighest = @"surfaceHighest";
static NSString *const OGMaterialPaletteOutline = @"outline";

static NSString *const OGMaterialPlayerActionClose = @"close";
static NSString *const OGMaterialPlayerActionPlayPause = @"playPause";
static NSString *const OGMaterialPlayerActionNext = @"next";
static NSString *const OGMaterialPlayerActionPrevious = @"previous";
static NSString *const OGMaterialPlayerActionSeek = @"seek";
static NSString *const OGMaterialPlayerActionShuffle = @"shuffle";
static NSString *const OGMaterialPlayerActionRepeat = @"repeat";
static NSString *const OGMaterialPlayerActionVersions = @"versions";
static NSString *const OGMaterialPlayerActionMore = @"more";
static NSString *const OGMaterialPlayerActionLike = @"like";
static NSString *const OGMaterialPlayerActionShare = @"share";
static NSString *const OGMaterialPlayerActionSpeed = @"speed";
static NSString *const OGMaterialPlayerActionQueue = @"queue";
static NSString *const OGMaterialPlayerActionOrder = @"order";
static NSString *const OGMaterialPlayerActionLyrics = @"lyrics";
static NSString *const OGMaterialPlayerActionLyricsFrame = @"lyricsFrame";
static NSString *const OGMaterialPlayerActionPaletteChanged = @"paletteChanged";

@protocol OGMaterialPlayer <NSObject>

- (id<OGMaterialPlayerDelegate>)delegate;
- (void)setDelegate:(id<OGMaterialPlayerDelegate>)delegate;

- (void)setStateValue:(id)value forKey:(NSString *)key;
- (void)setCoverImage:(UIImage *)image;
- (void)performAfterNextFrame:(void (^)(void))block;
- (BOOL)allowsSheetDragAtPoint:(CGPoint)point;
- (NSString *)elementAtPoint:(CGPoint)point;
- (NSDictionary *)palette;

@end

@protocol OGMaterialRuntime <NSObject>

+ (void)setImageSource:(id<OGMaterialImageSource>)imageSource;

+ (void)prepareTextRendering;

+ (UIView<OGMaterialShell> *)shellViewWithFrame:(CGRect)frame;

@optional
+ (UIView<OGMaterialShell> *)pageViewWithFrame:(CGRect)frame component:(NSString *)component lists:(NSDictionary *)lists;

@required

+ (UIView<OGMaterialPlayer> *)playerViewWithFrame:(CGRect)frame;
+ (void)preparePlayerWithCompletion:(void (^)(void))completion;

+ (NSDictionary *)playerPaletteWithSeed:(UIColor *)seed dark:(BOOL)dark;
+ (UIColor *)playerSeedForImage:(UIImage *)image;
+ (NSArray *)seedsForImage:(UIImage *)image count:(NSUInteger)count;

@end
