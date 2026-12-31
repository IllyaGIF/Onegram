#import "TGStickerSetEditController.h"

#import "../submodules/LegacyComponents/LegacyComponents/ActionStage.h"
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGButtonCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGCustomActionSheet.h"
#import "TGCustomAlertView.h"
#import "TGHeaderCollectionItem.h"
#import "TGNoticeToast.h"
#import "TGPresentation.h"
#import "TGStickerChoiceController.h"
#import "TGStickerCreationController.h"
#import "TGStickerCreationSignals.h"
#import "TGStickerPackCollectionItem.h"
#import "TGStickerSetSignals.h"
#import "TGStickersSignals.h"
#import "TGTelegraph.h"
#import "TGVariantCollectionItem.h"

static const NSUInteger TGStickerSetTitleMaxLength = 64;

@interface TGStickerSetEditController ()
{
    TGStickerSetContent *_content;
    NSArray *_serverOrder;
    TGCollectionMenuSection *_stickersSection;
    SMetaDisposable *_moveDisposable;
    bool _moving;
}

@end

@implementation TGStickerSetEditController

+ (void)presentWithContent:(TGStickerSetContent *)content fromController:(UIViewController *)parentController
{
    TGStickerSetEditController *controller = [[TGStickerSetEditController alloc] initWithContent:content];
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[controller]];
    if (TGIsPad())
    {
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
    }
    [parentController presentViewController:navigationController animated:true completion:nil];
}

- (instancetype)initWithContent:(TGStickerSetContent *)content
{
    self = [super init];
    if (self != nil)
    {
        _content = content;
        _serverOrder = content.documents;
        _moveDisposable = [[SMetaDisposable alloc] init];
        self.title = TGLocalized(@"StickerPack.EditStickers");
        [self updateBarButtons];
    }
    return self;
}

- (void)dealloc
{
    [_moveDisposable dispose];
}

- (SSignal *)contentSignal
{
    return nil;
}

- (void)updateBarButtons
{
    if (self.enableItemReorderingGestures)
    {
        [self setLeftBarButtonItem:nil animated:false];
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(reorderDonePressed)] animated:false];
        return;
    }
    [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Close") style:UIBarButtonItemStylePlain target:self action:@selector(closePressed)] animated:false];
    UIBarButtonItem *editItem = _content.documents.count == 0 ? nil : [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Edit") style:UIBarButtonItemStylePlain target:self action:@selector(reorderPressed)];
    [self setRightBarButtonItem:editItem animated:false];
}

- (void)closePressed
{
    [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
}

- (void)reorderPressed
{
    self.enableItemReorderingGestures = true;
    [self enterEditingMode:true];
    [self updateBarButtons];
}

- (void)reorderDonePressed
{
    self.enableItemReorderingGestures = false;
    [self leaveEditingMode:true];
    [self updateBarButtons];
}

- (NSArray *)contentSections
{
    TGVariantCollectionItem *nameItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"StickerPack.EditName") variant:_content.title action:@selector(namePressed)];
    nameItem.deselectAutomatically = true;

    TGButtonCollectionItem *addItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"StickerPack.AddSticker") action:@selector(addStickerPressed)];
    addItem.deselectAutomatically = true;

    NSMutableArray *stickerItems = [[NSMutableArray alloc] init];
    [stickerItems addObject:addItem];
    for (TGDocumentMediaAttachment *document in _content.documents)
        [stickerItems addObject:[self itemForSticker:document]];

    TGButtonCollectionItem *deleteItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"StickerPack.Delete.Title") action:@selector(deleteSetPressed)];
    deleteItem.titleColor = self.presentation.pallete.collectionMenuDestructiveColor;
    deleteItem.deselectAutomatically = true;

    TGCommentCollectionItem *infoItem = [[TGCommentCollectionItem alloc] init];
    [infoItem setFormattedText:[TGLocalized(@"StickerPack.EditInfo") stringByReplacingOccurrencesOfString:@"]()" withString:@"]"]];
    __weak TGStickerSetEditController *weakSelf = self;
    infoItem.action = ^
    {
        __strong TGStickerSetEditController *strongSelf = weakSelf;
        [strongSelf openStickersBot];
    };

    NSString *stickersHeader = [[NSString alloc] initWithFormat:TGLocalized([TGStringUtils integerValueFormat:@"StickerPack.StickerCount_" value:_content.documents.count]), [[NSString alloc] initWithFormat:@"%d", (int)_content.documents.count]];
    _stickersSection = [self sectionWithHeader:stickersHeader items:stickerItems comment:nil];
    return @[
        [self sectionWithHeader:nil items:@[nameItem] comment:nil],
        _stickersSection,
        [self sectionWithHeader:nil items:@[deleteItem, infoItem] comment:nil]
    ];
}

