#import "TGArticleEditorController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGArticleBlockView.h"
#import "TGArticleDocument.h"
#import "TGArticleFormulaController.h"
#import "TGArticleMedia.h"
#import "TGArticleMediaPicker.h"
#import "TGArticleTable.h"
#import "TGArticleToolbarView.h"
#import "TGCustomActionSheet.h"
#import "TGCustomAlertView.h"
#import "TGDialogFilterSignals.h"
#import "TGPresentation.h"

static const NSUInteger TGArticleUndoLimit = 50;
static const NSTimeInterval TGArticleTypingUndoInterval = 1.5;
static const NSTimeInterval TGArticleDraftSaveDelay = 2.0;
static const CGFloat TGArticleVerticalInset = 10.0f;
static const CGFloat TGArticleCaretMargin = 12.0f;
static const int32_t TGArticleHeadingLevelCount = 6;
static const NSInteger TGArticleNewTableSide = 2;
static const NSUInteger TGArticleAlbumLimit = 10;

@interface TGArticleEditorState : NSObject

@property (nonatomic, strong) NSArray *blocks;
@property (nonatomic) NSUInteger focusedIndex;
@property (nonatomic) NSUInteger focusedCellIndex;
@property (nonatomic) NSRange selectedRange;

@end

@implementation TGArticleEditorState

@end

@interface TGArticleEditorController () <TGArticleBlockViewDelegate>
{
    NSString *_draftKey;
    TGPresentation *_presentation;
    NSMutableArray *_blocks;
    NSMutableArray *_blockViews;
    NSMutableArray *_undoStates;
    NSMutableArray *_redoStates;
    TGArticleBlock *_focusedBlock;
    TGArticleBlock *_lastTypedBlock;
    NSTimeInterval _lastTypingTime;
    bool _appeared;

    UIScrollView *_scrollView;
    TGArticleToolbarView *_toolbarView;
    CGFloat _keyboardHeight;
    NSMutableArray *_knownMedias;
    SDisposableSet *_uploadDisposables;
}

@end

@implementation TGArticleEditorController

- (instancetype)initWithDraftKey:(NSString *)draftKey presentation:(TGPresentation *)presentation
{
    self = [super init];
    if (self != nil)
    {
        _draftKey = [draftKey copy];
        _presentation = presentation;
        _blocks = [[NSMutableArray alloc] initWithArray:[TGArticleDocument draftForKey:draftKey] ?: @[]];
        _blockViews = [[NSMutableArray alloc] init];
        _undoStates = [[NSMutableArray alloc] init];
        _redoStates = [[NSMutableArray alloc] init];
        _knownMedias = [[NSMutableArray alloc] init];
        _uploadDisposables = [[SDisposableSet alloc] init];
        [self ensureEditableBlock];

        self.title = TGLocalized(@"Attachment.Article");
        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Close") style:UIBarButtonItemStylePlain target:self action:@selector(closePressed)]];
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"CreatePoll.Send") style:UIBarButtonItemStyleDone target:self action:@selector(sendPressed)]];

        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        [center addObserver:self selector:@selector(keyboardWillChange:) name:UIKeyboardWillShowNotification object:nil];
        [center addObserver:self selector:@selector(keyboardWillHide:) name:UIKeyboardWillHideNotification object:nil];
        [center addObserver:self selector:@selector(saveDraft) name:UIApplicationWillResignActiveNotification object:nil];
        [center addObserver:self selector:@selector(saveDraft) name:UIApplicationWillTerminateNotification object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_uploadDisposables dispose];
    NSArray *savedMedias = _draftKey == nil ? @[] : [self mediasInBlocks];
    for (TGArticleMedia *media in _knownMedias)
    {
        if ([savedMedias indexOfObjectIdenticalTo:media] == NSNotFound)
            [media removeLocalFile];
    }
}

- (void)loadView
{
    [super loadView];
    TGPresentationPallete *pallete = _presentation.pallete;
    self.view.backgroundColor = pallete.backgroundColor;

    _scrollView = [[UIScrollView alloc] init];
    _scrollView.backgroundColor = pallete.backgroundColor;
    _scrollView.alwaysBounceVertical = true;
    UITapGestureRecognizer *tapRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(emptyAreaTapped:)];
    tapRecognizer.cancelsTouchesInView = false;
    [_scrollView addGestureRecognizer:tapRecognizer];
    [self.view addSubview:_scrollView];

    _toolbarView = [[TGArticleToolbarView alloc] initWithPresentation:_presentation];
    __weak TGArticleEditorController *weakSelf = self;
    _toolbarView.itemPressed = ^(TGArticleToolbarItem item)
    {
        __strong TGArticleEditorController *strongSelf = weakSelf;
        [strongSelf toolbarItemPressed:item];
    };
    [self.view addSubview:_toolbarView];

    [self reloadBlocks];
    [self updateControls];
    for (TGArticleMedia *media in [self mediasInBlocks])
        [self registerMedia:media];
}

- (NSArray *)mediasInBlocks
{
    NSMutableArray *medias = [[NSMutableArray alloc] init];
    for (TGArticleBlock *block in _blocks)
    {
        if (block.kind == TGArticleBlockKindMedia)
            [medias addObjectsFromArray:block.medias];
    }
    return medias;
}

- (void)registerMedia:(TGArticleMedia *)media
{
    if ([_knownMedias indexOfObjectIdenticalTo:media] != NSNotFound)
        return;
    [_knownMedias addObject:media];
    if ([media needsUpload])
        [self uploadMedia:media];
}

- (void)uploadMedia:(TGArticleMedia *)media
{
    __weak TGArticleEditorController *weakSelf = self;
    [_uploadDisposables add:[[media upload] startWithNext:^(__unused id next)
    {
        __strong TGArticleEditorController *strongSelf = weakSelf;
        [strongSelf mediaUpdated:media];
    } error:^(__unused id error)
    {
        TGDispatchOnMainThread(^
        {
            __strong TGArticleEditorController *strongSelf = weakSelf;
            media.failed = true;
            [strongSelf mediaUpdated:media];
        });
    } completed:nil]];
    [self mediaUpdated:media];
}

- (void)mediaUpdated:(TGArticleMedia *)media
{
    for (TGArticleBlockView *blockView in _blockViews)
    {
        if ([blockView.block.medias indexOfObjectIdenticalTo:media] != NSNotFound && blockView.block.medias != nil)
            [blockView updateMedia];
    }
    if ([media isReady])
        [self contentChanged];
    else
        [self updateControls];
}

- (bool)mediasAreReady
{
    for (TGArticleMedia *media in [self mediasInBlocks])
    {
        if (![media isReady])
            return false;
    }
    return true;
}

- (NSUInteger)indexOfContainerOfBlock:(TGArticleBlock *)block
{
    if (block == nil)
        return NSNotFound;
    for (NSUInteger index = 0; index < _blocks.count; index++)
    {
        TGArticleBlock *container = _blocks[index];
        if (container == block || [container.table cellWithContent:block] != nil)
            return index;
    }
    return NSNotFound;
}

