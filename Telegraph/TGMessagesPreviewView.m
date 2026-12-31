#import "TGMessagesPreviewView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/ASHandle.h"

#import "TGModernConversationViewLayout.h"
#import "TGModernConversationCollectionView.h"
#import "TGModernCollectionCell.h"
#import "TGModernViewStorage.h"
#import "TGModernViewContext.h"
#import "TGMessageModernConversationItem.h"
#import "TGPresentation.h"

static const int32_t TGMessagesPreviewFirstMessageId = 700000000;

@interface TGMessagesPreviewViewContext : TGModernViewContext

@property (nonatomic, strong) NSSet *selectedMessageIds;
@property (nonatomic, strong) NSDictionary *messageIdsByGroupedId;

@end

@implementation TGMessagesPreviewViewContext

- (bool)isMessageChecked:(int32_t)messageId peerId:(int64_t)__unused peerId
{
    return [_selectedMessageIds containsObject:@(messageId)];
}

- (bool)isGroupChecked:(int64_t)groupedId
{
    NSSet *groupMessageIds = _messageIdsByGroupedId[@(groupedId)];
    return groupMessageIds.count != 0 && [groupMessageIds isSubsetOfSet:_selectedMessageIds];
}

@end

@interface TGMessagesPreviewView () <PSUICollectionViewDataSource, PSUICollectionViewDelegate, ASWatcher>
{
    UIImageView *_wallpaperView;
    TGModernConversationViewLayout *_collectionLayout;
    TGModernConversationCollectionView *_collectionView;
    NSMutableSet *_registeredIdentifiers;
    TGModernViewStorage *_viewStorage;
    TGMessagesPreviewViewContext *_viewContext;
    
    NSArray *_messages;
    NSArray *_items;
    CGFloat _itemsWidth;
}

@property (nonatomic, strong) ASHandle *actionHandle;

@end

@implementation TGMessagesPreviewView

- (instancetype)initWithPresentation:(TGPresentation *)presentation conversation:(TGConversation *)conversation
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        self.clipsToBounds = true;
        _actionHandle = [[ASHandle alloc] initWithDelegate:self releaseOnMainThread:true];
        
        _wallpaperView = [[UIImageView alloc] init];
        _wallpaperView.contentMode = UIViewContentModeScaleAspectFill;
        _wallpaperView.clipsToBounds = true;
        [self addSubview:_wallpaperView];
        
        _viewContext = [[TGMessagesPreviewViewContext alloc] init];
        _viewContext.presentation = presentation;
        _viewContext.conversation = conversation;
        _viewContext.companionHandle = _actionHandle;
        _viewContext.outgoingMessagesAreAlwaysRead = true;
        _viewContext.canReplyToMessageId = ^bool(__unused int32_t messageId)
        {
            return false;
        };
        
        _registeredIdentifiers = [[NSMutableSet alloc] init];
        _viewStorage = [[TGModernViewStorage alloc] init];
        
        _collectionLayout = [[TGModernConversationViewLayout alloc] init];
        _collectionLayout.inhibitDateHeaders = true;
        _collectionLayout.viewStorage = _viewStorage;
        _collectionView = [[TGModernConversationCollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:_collectionLayout];
        if (iosMajorVersion() >= 11)
            _collectionView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        _collectionView.transform = CGAffineTransformMakeRotation((CGFloat)M_PI);
        _collectionView.backgroundColor = nil;
        _collectionView.opaque = false;
        _collectionView.scrollsToTop = false;
        _collectionView.dataSource = self;
        _collectionView.delegate = self;
        [_collectionView registerClass:[TGModernCollectionCell class] forCellWithReuseIdentifier:@"_empty"];
        [self addSubview:_collectionView];
    }
    return self;
}

- (void)dealloc
{
    [_actionHandle reset];
    _collectionView.dataSource = nil;
    _collectionView.delegate = nil;
    [self unbindItems];
}

- (void)setWallpaperImage:(UIImage *)wallpaperImage
{
    _wallpaperImage = wallpaperImage;
    _wallpaperView.image = wallpaperImage;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    UIView *result = [super hitTest:point withEvent:event];
    if (result == nil || (_viewContext.editing && [result isKindOfClass:[UIControl class]]))
        return result;
    return _collectionView;
}

- (void)unbindItems
{
    for (TGModernConversationItem *item in _items)
    {
        if (item.boundCell != nil)
            [item unbindCell:_viewStorage];
    }
}

- (CGFloat)contentHeight
{
    return _items.count == 0 ? 0.0f : _collectionView.contentSize.height;
}

- (bool)scrollsContent
{
    return self.contentHeight > self.bounds.size.height + FLT_EPSILON;
}

- (int32_t)messageIdAtIndex:(NSUInteger)index
{
    return TGMessagesPreviewFirstMessageId + (int32_t)index;
}