- (TGStickerPackCollectionItem *)itemForSticker:(TGDocumentMediaAttachment *)document
{
    TGStickerPackIdReference *itemReference = [[TGStickerPackIdReference alloc] initWithPackId:document.documentId packAccessHash:document.accessHash shortName:@"sticker"];
    TGStickerPack *singleStickerPack = [[TGStickerPack alloc] initWithPackReference:itemReference title:[_content emojiForDocument:document] stickerAssociations:@[] documents:@[document] packHash:0 hidden:false isMask:false isFeatured:false installedDate:0];
    TGStickerPackCollectionItem *item = [[TGStickerPackCollectionItem alloc] initWithStickerPack:singleStickerPack];
    item.hidesStickerCount = true;
    item.enableEditing = true;
    item.deselectAutomatically = true;
    __weak TGStickerSetEditController *weakSelf = self;
    item.canBeMovedToSectionAtIndex = ^bool(NSUInteger sectionIndex, NSUInteger index)
    {
        __strong TGStickerSetEditController *strongSelf = weakSelf;
        if (strongSelf == nil || sectionIndex >= strongSelf.menuSections.sections.count)
            return false;
        TGCollectionMenuSection *section = strongSelf.menuSections.sections[sectionIndex];
        return section == strongSelf->_stickersSection && index < section.items.count && [section.items[index] isKindOfClass:[TGStickerPackCollectionItem class]];
    };
    item.deleteStickerPack = ^
    {
        __strong TGStickerSetEditController *strongSelf = weakSelf;
        [strongSelf confirmDeletingSticker:document];
    };
    item.previewStickerPack = ^
    {
        __strong TGStickerSetEditController *strongSelf = weakSelf;
        [strongSelf stickerPressed:document];
    };
    return item;
}

- (void)applyUpdatedContent:(TGStickerSetContent *)content
{
    if (content == nil)
        return;
    _content = content;
    _serverOrder = content.documents;
    [self rebuildSections];
    [self updateBarButtons];
}

- (void)performUpdate:(SSignal *)signal successText:(NSString *)successText
{
    if (_moving)
        return;
    __weak TGStickerSetEditController *weakSelf = self;
    [self performRequest:signal completion:^(TGStickerSetContent *content)
    {
        __strong TGStickerSetEditController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf applyUpdatedContent:content];
        if (successText.length != 0)
            [TGNoticeToast presentText:successText controller:strongSelf];
    }];
}

- (NSString *)textForErrorType:(NSString *)errorType
{
    if ([errorType isEqualToString:@"STICKERS_TOO_MUCH"])
        return TGLocalized(@"StickerCreation.ErrorTooMany");
    if ([errorType isEqualToString:@"STICKER_EMOJI_INVALID"])
        return TGLocalized(@"StickerCreation.ErrorEmoji");
    return [super textForErrorType:errorType];
}

- (void)openStickersBot
{
    [self.presentingViewController dismissViewControllerAnimated:true completion:^
    {
        NSString *username = @"stickers";
        [ActionStageInstance() requestActor:[[NSString alloc] initWithFormat:@"/resolveDomain/(%@)", username] options:@{@"domain": username} flags:0 watcher:TGTelegraphInstance];
    }];
}