- (TGArticleTableCell *)focusedCell
{
    NSUInteger index = [self indexOfContainerOfBlock:_focusedBlock];
    return index == NSNotFound ? nil : [((TGArticleBlock *)_blocks[index]).table cellWithContent:_focusedBlock];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    if (_appeared)
        return;
    _appeared = true;
    TGArticleBlock *lastBlock = [_blocks lastObject];
    [self focusBlock:lastBlock range:NSMakeRange(lastBlock.text.length, 0)];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    [self saveDraft];
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self layoutContent];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    [self layoutContent];
}

- (void)keyboardWillChange:(NSNotification *)notification
{
    if (![self isViewLoaded])
        return;
    NSValue *frameValue = notification.userInfo[@"UIKeyboardFrameEndUserInfoKey"];
    if (frameValue != nil)
    {
        CGRect keyboardFrame = [self.view convertRect:[frameValue CGRectValue] fromView:nil];
        _keyboardHeight = MAX(0.0f, self.view.bounds.size.height - keyboardFrame.origin.y);
    }
    else
        _keyboardHeight = [notification.userInfo[@"UIKeyboardBoundsUserInfoKey"] CGRectValue].size.height;
    [self layoutContent];
    [self scrollToCaret];
}

- (void)keyboardWillHide:(NSNotification *)__unused notification
{
    _keyboardHeight = 0.0f;
    if ([self isViewLoaded])
        [self layoutContent];
}

- (void)layoutContent
{
    CGSize size = self.view.bounds.size;
    CGFloat top = self.controllerInset.top;
    CGFloat bottomInset = MAX(self.controllerInset.bottom, _keyboardHeight);
    CGFloat toolbarHeight = [TGArticleToolbarView preferredHeight];
    CGFloat toolbarTop = size.height - bottomInset - toolbarHeight;
    _toolbarView.frame = CGRectMake(0.0f, toolbarTop, size.width, toolbarHeight + (_keyboardHeight > 0.0f ? 0.0f : bottomInset));
    _scrollView.frame = CGRectMake(0.0f, top, size.width, MAX(0.0f, toolbarTop - top));
    [self layoutBlocks];
}

- (void)layoutBlocks
{
    CGFloat width = _scrollView.bounds.size.width;
    if (width <= FLT_EPSILON)
        return;
    CGFloat offset = TGArticleVerticalInset;
    for (TGArticleBlockView *blockView in _blockViews)
    {
        CGFloat height = [blockView layoutForWidth:width];
        blockView.frame = CGRectMake(0.0f, offset, width, height);
        offset += height;
    }
    _scrollView.contentSize = CGSizeMake(width, offset + TGArticleVerticalInset);
}

- (void)scrollToCaret
{
    TGArticleBlockView *blockView = [self viewForBlock:_focusedBlock];
    if (blockView == nil || ![blockView isEditing])
        return;
    CGRect caretRect = CGRectInset([_scrollView convertRect:[blockView caretRect] fromView:blockView], 0.0f, -TGArticleCaretMargin);
    caretRect.origin.x = 0.0f;
    caretRect.size.width = 1.0f;
    [_scrollView scrollRectToVisible:caretRect animated:false];
}

- (void)emptyAreaTapped:(UITapGestureRecognizer *)recognizer
{
    if ([recognizer locationInView:_scrollView].y < CGRectGetMaxY([[_blockViews lastObject] frame]))
        return;
    [self ensureEditableBlock];
    [self reloadBlocks];
    TGArticleBlock *lastBlock = [_blocks lastObject];
    [self focusBlock:lastBlock range:NSMakeRange(lastBlock.text.length, 0)];
}

- (void)ensureEditableBlock
{
    TGArticleBlock *lastBlock = [_blocks lastObject];
    if (lastBlock == nil || [lastBlock isStandalone])
        [_blocks addObject:[TGArticleBlock blockWithKind:TGArticleBlockKindParagraph]];
}

- (TGArticleBlockView *)viewForBlock:(TGArticleBlock *)block
{
    for (TGArticleBlockView *blockView in _blockViews)
    {
        TGArticleBlockView *resultView = [blockView viewForBlock:block];
        if (resultView != nil)
            return resultView;
    }
    return nil;
}

- (NSString *)placeholderForBlock:(TGArticleBlock *)block
{
    if (block.kind == TGArticleBlockKindQuote)
        return TGLocalized(@"RichText.PlaceholderQuote");
    if (block.kind == TGArticleBlockKindCode)
        return TGLocalized(@"RichText.PlaceholderCode");
    if (block.kind == TGArticleBlockKindMedia)
        return TGLocalized(@"RichText.PlaceholderCaption");
    if (block.kind == TGArticleBlockKindHeading)
        return [NSString stringWithFormat:TGLocalized(@"RichText.MenuHeadingItem"), [NSString stringWithFormat:@"%d", block.level]];
    return block.kind == TGArticleBlockKindParagraph && _blocks.count == 1 ? TGLocalized(@"RichText.PlaceholderBody") : nil;
}

- (void)updateBlockDecorations
{
    for (NSUInteger index = 0; index < _blockViews.count; index++)
    {
        TGArticleBlockView *blockView = _blockViews[index];
        int32_t number = blockView.block.kind == TGArticleBlockKindNumberedItem ? [TGArticleDocument numberOfItemAtIndex:index inBlocks:_blocks] : 0;
        [blockView updateContentWithNumber:number placeholder:[self placeholderForBlock:blockView.block]];
    }
}

- (NSArray *)updateBlockViews
{
    NSMutableArray *removedViews = [[NSMutableArray alloc] initWithArray:_blockViews];
    NSMutableArray *updatedViews = [[NSMutableArray alloc] initWithCapacity:_blocks.count];
    for (TGArticleBlock *block in _blocks)
    {
        TGArticleBlockView *blockView = [self viewForBlock:block];
        if (blockView == nil)
        {
            blockView = [[TGArticleBlockView alloc] initWithBlock:block presentation:_presentation];
            blockView.delegate = self;
            [_scrollView addSubview:blockView];
        }
        [blockView reloadTextIfNeeded];
        [removedViews removeObjectIdenticalTo:blockView];
        [updatedViews addObject:blockView];
    }
    _blockViews = updatedViews;
    [self updateBlockDecorations];
    [self layoutBlocks];
    return removedViews;
}

- (void)removeBlockViews:(NSArray *)blockViews
{
    for (TGArticleBlockView *blockView in blockViews)
    {
        blockView.delegate = nil;
        [blockView removeFromSuperview];
    }
}

- (void)reloadBlocks
{
    [self removeBlockViews:[self updateBlockViews]];
}

- (void)reloadBlocksFocusingBlock:(TGArticleBlock *)block range:(NSRange)range
{
    NSArray *removedViews = [self updateBlockViews];
    [self focusBlock:block range:range];
    [self removeBlockViews:removedViews];
    [self contentChanged];
}

- (void)focusBlock:(TGArticleBlock *)targetBlock range:(NSRange)range
{
    TGArticleBlock *block = targetBlock;
    if (block.kind == TGArticleBlockKindTable)
        block = ((TGArticleTableCell *)block.table.cells[0]).content;
    TGArticleBlockView *blockView = [self viewForBlock:block];
    if (blockView == nil || ![block isText])
        return;
    _focusedBlock = block;
    if (_appeared)
        [blockView beginEditing];
    blockView.selectedRange = range;
    if (block.kind == TGArticleBlockKindTableCell)
        [(TGArticleBlockView *)_blockViews[[self indexOfContainerOfBlock:block]] scrollToBlock:block];
    [self scrollToCaret];
    [self updateControls];
}

