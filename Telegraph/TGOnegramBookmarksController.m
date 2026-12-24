#import "TGOnegramBookmarksController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGOnegramBookmarks.h"
#import "TGInterfaceManager.h"
#import "TGPresentation.h"
#import "TGCommentCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGCustomAlertView.h"

@interface TGOnegramBookmarksController ()
{
    int64_t _peerId;
    bool _removing;
}

@end

@implementation TGOnegramBookmarksController

- (instancetype)init
{
    return [self initWithPeerId:0];
}

- (instancetype)initWithPeerId:(int64_t)peerId
{
    self = [super initWithTitle:TGLocalized(@"OnegramBookmarks.Title")];
    if (self != nil)
    {
        _peerId = peerId;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(bookmarksDidChange) name:TGOnegramBookmarksDidChangeNotification object:nil];
        [self updateBarButton];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self name:TGOnegramBookmarksDidChangeNotification object:nil];
}

- (NSArray *)visibleBookmarks
{
    NSArray *bookmarks = [TGOnegramBookmarks bookmarks];
    if (_peerId == 0)
        return bookmarks;
    NSMutableArray *filtered = [[NSMutableArray alloc] init];
    for (TGOnegramBookmark *bookmark in bookmarks)
    {
        if (bookmark.peerId == _peerId)
            [filtered addObject:bookmark];
    }
    return filtered;
}

- (void)updateBarButton
{
    if ([self visibleBookmarks].count == 0)
    {
        _removing = false;
        [self setRightBarButtonItem:nil];
        return;
    }
    NSString *title = _removing ? TGLocalized(@"Common.Done") : TGLocalized(@"Common.Edit");
    [self setRightBarButtonItem:[TGPresentation navigationBarButtonItemWithTitle:title style:_removing ? UIBarButtonItemStyleDone : UIBarButtonItemStylePlain target:self action:@selector(editPressed)]];
}

- (void)editPressed
{
    _removing = !_removing;
    [self updateBarButton];
    [self rebuild];
}

- (void)bookmarksDidChange
{
    [self updateBarButton];
    [self rebuild];
}

- (void)openBookmark:(TGOnegramBookmark *)bookmark
{
    if (_removing)
    {
        [TGOnegramBookmarks removeBookmarkWithMessageId:bookmark.messageId peerId:bookmark.peerId];
        return;
    }
    [[TGInterfaceManager instance] navigateToConversationWithId:bookmark.peerId conversation:nil performActions:nil atMessage:@{@"mid": @(bookmark.messageId)} clearStack:false openKeyboard:false canOpenKeyboardWhileInTransition:false animated:true];
}

- (void)clearPressed
{
    int64_t peerId = _peerId;
    [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramBookmarks.ClearConfirmation") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"OnegramBookmarks.Clear") completionBlock:^(bool okButtonPressed)
    {
        if (!okButtonPressed)
            return;
        if (peerId != 0)
            [TGOnegramBookmarks removeBookmarksWithPeerId:peerId];
        else
            [TGOnegramBookmarks removeAllBookmarks];
    }];
}

- (NSArray *)buildSections
{
    NSArray *bookmarks = [self visibleBookmarks];
    if (bookmarks.count == 0)
        return @[[self sectionWithHeader:nil items:@[[[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"OnegramBookmarks.Empty")]] footer:nil]];

    __weak TGOnegramBookmarksController *weakSelf = self;
    NSMutableArray *sections = [[NSMutableArray alloc] init];
    NSMutableArray *peerOrder = [[NSMutableArray alloc] init];
    NSMutableDictionary *bookmarksByPeer = [[NSMutableDictionary alloc] init];
    for (TGOnegramBookmark *bookmark in bookmarks)
    {
        NSNumber *key = @(bookmark.peerId);
        NSMutableArray *list = bookmarksByPeer[key];
        if (list == nil)
        {
            list = [[NSMutableArray alloc] init];
            bookmarksByPeer[key] = list;
            [peerOrder addObject:key];
        }
        [list addObject:bookmark];
    }

    for (NSNumber *key in peerOrder)
    {
        NSArray *list = bookmarksByPeer[key];
        NSMutableArray *items = [[NSMutableArray alloc] init];
        for (TGOnegramBookmark *bookmark in list)
        {
            NSString *title = bookmark.authorName.length != 0 ? bookmark.authorName : bookmark.chatTitle;
            NSString *variant = _removing ? TGLocalized(@"OnegramBookmarks.Remove") : [TGDateUtils stringForMessageListDate:bookmark.messageDate];
            [items addObject:[self actionWithTitle:title variant:variant description:bookmark.text pressed:^
            {
                [weakSelf openBookmark:bookmark];
            }]];
        }
        NSString *header = ((TGOnegramBookmark *)list.firstObject).chatTitle;
        [sections addObject:[self sectionWithHeader:_peerId == 0 && header.length != 0 ? [header uppercaseString] : nil items:items footer:nil]];
    }

    if (_removing)
    {
        TGButtonCollectionItem *clearItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramBookmarks.ClearAll") action:@selector(clearPressed)];
        clearItem.titleColor = self.presentation.pallete.destructiveColor;
        [sections addObject:[self sectionWithHeader:nil items:@[clearItem] footer:nil]];
    }
    return sections;
}

@end