- (void)namePressed
{
    __weak TGStickerSetEditController *weakSelf = self;
    [TGCustomAlertView presentTextInputAlertWithTitle:TGLocalized(@"StickerPack.EditName.Title") message:TGLocalized(@"StickerPack.EditName.Text") placeholder:TGLocalized(@"ImportStickerPack.NamePlaceholder") text:_content.title keyboardType:UIKeyboardTypeDefault cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.Done") completionBlock:^(NSString *text)
    {
        __strong TGStickerSetEditController *strongSelf = weakSelf;
        [strongSelf renameTo:text];
    }];
}

- (void)renameTo:(NSString *)text
{
    NSString *title = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (title.length > TGStickerSetTitleMaxLength)
        title = [title substringToIndex:[title rangeOfComposedCharacterSequenceAtIndex:TGStickerSetTitleMaxLength].location];
    if (title.length == 0 || [title isEqualToString:_content.title])
        return;
    [self performUpdate:[TGStickerSetSignals renameSet:_content.reference title:title] successText:nil];
}

- (void)presentActions:(NSArray *)actions title:(NSString *)title handler:(void (^)(NSString *action))handler
{
    NSMutableArray *allActions = [[NSMutableArray alloc] initWithArray:actions];
    [allActions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    [[[TGCustomActionSheet alloc] initWithTitle:title actions:allActions actionBlock:^(__unused id target, NSString *action)
    {
        if (![action isEqualToString:@"cancel"])
            handler(action);
    } target:self] showInView:self.view];
}

- (void)addStickerPressed
{
    __weak TGStickerSetEditController *weakSelf = self;
    [self presentActions:@[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"StickerPack.CreateNew") action:@"new"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"StickerPack.AddExisting") action:@"existing"]
    ] title:nil handler:^(NSString *action)
    {
        __strong TGStickerSetEditController *strongSelf = weakSelf;
        if ([action isEqualToString:@"new"])
            [strongSelf createSticker];
        else
            [strongSelf chooseExistingSticker];
    }];
}

- (void)createSticker
{
    TGStickerPackIdReference *reference = _content.reference;
    __weak TGStickerSetEditController *weakSelf = self;
    [TGStickerCreationController presentFromController:self sourceView:self.view emoji:nil saveTitle:TGLocalized(@"StickerPack.AddSticker") saveSticker:^SSignal *(TGDocumentMediaAttachment *document, NSString *emoji)
    {
        return [TGStickerSetSignals addSticker:document emoji:emoji toSet:reference];
    } saved:^(TGStickerSetContent *content)
    {
        __strong TGStickerSetEditController *strongSelf = weakSelf;
        [strongSelf applyUpdatedContent:content];
    }];
}

- (void)chooseExistingSticker
{
    TGStickerChoiceController *controller = [[TGStickerChoiceController alloc] initWithExcludedPack:_content.reference];
    __weak TGStickerSetEditController *weakSelf = self;
    controller.stickerChosen = ^(TGDocumentMediaAttachment *document, NSString *emoji)
    {
        __strong TGStickerSetEditController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        NSString *plainTitle = strongSelf->_content.title;
        NSString *successText = [[[NSString alloc] initWithFormat:TGLocalized(@"StickerPack.StickerAdded"), plainTitle] stringByReplacingOccurrencesOfString:@"**" withString:@""];
        [strongSelf performUpdate:[TGStickerSetSignals addSticker:document emoji:emoji toSet:strongSelf->_content.reference] successText:successText];
    };
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[controller]];
    if (TGIsPad())
    {
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
    }
    [self presentViewController:navigationController animated:true completion:nil];
}