- (TGArticleEditorState *)currentState
{
    TGArticleEditorState *state = [[TGArticleEditorState alloc] init];
    state.blocks = [TGArticleDocument copyOfBlocks:_blocks];
    state.focusedIndex = [self indexOfContainerOfBlock:_focusedBlock];
    TGArticleTableCell *focusedCell = [self focusedCell];
    state.focusedCellIndex = focusedCell == nil ? NSNotFound : [((TGArticleBlock *)_blocks[state.focusedIndex]).table.cells indexOfObjectIdenticalTo:focusedCell];
    state.selectedRange = [[self viewForBlock:_focusedBlock] selectedRange];
    return state;
}

- (void)recordUndoState
{
    _lastTypedBlock = nil;
    [_redoStates removeAllObjects];
    [_undoStates addObject:[self currentState]];
    if (_undoStates.count > TGArticleUndoLimit)
        [_undoStates removeObjectAtIndex:0];
}

- (void)restoreStateFrom:(NSMutableArray *)source savingCurrentTo:(NSMutableArray *)target
{
    TGArticleEditorState *state = [source lastObject];
    if (state == nil)
        return;
    [target addObject:[self currentState]];
    [source removeLastObject];
    _lastTypedBlock = nil;
    _blocks = [[NSMutableArray alloc] initWithArray:state.blocks];
    TGArticleBlock *block = state.focusedIndex < _blocks.count ? _blocks[state.focusedIndex] : [_blocks lastObject];
    if (state.focusedCellIndex < block.table.cells.count)
        block = ((TGArticleTableCell *)block.table.cells[state.focusedCellIndex]).content;
    [self reloadBlocksFocusingBlock:block range:state.selectedRange];
}

- (void)contentChanged
{
    [self updateControls];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(saveDraft) object:nil];
    [self performSelector:@selector(saveDraft) withObject:nil afterDelay:TGArticleDraftSaveDelay];
}

- (void)saveDraft
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(saveDraft) object:nil];
    if (_draftKey != nil)
        [TGArticleDocument saveDraft:_blocks forKey:_draftKey];
}

- (void)updateControls
{
    self.navigationItem.rightBarButtonItem.enabled = ![TGArticleDocument blocksAreEmpty:_blocks] && [self mediasAreReady];
    for (TGArticleBlockView *containerView in _blockViews)
        [containerView setFocusedBlock:_focusedBlock];
    TGArticleBlockView *blockView = [self viewForBlock:_focusedBlock];
    bool hasFocus = blockView != nil;
    bool isCell = _focusedBlock.kind == TGArticleBlockKindTableCell;
    bool canChangeKind = hasFocus && !isCell && ![_focusedBlock isStandalone];
    bool supportsFormatting = hasFocus && [_focusedBlock supportsFormatting];
    [_toolbarView setItem:TGArticleToolbarItemUndo enabled:_undoStates.count != 0 selected:false];
    [_toolbarView setItem:TGArticleToolbarItemRedo enabled:_redoStates.count != 0 selected:false];
    [_toolbarView setItem:TGArticleToolbarItemHeading enabled:canChangeKind selected:canChangeKind && (_focusedBlock.kind == TGArticleBlockKindHeading || [_focusedBlock isMultiline])];
    [_toolbarView setItem:TGArticleToolbarItemList enabled:canChangeKind selected:[_focusedBlock isListItem]];
    [_toolbarView setItem:TGArticleToolbarItemTable enabled:true selected:isCell];
    [_toolbarView setItem:TGArticleToolbarItemMedia enabled:!isCell selected:false];
    [_toolbarView setItem:TGArticleToolbarItemFormula enabled:_focusedBlock.kind != TGArticleBlockKindCode selected:[self focusedFormulaRange].length != 0];
    [_toolbarView setItem:TGArticleToolbarItemDivider enabled:hasFocus selected:false];
    [_toolbarView setItem:TGArticleToolbarItemDelete enabled:hasFocus && (_blocks.count > 1 || _focusedBlock.text.length != 0 || _focusedBlock.kind != TGArticleBlockKindParagraph) selected:false];

    NSRange range = blockView.selectedRange;
    int32_t styles = blockView.typingFormat.styles;
    NSArray *items = @[@(TGArticleToolbarItemBold), @(TGArticleToolbarItemItalic), @(TGArticleToolbarItemUnderline), @(TGArticleToolbarItemStrike), @(TGArticleToolbarItemSpoiler)];
    for (NSNumber *item in items)
    {
        TGArticleTextStyle style = [self styleForToolbarItem:(TGArticleToolbarItem)[item intValue]];
        bool selected = supportsFormatting && (range.length != 0 ? [_focusedBlock range:range hasStyle:style] : (styles & style) != 0);
        [_toolbarView setItem:(TGArticleToolbarItem)[item intValue] enabled:supportsFormatting selected:selected];
    }
    [_toolbarView setItem:TGArticleToolbarItemLink enabled:supportsFormatting selected:supportsFormatting && [self linkInRange:range effectiveRange:NULL] != nil];
}

- (TGArticleTextStyle)styleForToolbarItem:(TGArticleToolbarItem)item
{
    switch (item)
    {
        case TGArticleToolbarItemItalic:
            return TGArticleTextStyleItalic;
        case TGArticleToolbarItemUnderline:
            return TGArticleTextStyleUnderline;
        case TGArticleToolbarItemStrike:
            return TGArticleTextStyleStrike;
        case TGArticleToolbarItemSpoiler:
            return TGArticleTextStyleSpoiler;
        default:
            return TGArticleTextStyleBold;
    }
}

- (NSString *)linkInRange:(NSRange)range effectiveRange:(NSRange *)effectiveRange
{
    NSUInteger length = _focusedBlock.text.length;
    if (length == 0)
        return nil;
    NSUInteger index = MIN(range.location, length - 1);
    TGArticleTextFormat *format = [_focusedBlock formatAtIndex:index effectiveRange:effectiveRange];
    return format.link;
}

- (void)toolbarItemPressed:(TGArticleToolbarItem)item
{
    switch (item)
    {
        case TGArticleToolbarItemUndo:
            [self restoreStateFrom:_undoStates savingCurrentTo:_redoStates];
            break;
        case TGArticleToolbarItemRedo:
            [self restoreStateFrom:_redoStates savingCurrentTo:_undoStates];
            break;
        case TGArticleToolbarItemHeading:
            [self presentBlockKindMenu];
            break;
        case TGArticleToolbarItemList:
            [self presentListMenu];
            break;
        case TGArticleToolbarItemTable:
            [self tableItemPressed];
            break;
        case TGArticleToolbarItemMedia:
            [self pickMedia];
            break;
        case TGArticleToolbarItemFormula:
            [self formulaItemPressed];
            break;
        case TGArticleToolbarItemLink:
            [self editLink];
            break;
        case TGArticleToolbarItemDivider:
            [self insertDivider];
            break;
        case TGArticleToolbarItemDelete:
            [self deleteFocusedBlock];
            break;
        default:
            [self toggleStyle:[self styleForToolbarItem:item]];
            break;
    }
}