- (void)setMessages:(NSArray *)messages selectedIndexes:(NSIndexSet *)selectedIndexes
{
    NSMutableArray *previewMessages = [[NSMutableArray alloc] initWithCapacity:messages.count];
    NSMutableDictionary *messageIdsByGroupedId = [[NSMutableDictionary alloc] init];
    NSMutableSet *selectedMessageIds = [[NSMutableSet alloc] init];
    NSUInteger index = 0;
    for (TGMessage *message in messages)
    {
        TGMessage *previewMessage = [message copy];
        previewMessage.mid = [self messageIdAtIndex:index];
        [previewMessages addObject:previewMessage];
        
        NSNumber *messageId = @(previewMessage.mid);
        if ([selectedIndexes containsIndex:index])
            [selectedMessageIds addObject:messageId];
        if (previewMessage.groupedId != 0)
        {
            NSNumber *groupedId = @(previewMessage.groupedId);
            NSMutableSet *groupMessageIds = messageIdsByGroupedId[groupedId];
            if (groupMessageIds == nil)
            {
                groupMessageIds = [[NSMutableSet alloc] init];
                messageIdsByGroupedId[groupedId] = groupMessageIds;
            }
            [groupMessageIds addObject:messageId];
        }
        index++;
    }
    
    _messages = previewMessages;
    _viewContext.messageIdsByGroupedId = messageIdsByGroupedId;
    _viewContext.selectedMessageIds = selectedMessageIds;
    _viewContext.editing = selectedIndexes != nil && messages.count > 1;
    [self rebuildItems];
}

- (void)rebuildItems
{
    [self unbindItems];
    _itemsWidth = _collectionView.frame.size.width;
    if (_itemsWidth < FLT_EPSILON)
    {
        _items = nil;
        [_collectionView reloadData];
        return;
    }
    
    NSMutableArray *items = [[NSMutableArray alloc] initWithCapacity:_messages.count];
    for (TGMessage *message in [_messages reverseObjectEnumerator])
        [items addObject:[[TGMessageModernConversationItem alloc] initWithMessage:message context:_viewContext]];
    if (_prepareItems)
        _prepareItems(items);
    for (TGMessageModernConversationItem *item in items)
    {
        [item sizeForContainerSize:CGSizeMake(_itemsWidth, 0.0f) viewStorage:nil];
        [item updateEditingState:nil animationDelay:-1.0];
    }
    
    _items = items;
    [_collectionLayout invalidateLayout];
    [_collectionView reloadData];
    [_collectionView layoutSubviews];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    _wallpaperView.frame = self.bounds;
    if (!CGSizeEqualToSize(_collectionView.bounds.size, self.bounds.size))
    {
        _collectionView.bounds = CGRectMake(0.0f, 0.0f, self.bounds.size.width, self.bounds.size.height);
        _collectionView.center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    }
    if (_messages.count != 0 && fabs(_collectionView.bounds.size.width - _itemsWidth) > FLT_EPSILON)
        [self rebuildItems];
    _collectionView.scrollEnabled = self.scrollsContent;
}

- (NSInteger)numberOfSectionsInCollectionView:(PSUICollectionView *)__unused collectionView
{
    return 1;
}

- (NSInteger)collectionView:(PSUICollectionView *)__unused collectionView numberOfItemsInSection:(NSInteger)__unused section
{
    return _items.count;
}

- (NSArray *)items
{
    return _items;
}

- (PSUICollectionViewCell *)collectionView:(PSUICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath
{
    if (indexPath.row >= (NSInteger)_items.count)
        return [collectionView dequeueReusableCellWithReuseIdentifier:@"_empty" forIndexPath:indexPath];
    
    TGModernConversationItem *item = _items[indexPath.row];
    TGModernCollectionCell *cell = [item dequeueCollectionCell:collectionView registeredIdentifiers:_registeredIdentifiers forIndexPath:indexPath];
    if (cell.boundItem != nil)
        [(TGModernConversationItem *)cell.boundItem unbindCell:_viewStorage];
    if (item.boundCell != nil)
        [item unbindCell:_viewStorage];
    [item bindCell:cell viewStorage:_viewStorage];
    return cell;
}

- (void)updateCheckedItems
{
    for (TGMessageModernConversationItem *item in _items)
        [item updateEditingState:_viewStorage animationDelay:-1.0];
}

- (void)setMessageIds:(NSSet *)messageIds selected:(bool)selected
{
    NSMutableSet *selectedMessageIds = [[NSMutableSet alloc] initWithSet:_viewContext.selectedMessageIds];
    if (selected)
        [selectedMessageIds unionSet:messageIds];
    else
        [selectedMessageIds minusSet:messageIds];
    
    if (selectedMessageIds.count != 0)
        _viewContext.selectedMessageIds = selectedMessageIds;
    [self updateCheckedItems];
    if (selectedMessageIds.count == 0 || _selectionChanged == nil)
        return;
    
    NSMutableIndexSet *selectedIndexes = [[NSMutableIndexSet alloc] init];
    for (NSUInteger index = 0; index < _messages.count; index++)
    {
        if ([selectedMessageIds containsObject:@([self messageIdAtIndex:index])])
            [selectedIndexes addIndex:index];
    }
    _selectionChanged(selectedIndexes);
}

- (void)actionStageActionRequested:(NSString *)action options:(id)options
{
    if (!_viewContext.editing || ![options isKindOfClass:[NSDictionary class]])
        return;
    
    NSSet *messageIds = nil;
    NSNumber *groupedId = options[@"groupedId"];
    if (groupedId != nil && [groupedId longLongValue] != 0)
        messageIds = _viewContext.messageIdsByGroupedId[groupedId];
    else if (options[@"mid"] != nil)
        messageIds = [NSSet setWithObject:options[@"mid"]];
    if (messageIds.count == 0)
        return;
    
    if ([action isEqualToString:@"messageSelectionRequested"])
        [self setMessageIds:messageIds selected:![messageIds isSubsetOfSet:_viewContext.selectedMessageIds]];
    else if ([action isEqualToString:@"messageSelectionChanged"] || [action isEqualToString:@"messageGroupSelectionChanged"])
        [self setMessageIds:messageIds selected:[options[@"selected"] boolValue]];
}

@end