- (void)stickerPressed:(TGDocumentMediaAttachment *)document
{
    if (self.enableItemReorderingGestures)
        return;
    __weak TGStickerSetEditController *weakSelf = self;
    [self presentActions:@[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"StickerSet.ChangeEmoji") action:@"emoji"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"StickerSet.ReplaceSticker") action:@"replace"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Stickers.Reorder") action:@"reorder"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Stickers.Delete") action:@"delete" type:TGActionSheetActionTypeDestructive]
    ] title:[_content emojiForDocument:document] handler:^(NSString *action)
    {
        __strong TGStickerSetEditController *strongSelf = weakSelf;
        if ([action isEqualToString:@"emoji"])
            [strongSelf changeEmojiOfSticker:document];
        else if ([action isEqualToString:@"replace"])
            [strongSelf replaceSticker:document];
        else if ([action isEqualToString:@"reorder"])
            [strongSelf reorderPressed];
        else if ([action isEqualToString:@"delete"])
            [strongSelf confirmDeletingSticker:document];
    }];
}

- (void)changeEmojiOfSticker:(TGDocumentMediaAttachment *)document
{
    NSString *currentEmoji = [_content emojiForDocument:document];
    __weak TGStickerSetEditController *weakSelf = self;
    [TGCustomAlertView presentTextInputAlertWithTitle:TGLocalized(@"StickerSet.ChangeEmoji") message:TGLocalized(@"StickerSet.ChangeEmojiText") placeholder:TGLocalized(@"StickerCreation.EmojiPlaceholder") text:currentEmoji keyboardType:UIKeyboardTypeDefault cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.Done") completionBlock:^(NSString *text)
    {
        __strong TGStickerSetEditController *strongSelf = weakSelf;
        NSString *emoji = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (strongSelf == nil || emoji.length == 0 || [emoji isEqualToString:currentEmoji])
            return;
        [strongSelf performUpdate:[TGStickerSetSignals changeEmoji:emoji ofSticker:document] successText:TGLocalized(@"StickerPack.StickerUpdated")];
    }];
}

- (void)replaceSticker:(TGDocumentMediaAttachment *)document
{
    __weak TGStickerSetEditController *weakSelf = self;
    [TGStickerCreationController presentFromController:self sourceView:self.view emoji:[_content emojiForDocument:document] saveTitle:TGLocalized(@"StickerSet.ReplaceSticker") saveSticker:^SSignal *(TGDocumentMediaAttachment *replacement, NSString *emoji)
    {
        return [TGStickerSetSignals replaceSticker:document withSticker:replacement emoji:emoji];
    } saved:^(TGStickerSetContent *content)
    {
        __strong TGStickerSetEditController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf applyUpdatedContent:content];
        [TGNoticeToast presentText:TGLocalized(@"StickerPack.StickerUpdated") controller:strongSelf];
    }];
}

- (void)confirmDeletingSticker:(TGDocumentMediaAttachment *)document
{
    __weak TGStickerSetEditController *weakSelf = self;
    [self presentActions:@[[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Stickers.Delete.ForEveryone") action:@"delete" type:TGActionSheetActionTypeDestructive]] title:[_content emojiForDocument:document] handler:^(__unused NSString *action)
    {
        __strong TGStickerSetEditController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if (strongSelf->_content.documents.count <= 1)
            [strongSelf confirmDeletingSet];
        else
            [strongSelf performUpdate:[TGStickerSetSignals removeSticker:document] successText:nil];
    }];
}

- (void)deleteSetPressed
{
    if (![TGStickersSignals isStickerPackInstalled:_content.reference])
    {
        [self confirmDeletingSet];
        return;
    }
    __weak TGStickerSetEditController *weakSelf = self;
    [self presentActions:@[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"StickerPack.Delete.DeleteForEveyone") action:@"everyone" type:TGActionSheetActionTypeDestructive],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"StickerPack.Delete.RemoveForMe") action:@"me"]
    ] title:nil handler:^(NSString *action)
    {
        __strong TGStickerSetEditController *strongSelf = weakSelf;
        if ([action isEqualToString:@"everyone"])
            [strongSelf confirmDeletingSet];
        else
            [strongSelf removeSetForMe];
    }];
}