- (void)toggleStyle:(TGArticleTextStyle)style
{
    TGArticleBlockView *blockView = [self viewForBlock:_focusedBlock];
    if (blockView == nil || ![_focusedBlock supportsFormatting])
        return;
    NSRange range = blockView.selectedRange;
    if (range.length == 0)
    {
        blockView.typingFormat = [blockView.typingFormat formatWithStyle:style enabled:(blockView.typingFormat.styles & style) == 0];
        [self updateControls];
        return;
    }
    [self recordUndoState];
    [_focusedBlock setStyle:style enabled:![_focusedBlock range:range hasStyle:style] inRange:range];
    [blockView reloadText];
    [self layoutBlocks];
    [self contentChanged];
}

- (void)presentMenuWithActions:(NSArray *)actions handler:(void (^)(NSString *action))handler
{
    NSArray *allActions = [actions arrayByAddingObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:allActions actionBlock:^(__unused id target, NSString *action)
    {
        if (![action isEqualToString:@"cancel"])
            handler(action);
    } target:self] showInView:self.view];
}

- (void)presentBlockKindMenu
{
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"RichText.MenuText") action:@"text"]];
    for (int32_t level = 1; level <= TGArticleHeadingLevelCount; level++)
    {
        NSString *levelText = [NSString stringWithFormat:@"%d", level];
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:[NSString stringWithFormat:TGLocalized(@"RichText.MenuHeadingItem"), levelText] action:levelText]];
    }
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"RichText.MenuQuote") action:@"quote"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"RichText.MenuCode") action:@"code"]];

    __weak TGArticleEditorController *weakSelf = self;
    [self presentMenuWithActions:actions handler:^(NSString *action)
    {
        __strong TGArticleEditorController *strongSelf = weakSelf;
        if ([action isEqualToString:@"text"])
            [strongSelf convertFocusedBlockToKind:TGArticleBlockKindParagraph level:0];
        else if ([action isEqualToString:@"quote"])
            [strongSelf convertFocusedBlockToKind:TGArticleBlockKindQuote level:0];
        else if ([action isEqualToString:@"code"])
            [strongSelf convertFocusedBlockToKind:TGArticleBlockKindCode level:0];
        else
            [strongSelf convertFocusedBlockToKind:TGArticleBlockKindHeading level:[action intValue]];
    }];
}

- (void)presentListMenu
{
    NSArray *actions = @[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"RichText.Menu.List.None") action:@"none"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"RichText.Menu.List.Bullet") action:@"bullet"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"RichText.Menu.List.Numbered") action:@"numbered"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"RichText.Menu.List.Checklist") action:@"checklist"]
    ];
    __weak TGArticleEditorController *weakSelf = self;
    [self presentMenuWithActions:actions handler:^(NSString *action)
    {
        __strong TGArticleEditorController *strongSelf = weakSelf;
        TGArticleBlockKind kind = TGArticleBlockKindParagraph;
        if ([action isEqualToString:@"bullet"])
            kind = TGArticleBlockKindBulletItem;
        else if ([action isEqualToString:@"numbered"])
            kind = TGArticleBlockKindNumberedItem;
        else if ([action isEqualToString:@"checklist"])
            kind = TGArticleBlockKindCheckItem;
        [strongSelf convertFocusedBlockToKind:kind level:0];
    }];
}

- (void)convertFocusedBlockToKind:(TGArticleBlockKind)kind level:(int32_t)level
{
    TGArticleBlock *block = _focusedBlock;
    TGArticleBlockView *blockView = [self viewForBlock:block];
    if (blockView == nil)
        return;
    NSRange range = blockView.selectedRange;
    if (block.kind != kind || block.level != level)
    {
        [self recordUndoState];
        [self setKind:kind level:level ofBlock:block];
        [self splitBlockAtNewlines:block];
    }
    [self reloadBlocksFocusingOffset:range.location fromBlock:block];
}

- (void)setKind:(TGArticleBlockKind)kind level:(int32_t)level ofBlock:(TGArticleBlock *)block
{
    block.kind = kind;
    block.level = level;
    block.checked = false;
    if (![block supportsFormatting])
        [block clearFormatting];
}

- (void)splitBlockAtNewlines:(TGArticleBlock *)block
{
    TGArticleBlock *currentBlock = block;
    while (![currentBlock isMultiline])
    {
        NSRange newlineRange = [currentBlock.text rangeOfString:@"\n"];
        if (newlineRange.location == NSNotFound)
            return;
        TGArticleBlock *tail = [currentBlock splitAtIndex:newlineRange.location];
        [tail replaceCharactersInRange:NSMakeRange(0, newlineRange.length) withString:@"" format:nil];
        if (tail.kind == TGArticleBlockKindHeading)
            [self setKind:TGArticleBlockKindParagraph level:0 ofBlock:tail];
        [_blocks insertObject:tail atIndex:[_blocks indexOfObjectIdenticalTo:currentBlock] + 1];
        currentBlock = tail;
    }
}

- (void)reloadBlocksFocusingOffset:(NSUInteger)offset fromBlock:(TGArticleBlock *)block
{
    NSUInteger index = [_blocks indexOfObjectIdenticalTo:block];
    NSUInteger remainingOffset = offset;
    while (remainingOffset > ((TGArticleBlock *)_blocks[index]).text.length && index + 1 < _blocks.count)
    {
        remainingOffset -= ((TGArticleBlock *)_blocks[index]).text.length + 1;
        index++;
    }
    [self reloadBlocksFocusingBlock:_blocks[index] range:NSMakeRange(remainingOffset, 0)];
}

- (void)insertDivider
{
    [self insertStandaloneBlock:[TGArticleBlock blockWithKind:TGArticleBlockKindDivider]];
}

- (void)insertStandaloneBlock:(TGArticleBlock *)standaloneBlock
{
    NSUInteger index = [self indexOfContainerOfBlock:_focusedBlock];
    if (index == NSNotFound)
        index = _blocks.count - 1;
    [self recordUndoState];
    TGArticleBlock *nextBlock = _blocks[index];
    if (nextBlock.kind == TGArticleBlockKindParagraph && nextBlock.text.length == 0)
        [_blocks insertObject:standaloneBlock atIndex:index];
    else
    {
        nextBlock = [TGArticleBlock blockWithKind:TGArticleBlockKindParagraph];
        [_blocks insertObject:standaloneBlock atIndex:index + 1];
        [_blocks insertObject:nextBlock atIndex:index + 2];
    }
    [self reloadBlocksFocusingBlock:standaloneBlock.kind == TGArticleBlockKindTable ? standaloneBlock : nextBlock range:NSMakeRange(0, 0)];
}

- (void)removeStandaloneBlockAtIndex:(NSUInteger)index
{
    [self recordUndoState];
    [_blocks removeObjectAtIndex:index];
    [self ensureEditableBlock];
    [self focusTextNearIndex:index];
}

- (void)focusTextNearIndex:(NSUInteger)index
{
    NSUInteger focusedIndex = MIN(index, _blocks.count - 1);
    while (![(TGArticleBlock *)_blocks[focusedIndex] isText])
        focusedIndex++;
    TGArticleBlock *block = _blocks[focusedIndex];
    [self reloadBlocksFocusingBlock:block range:NSMakeRange(block.text.length, 0)];
}

- (void)tableItemPressed
{
    if ([self focusedCell] != nil)
    {
        [self presentTableMenu];
        return;
    }
    TGArticleBlock *block = [TGArticleBlock blockWithKind:TGArticleBlockKindTable];
    block.table = [[TGArticleTable alloc] initWithRowCount:TGArticleNewTableSide columnCount:TGArticleNewTableSide];
    [self insertStandaloneBlock:block];
}

- (void)presentTableMenu
{
    TGArticleBlock *content = _focusedBlock;
    TGArticleTable *table = ((TGArticleBlock *)_blocks[[self indexOfContainerOfBlock:content]]).table;
    NSArray *actions = @[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"RichText.Menu.Table.Copy") action:@"copy"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"RichText.Menu.Table.ConvertToText") action:@"text"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(table.compact ? @"RichText.Menu.Table.CompactOff" : @"RichText.Menu.Table.CompactOn") action:@"compact"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(table.bordered ? @"RichText.Menu.Table.BordersOff" : @"RichText.Menu.Table.BordersOn") action:@"borders"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"RichText.Menu.Table.Delete") action:@"delete" type:TGActionSheetActionTypeDestructive]
    ];
    __weak TGArticleEditorController *weakSelf = self;
    [self presentMenuWithActions:actions handler:^(NSString *action)
    {
        __strong TGArticleEditorController *strongSelf = weakSelf;
        [strongSelf performTableAction:action onTableWithCell:content];
    }];
}

- (void)performTableAction:(NSString *)action onTableWithCell:(TGArticleBlock *)content
{
    NSUInteger index = [self indexOfContainerOfBlock:content];
    if (index == NSNotFound)
        return;
    TGArticleBlock *tableBlock = _blocks[index];
    TGArticleTable *table = tableBlock.table;
    if ([action isEqualToString:@"copy"])
    {
        [UIPasteboard generalPasteboard].string = [TGArticleDocument textWithBlocks:@[tableBlock] entities:NULL];
        return;
    }
    if ([action isEqualToString:@"delete"])
    {
        [self removeStandaloneBlockAtIndex:index];
        return;
    }
    [self recordUndoState];
    if ([action isEqualToString:@"text"])
    {
        NSArray *rows = [table plainRows];
        [_blocks replaceObjectsInRange:NSMakeRange(index, 1) withObjectsFromArray:rows];
        for (TGArticleBlock *row in rows)
            [self splitBlockAtNewlines:row];
        [self reloadBlocksFocusingBlock:rows[0] range:NSMakeRange(0, 0)];
        return;
    }
    if ([action isEqualToString:@"compact"])
        table.compact = !table.compact;
    else if ([action isEqualToString:@"borders"])
        table.bordered = !table.bordered;
    [self reloadBlocksFocusingBlock:content range:[[self viewForBlock:content] selectedRange]];
}

- (void)presentLineMenuForCell:(TGArticleBlock *)content isColumn:(bool)isColumn
{
    NSUInteger index = [self indexOfContainerOfBlock:content];
    TGArticleTable *table = index == NSNotFound ? nil : ((TGArticleBlock *)_blocks[index]).table;
    TGArticleTableCell *cell = [table cellWithContent:content];
    if (cell == nil)
        return;
    NSArray *lineCells = isColumn ? [table cellsInColumnsOfCell:cell] : [table cellsInRowsOfCell:cell];
    bool highlighted = [self cellsAreHighlighted:lineCells];
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"RichText.TableMenu.Alignment") action:@"alignment"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(highlighted ? @"RichText.Menu.Table.HighlightOff" : @"RichText.Menu.Table.HighlightOn") action:@"highlight"]];
    if (isColumn ? [table canInsertColumn] : [table canInsertRow])
    {
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(isColumn ? @"RichText.Menu.Table.AddColumnLeft" : @"RichText.Menu.Table.AddRowAbove") action:@"addBefore"]];
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(isColumn ? @"RichText.Menu.Table.AddColumnRight" : @"RichText.Menu.Table.AddRowBelow") action:@"addAfter"]];
    }
    if ([table canMergeCell:cell horizontally:!isColumn])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"RichText.Menu.Table.MergeCells") action:@"merge"]];
    if ([cell isMerged])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"RichText.Menu.Table.SplitCell") action:@"split"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(isColumn ? @"RichText.Menu.Table.DeleteColumn" : @"RichText.Menu.Table.DeleteRow") action:@"delete" type:TGActionSheetActionTypeDestructive]];

    __weak TGArticleEditorController *weakSelf = self;
    [self presentMenuWithActions:actions handler:^(NSString *action)
    {
        __strong TGArticleEditorController *strongSelf = weakSelf;
        if ([action isEqualToString:@"alignment"])
            [strongSelf presentAlignmentMenuForCell:content isColumn:isColumn];
        else
            [strongSelf performLineAction:action onCell:content isColumn:isColumn];
    }];
}

- (void)presentAlignmentMenuForCell:(TGArticleBlock *)content isColumn:(bool)isColumn
{
    NSArray *actions = @[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"RichText.ButtonRowAlignLeft") action:@"left"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"RichText.ButtonRowAlignCenter") action:@"center"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"RichText.ButtonRowAlignRight") action:@"right"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"ArticleEditor.AlignTop") action:@"top"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"ArticleEditor.AlignMiddle") action:@"middle"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"ArticleEditor.AlignBottom") action:@"bottom"]
    ];
    __weak TGArticleEditorController *weakSelf = self;
    [self presentMenuWithActions:actions handler:^(NSString *action)
    {
        __strong TGArticleEditorController *strongSelf = weakSelf;
        [strongSelf performLineAction:action onCell:content isColumn:isColumn];
    }];
}

- (bool)cellsAreHighlighted:(NSArray *)cells
{
    for (TGArticleTableCell *cell in cells)
    {
        if (!cell.content.headerCell)
            return false;
    }
    return cells.count != 0;
}