- (void)confirmDeletingSet
{
    __weak TGStickerSetEditController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"StickerPack.Delete.Title") message:TGLocalized(@"StickerPack.Delete.Text") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"StickerPack.Delete.Delete") destructive:true completionBlock:^(bool okButtonPressed)
    {
        __strong TGStickerSetEditController *strongSelf = weakSelf;
        if (strongSelf == nil || !okButtonPressed)
            return;
        [strongSelf performRequest:[TGStickerSetSignals deleteSet:strongSelf->_content.reference] completion:^(__unused id result)
        {
            __strong TGStickerSetEditController *innerSelf = weakSelf;
            [innerSelf closePressed];
        }];
    } disableKeyboardWorkaround:false];
}

- (void)removeSetForMe
{
    [[TGStickersSignals removeStickerPack:_content.reference hintArchived:false] startWithNext:nil];
    [self closePressed];
}

- (NSArray *)displayedOrder
{
    NSMutableDictionary *documentsById = [[NSMutableDictionary alloc] init];
    for (TGDocumentMediaAttachment *document in _content.documents)
        documentsById[@(document.documentId)] = document;
    NSMutableArray *order = [[NSMutableArray alloc] init];
    for (TGStickerPackCollectionItem *item in _stickersSection.items)
    {
        if (![item isKindOfClass:[TGStickerPackCollectionItem class]])
            continue;
        TGDocumentMediaAttachment *document = documentsById[@(((TGStickerPackIdReference *)item.stickerPack.packReference).packId)];
        if (document != nil)
            [order addObject:document];
    }
    return order;
}

- (void)collectionView:(PSUICollectionView *)__unused collectionView itemAtIndexPath:(NSIndexPath *)__unused fromIndexPath didMoveToIndexPath:(NSIndexPath *)__unused toIndexPath
{
    [self sendNextMove];
}

- (void)sendNextMove
{
    if (_moving)
        return;
    NSArray *displayedOrder = [self displayedOrder];
    if (displayedOrder.count != _serverOrder.count)
        return;
    NSUInteger position = 0;
    while (position < displayedOrder.count && ((TGDocumentMediaAttachment *)displayedOrder[position]).documentId == ((TGDocumentMediaAttachment *)_serverOrder[position]).documentId)
        position++;
    if (position == displayedOrder.count)
        return;

    TGDocumentMediaAttachment *movedDocument = displayedOrder[position];
    NSUInteger currentPosition = [self indexOfDocument:movedDocument inOrder:_serverOrder];
    if (currentPosition == NSNotFound)
        return;
    TGDocumentMediaAttachment *displacedDocument = _serverOrder[position];
    if (currentPosition == position + 1)
    {
        NSUInteger displacedPosition = [self indexOfDocument:displacedDocument inOrder:displayedOrder];
        if (displacedPosition != NSNotFound && displacedPosition > position + 1)
        {
            movedDocument = displacedDocument;
            currentPosition = position;
            position = displacedPosition;
        }
    }
    NSMutableArray *updatedOrder = [[NSMutableArray alloc] initWithArray:_serverOrder];
    TGDocumentMediaAttachment *serverDocument = updatedOrder[currentPosition];
    [updatedOrder removeObjectAtIndex:currentPosition];
    [updatedOrder insertObject:serverDocument atIndex:position];

    _moving = true;
    __weak TGStickerSetEditController *weakSelf = self;
    [_moveDisposable setDisposable:[[[TGStickerSetSignals moveSticker:movedDocument toPosition:position] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(id error)
    {
        __strong TGStickerSetEditController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_moving = false;
        [strongSelf rebuildSections];
        [strongSelf presentErrorType:[TGStickerCreationSignals errorTypeForError:error]];
    } completed:^
    {
        __strong TGStickerSetEditController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_moving = false;
        strongSelf->_serverOrder = updatedOrder;
        [strongSelf->_content applyDocumentOrder:updatedOrder];
        [strongSelf sendNextMove];
    }]];
}

- (NSUInteger)indexOfDocument:(TGDocumentMediaAttachment *)document inOrder:(NSArray *)order
{
    return [order indexOfObjectPassingTest:^BOOL(TGDocumentMediaAttachment *candidate, __unused NSUInteger index, __unused BOOL *stop)
    {
        return candidate.documentId == document.documentId;
    }];
}

@end