- (void)performLineAction:(NSString *)action onCell:(TGArticleBlock *)content isColumn:(bool)isColumn
{
    NSUInteger index = [self indexOfContainerOfBlock:content];
    TGArticleTable *table = index == NSNotFound ? nil : ((TGArticleBlock *)_blocks[index]).table;
    TGArticleTableCell *cell = [table cellWithContent:content];
    if (cell == nil)
        return;
    if ([action isEqualToString:@"delete"] && (isColumn ? cell.colspan >= table.columnCount : cell.rowspan >= table.rowCount))
    {
        [self removeStandaloneBlockAtIndex:index];
        return;
    }
    [self recordUndoState];
    TGArticleTableCell *focusedCell = cell;
    if ([action isEqualToString:@"addBefore"] || [action isEqualToString:@"addAfter"])
    {
        bool after = [action isEqualToString:@"addAfter"];
        NSInteger row = cell.row;
        NSInteger column = cell.column;
        if (isColumn)
        {
            column += after ? cell.colspan : 0;
            [table insertColumnAtIndex:column];
        }
        else
        {
            row += after ? cell.rowspan : 0;
            [table insertRowAtIndex:row];
        }
        focusedCell = [table cellAtRow:row column:column];
    }
    else if ([action isEqualToString:@"delete"])
    {
        NSInteger row = cell.row;
        NSInteger column = cell.column;
        if (isColumn)
            [table deleteColumnsOfCell:cell];
        else
            [table deleteRowsOfCell:cell];
        focusedCell = [table cellAtRow:MIN(row, table.rowCount - 1) column:MIN(column, table.columnCount - 1)];
    }
    else if ([action isEqualToString:@"merge"])
        focusedCell = [table mergeCell:cell horizontally:!isColumn];
    else if ([action isEqualToString:@"split"])
        [table splitCell:cell];
    else
        [self applyAttribute:action toCells:isColumn ? [table cellsInColumnsOfCell:cell] : [table cellsInRowsOfCell:cell]];
    [self reloadBlocksFocusingBlock:focusedCell.content range:NSMakeRange(focusedCell.content.text.length, 0)];
}

- (void)applyAttribute:(NSString *)attribute toCells:(NSArray *)cells
{
    NSUInteger horizontalAlignment = [@[@"left", @"center", @"right"] indexOfObject:attribute];
    NSUInteger verticalAlignment = [@[@"top", @"middle", @"bottom"] indexOfObject:attribute];
    bool highlight = ![self cellsAreHighlighted:cells];
    for (TGArticleTableCell *cell in cells)
    {
        if (horizontalAlignment != NSNotFound)
            cell.content.alignment = (TGArticleTextAlignment)horizontalAlignment;
        else if (verticalAlignment != NSNotFound)
            cell.verticalAlignment = (TGArticleTableVerticalAlignment)verticalAlignment;
        else if ([attribute isEqualToString:@"highlight"])
            cell.content.headerCell = highlight;
    }
}

- (void)articleBlockView:(TGArticleBlockView *)__unused blockView pressedColumnHandleOfCell:(TGArticleBlock *)content
{
    [self presentLineMenuForCell:content isColumn:true];
}

- (void)articleBlockView:(TGArticleBlockView *)__unused blockView pressedRowHandleOfCell:(TGArticleBlock *)content
{
    [self presentLineMenuForCell:content isColumn:false];
}

- (void)pickMedia
{
    __weak TGArticleEditorController *weakSelf = self;
    [TGArticleMediaPicker presentFromController:self visualOnly:false completion:^(TGArticleMedia *media)
    {
        __strong TGArticleEditorController *strongSelf = weakSelf;
        if (strongSelf == nil)
        {
            [media removeLocalFile];
            return;
        }
        TGArticleBlock *block = [TGArticleBlock blockWithKind:TGArticleBlockKindMedia];
        block.medias = @[media];
        [strongSelf insertStandaloneBlock:block];
        [strongSelf registerMedia:media];
    }];
}

- (void)addMediaToBlock:(TGArticleBlock *)block
{
    __weak TGArticleEditorController *weakSelf = self;
    [TGArticleMediaPicker presentFromController:self visualOnly:true completion:^(TGArticleMedia *media)
    {
        __strong TGArticleEditorController *strongSelf = weakSelf;
        if (strongSelf == nil || [strongSelf indexOfContainerOfBlock:block] == NSNotFound)
        {
            [media removeLocalFile];
            return;
        }
        [strongSelf recordUndoState];
        block.medias = [block.medias arrayByAddingObject:media];
        [strongSelf reloadBlocks];
        [strongSelf contentChanged];
        [strongSelf registerMedia:media];
    }];
}

- (void)articleBlockView:(TGArticleBlockView *)blockView pressedMediaAtIndex:(NSUInteger)index
{
    TGArticleBlock *block = blockView.block;
    if (index >= block.medias.count)
        return;
    TGArticleMedia *media = block.medias[index];
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    if (media.failed)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.MessageDialogRetry") action:@"retry"]];
    if ([media isVisual])
    {
        if (block.medias.count < TGArticleAlbumLimit)
            [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"RichText.AddMediaTitle") action:@"add"]];
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(block.spoiler ? @"Attachment.DisableSpoiler" : @"Attachment.EnableSpoiler") action:@"spoiler"]];
    }
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Delete") action:@"delete" type:TGActionSheetActionTypeDestructive]];

    __weak TGArticleEditorController *weakSelf = self;
    [self presentMenuWithActions:actions handler:^(NSString *action)
    {
        __strong TGArticleEditorController *strongSelf = weakSelf;
        if ([action isEqualToString:@"retry"])
            [strongSelf uploadMedia:media];
        else if ([action isEqualToString:@"add"])
            [strongSelf addMediaToBlock:block];
        else if ([action isEqualToString:@"spoiler"])
            [strongSelf toggleSpoilerOfBlock:block];
        else
            [strongSelf removeMedia:media fromBlock:block];
    }];
}

- (void)toggleSpoilerOfBlock:(TGArticleBlock *)block
{
    if ([self indexOfContainerOfBlock:block] == NSNotFound)
        return;
    [self recordUndoState];
    block.spoiler = !block.spoiler;
    [self reloadBlocks];
    [self contentChanged];
}

- (void)removeMedia:(TGArticleMedia *)media fromBlock:(TGArticleBlock *)block
{
    NSUInteger index = [self indexOfContainerOfBlock:block];
    if (index == NSNotFound)
        return;
    if (block.medias.count <= 1)
    {
        [self removeStandaloneBlockAtIndex:index];
        return;
    }
    [self recordUndoState];
    NSMutableArray *medias = [[NSMutableArray alloc] initWithArray:block.medias];
    [medias removeObjectIdenticalTo:media];
    block.medias = medias;
    [self reloadBlocks];
    [self contentChanged];
}

- (NSRange)focusedFormulaRange
{
    TGArticleBlockView *blockView = [self viewForBlock:_focusedBlock];
    NSString *text = _focusedBlock.text;
    NSRange selectedRange = blockView.selectedRange;
    if (blockView == nil || text.length == 0 || selectedRange.length > 1 || (selectedRange.length == 0 && selectedRange.location == 0))
        return NSMakeRange(0, 0);
    NSUInteger index = MIN(text.length - 1, selectedRange.length == 1 ? selectedRange.location : selectedRange.location - 1);
    NSRange formulaRange = NSMakeRange(0, 0);
    if ([_focusedBlock formatAtIndex:index effectiveRange:&formulaRange].formula == nil)
        return NSMakeRange(0, 0);
    return [text characterAtIndex:index] == [TGArticleFormulaCharacter characterAtIndex:0] ? NSMakeRange(index, 1) : formulaRange;
}

- (void)formulaItemPressed
{
    TGArticleBlock *block = _focusedBlock;
    NSRange formulaRange = [self focusedFormulaRange];
    if (formulaRange.length != 0)
    {
        NSString *source = [block formatAtIndex:formulaRange.location effectiveRange:NULL].formula;
        if ([block.text characterAtIndex:formulaRange.location] != [TGArticleFormulaCharacter characterAtIndex:0])
            source = [block.text substringWithRange:formulaRange];
        [self editFormulaWithSource:source inRange:formulaRange ofBlock:block];
        return;
    }
    if (block == nil)
    {
        [self addStandaloneFormula];
        return;
    }
    NSRange selectedRange = [[self viewForBlock:block] selectedRange];
    if (block.kind == TGArticleBlockKindTableCell || block.kind == TGArticleBlockKindMedia)
    {
        [self editFormulaWithSource:nil inRange:selectedRange ofBlock:block];
        return;
    }
    NSArray *actions = @[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"RichText.MenuFormulaInline") action:@"inline"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"RichText.MenuFormulaStandalone") action:@"standalone"]
    ];
    __weak TGArticleEditorController *weakSelf = self;
    [self presentMenuWithActions:actions handler:^(NSString *action)
    {
        __strong TGArticleEditorController *strongSelf = weakSelf;
        if ([action isEqualToString:@"inline"])
            [strongSelf editFormulaWithSource:nil inRange:selectedRange ofBlock:block];
        else
            [strongSelf addStandaloneFormula];
    }];
}

- (void)presentFormulaEditorWithSource:(NSString *)source completion:(void (^)(NSString *source))completion
{
    TGArticleFormulaController *formulaController = [[TGArticleFormulaController alloc] initWithSource:source presentation:_presentation];
    formulaController.completion = completion;
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[formulaController]];
    if (TGIsPad())
    {
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
    }
    TGPresentViewController(self, navigationController, true, nil);
}

- (void)editFormulaWithSource:(NSString *)source inRange:(NSRange)range ofBlock:(TGArticleBlock *)block
{
    __weak TGArticleEditorController *weakSelf = self;
    [self presentFormulaEditorWithSource:source completion:^(NSString *newSource)
    {
        __strong TGArticleEditorController *strongSelf = weakSelf;
        if (strongSelf == nil || [strongSelf indexOfContainerOfBlock:block] == NSNotFound)
            return;
        [strongSelf recordUndoState];
        bool showsImage = iosMajorVersion() >= 7;
        NSString *string = showsImage ? TGArticleFormulaCharacter : [newSource stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
        [block replaceCharactersInRange:range withString:string format:[[TGArticleTextFormat plainFormat] formatWithFormula:newSource]];
        [[strongSelf viewForBlock:block] reloadText];
        [strongSelf reloadBlocksFocusingBlock:block range:NSMakeRange(range.location + string.length, 0)];
    }];
}

- (void)addStandaloneFormula
{
    __weak TGArticleEditorController *weakSelf = self;
    [self presentFormulaEditorWithSource:nil completion:^(NSString *source)
    {
        __strong TGArticleEditorController *strongSelf = weakSelf;
        TGArticleBlock *block = [TGArticleBlock blockWithKind:TGArticleBlockKindFormula];
        block.formula = source;
        [strongSelf insertStandaloneBlock:block];
    }];
}

- (void)articleBlockViewPressedFormula:(TGArticleBlockView *)blockView
{
    TGArticleBlock *block = blockView.block;
    NSArray *actions = @[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"RichText.FormulaEdit") action:@"edit"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Delete") action:@"delete" type:TGActionSheetActionTypeDestructive]
    ];
    __weak TGArticleEditorController *weakSelf = self;
    [self presentMenuWithActions:actions handler:^(NSString *action)
    {
        __strong TGArticleEditorController *strongSelf = weakSelf;
        NSUInteger index = strongSelf == nil ? NSNotFound : [strongSelf indexOfContainerOfBlock:block];
        if (index == NSNotFound)
            return;
        if ([action isEqualToString:@"delete"])
            [strongSelf removeStandaloneBlockAtIndex:index];
        else
            [strongSelf editStandaloneFormulaOfBlock:block];
    }];
}

- (void)editStandaloneFormulaOfBlock:(TGArticleBlock *)block
{
    __weak TGArticleEditorController *weakSelf = self;
    [self presentFormulaEditorWithSource:block.formula completion:^(NSString *source)
    {
        __strong TGArticleEditorController *strongSelf = weakSelf;
        if (strongSelf == nil || [strongSelf indexOfContainerOfBlock:block] == NSNotFound)
            return;
        [strongSelf recordUndoState];
        block.formula = source;
        [strongSelf reloadBlocks];
        [strongSelf contentChanged];
    }];
}

- (void)deleteFocusedBlock
{
    NSUInteger index = [self indexOfContainerOfBlock:_focusedBlock];
    if (index == NSNotFound)
        return;
    [self recordUndoState];
    [_blocks removeObjectAtIndex:index];
    [self ensureEditableBlock];
    [self focusTextNearIndex:index == 0 ? 0 : index - 1];
}

- (void)editLink
{
    TGArticleBlock *block = _focusedBlock;
    TGArticleBlockView *blockView = [self viewForBlock:block];
    if (blockView == nil || ![block supportsFormatting])
        return;
    NSRange selectedRange = blockView.selectedRange;
    NSRange linkRange = selectedRange;
    NSString *link = [self linkInRange:selectedRange effectiveRange:&linkRange];
    NSRange targetRange = selectedRange.length == 0 && link != nil ? linkRange : selectedRange;

    __weak TGArticleEditorController *weakSelf = self;
    [TGCustomAlertView presentTextInputAlertWithTitle:TGLocalized(@"RichText.LinkTitle") message:TGLocalized(@"RichText.LinkText") placeholder:@"https://" text:link keyboardType:UIKeyboardTypeURL cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"RichText.LinkSet") completionBlock:^(NSString *text)
    {
        __strong TGArticleEditorController *strongSelf = weakSelf;
        [strongSelf setLink:text inRange:targetRange ofBlock:block];
    }];
}

- (void)setLink:(NSString *)text inRange:(NSRange)range ofBlock:(TGArticleBlock *)block
{
    if ([self indexOfContainerOfBlock:block] == NSNotFound)
        return;
    NSString *link = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (link.length != 0 && [link rangeOfString:@":"].location == NSNotFound)
        link = [@"https://" stringByAppendingString:link];
    if (link.length == 0 && range.length == 0)
        return;
    [self recordUndoState];
    NSRange resultRange = range;
    if (range.length == 0)
    {
        [block replaceCharactersInRange:range withString:link format:[[TGArticleTextFormat plainFormat] formatWithLink:link]];
        resultRange = NSMakeRange(range.location, link.length);
    }
    else
    {
        [block setLink:link inRange:range];
        [[self viewForBlock:block] reloadText];
    }
    [self reloadBlocksFocusingBlock:block range:NSMakeRange(NSMaxRange(resultRange), 0)];
}

- (void)articleBlockViewWillChangeText:(TGArticleBlockView *)blockView
{
    NSTimeInterval time = CFAbsoluteTimeGetCurrent();
    if (_lastTypedBlock != blockView.block || time - _lastTypingTime > TGArticleTypingUndoInterval)
        [self recordUndoState];
    _lastTypedBlock = blockView.block;
    _lastTypingTime = time;
}

- (void)articleBlockViewDidChangeText:(TGArticleBlockView *)blockView
{
    TGArticleBlock *block = blockView.block;
    _focusedBlock = block;
    if (![block isMultiline] && [block.text rangeOfString:@"\n"].location != NSNotFound)
    {
        NSUInteger offset = blockView.selectedRange.location;
        [self splitBlockAtNewlines:block];
        [self reloadBlocksFocusingOffset:offset fromBlock:block];
        return;
    }
    [self layoutBlocks];
    [self scrollToCaret];
    [self contentChanged];
}

- (void)articleBlockViewDidChangeSelection:(TGArticleBlockView *)blockView
{
    if ([self viewForBlock:blockView.block] != blockView)
        return;
    if (_focusedBlock != blockView.block)
        _lastTypedBlock = nil;
    _focusedBlock = blockView.block;
    [self updateControls];
}

- (bool)articleBlockViewShouldInsertNewline:(TGArticleBlockView *)blockView range:(NSRange)range
{
    TGArticleBlock *block = blockView.block;
    NSUInteger index = [_blocks indexOfObjectIdenticalTo:block];
    if (index == NSNotFound)
        return block.kind == TGArticleBlockKindTableCell;
    _focusedBlock = block;
    if ([block isMultiline])
    {
        NSString *text = block.text;
        bool leavesBlock = range.length == 0 && range.location == text.length && [text hasSuffix:@"\n"];
        if (!leavesBlock)
            return true;
        [self recordUndoState];
        [block replaceCharactersInRange:NSMakeRange(text.length - 1, 1) withString:@"" format:nil];
        TGArticleBlock *nextBlock = [TGArticleBlock blockWithKind:TGArticleBlockKindParagraph];
        [_blocks insertObject:nextBlock atIndex:index + 1];
        [self reloadBlocksFocusingBlock:nextBlock range:NSMakeRange(0, 0)];
        return false;
    }
    [self recordUndoState];
    if ([block isListItem] && block.text.length == 0)
    {
        [self setKind:TGArticleBlockKindParagraph level:0 ofBlock:block];
        [self reloadBlocksFocusingBlock:block range:NSMakeRange(0, 0)];
        return false;
    }
    [block replaceCharactersInRange:range withString:@"" format:nil];
    TGArticleBlock *tail = [block splitAtIndex:range.location];
    if (tail.kind == TGArticleBlockKindHeading)
        [self setKind:TGArticleBlockKindParagraph level:0 ofBlock:tail];
    [_blocks insertObject:tail atIndex:index + 1];
    [self reloadBlocksFocusingBlock:tail range:NSMakeRange(0, 0)];
    return false;
}

- (void)articleBlockViewDeletedBackwardAtStart:(TGArticleBlockView *)blockView
{
    TGArticleBlock *block = blockView.block;
    NSUInteger index = [_blocks indexOfObjectIdenticalTo:block];
    if (index == NSNotFound || (index == 0 && block.kind == TGArticleBlockKindParagraph))
        return;
    _focusedBlock = block;
    if (block.kind == TGArticleBlockKindMedia)
    {
        if (block.text.length == 0)
            [self removeStandaloneBlockAtIndex:index];
        return;
    }
    [self recordUndoState];
    if (block.kind != TGArticleBlockKindParagraph)
    {
        [self setKind:TGArticleBlockKindParagraph level:0 ofBlock:block];
        [self splitBlockAtNewlines:block];
        [self reloadBlocksFocusingBlock:block range:NSMakeRange(0, 0)];
        return;
    }
    TGArticleBlock *previousBlock = _blocks[index - 1];
    if (previousBlock.kind == TGArticleBlockKindMedia || previousBlock.kind == TGArticleBlockKindTable)
    {
        if (block.text.length == 0 && index + 1 < _blocks.count)
            [_blocks removeObjectAtIndex:index];
        TGArticleBlock *targetBlock = previousBlock.kind == TGArticleBlockKindMedia ? previousBlock : ((TGArticleTableCell *)[previousBlock.table.cells lastObject]).content;
        [self reloadBlocksFocusingBlock:targetBlock range:NSMakeRange(targetBlock.text.length, 0)];
        return;
    }
    if ([previousBlock isStandalone])
    {
        [_blocks removeObjectAtIndex:index - 1];
        [self reloadBlocksFocusingBlock:block range:NSMakeRange(0, 0)];
        return;
    }
    NSUInteger caret = previousBlock.text.length;
    [previousBlock appendContentOfBlock:block];
    [_blocks removeObjectAtIndex:index];
    [self reloadBlocksFocusingBlock:previousBlock range:NSMakeRange(caret, 0)];
}

- (void)articleBlockViewToggledCheck:(TGArticleBlockView *)blockView
{
    [self recordUndoState];
    blockView.block.checked = !blockView.block.checked;
    [self updateBlockDecorations];
    [self contentChanged];
}

- (void)dismiss
{
    [self.view endEditing:true];
    if (iosMajorVersion() <= 4)
        [self.navigationController dismissModalViewControllerAnimated:true];
    else
        [self.navigationController dismissViewControllerAnimated:true completion:nil];
}

- (void)closePressed
{
    [self saveDraft];
    [self dismiss];
}

- (void)finishSending:(dispatch_block_t)send
{
    [TGArticleDocument saveDraft:nil forKey:_draftKey];
    _draftKey = nil;
    [self dismiss];
    send();
}

- (void)sendAsText
{
    NSArray *entities = nil;
    NSString *text = [TGArticleDocument textWithBlocks:_blocks entities:&entities];
    void (^sendText)(NSString *, NSArray *) = self.sendText;
    void (^sendMedia)(TGMediaAttachment *) = self.sendMedia;
    void (^sendLocation)(double, double) = self.sendLocation;
    NSArray *medias = [self mediasInBlocks];
    if ((text.length == 0 && medias.count == 0) || sendText == nil || sendMedia == nil || sendLocation == nil)
        return;
    [self finishSending:^
    {
        if (text.length != 0)
            sendText(text, entities);
        for (TGArticleMedia *media in medias)
        {
            if (media.kind == TGArticleMediaKindLocation)
                sendLocation(media.latitude, media.longitude);
            else
                sendMedia(media.attachment);
        }
    }];
}

- (void)sendPressed
{
    if ([TGArticleDocument blocksAreEmpty:_blocks] || ![self mediasAreReady])
        return;
    if (![TGArticleDocument blocksRequireRichMessage:_blocks])
    {
        [self sendAsText];
        return;
    }
    if (![TGDialogFilterSignals hasPremium])
    {
        __weak TGArticleEditorController *weakSelf = self;
        [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"RichText.RemoveFormattingTitle") message:TGLocalized(@"RichText.RemoveFormattingText") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"RichText.SendWithoutFormatting") completionBlock:^(bool okButtonPressed)
        {
            __strong TGArticleEditorController *strongSelf = weakSelf;
            if (okButtonPressed)
                [strongSelf sendAsText];
        }];
        return;
    }
    TGRichMessage *richMessage = [TGArticleDocument richMessageWithBlocks:_blocks];
    void (^sendRichMessage)(TGRichMessage *) = self.sendRichMessage;
    if (sendRichMessage == nil)
        return;
    [self finishSending:^
    {
        sendRichMessage(richMessage);
    }];
}

@end
