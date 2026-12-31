#import "TGTodoMediaAttachment.h"

#import "TGFormattedCaption.h"
#import "TGStoryItem.h"
#import "TGTLDynamic.h"

static TGTLDynamicObject *TGTodoTextObject(NSString *text, NSArray *entities)
{
    return [TGTLDynamicObject objectWithConstructor:@"textWithEntities" fields:@{@"text": text ?: @"", @"entities": [TGFormattedCaption inputObjectsForEntities:entities] ?: @[]}];
}

@implementation TGTodoItem

- (instancetype)initWithItemId:(int32_t)itemId text:(NSString *)text entities:(NSArray *)entities
{
    self = [super init];
    if (self != nil)
    {
        _itemId = itemId;
        _text = [text copy] ?: @"";
        _entities = [entities copy];
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    return [self initWithItemId:[coder decodeInt32ForKey:@"id"] text:[coder decodeObjectForKey:@"text"] entities:[coder decodeObjectForKey:@"entities"]];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInt32:_itemId forKey:@"id"];
    [coder encodeObject:_text forKey:@"text"];
    [coder encodeObject:_entities forKey:@"entities"];
}

- (NSUInteger)hash
{
    return (NSUInteger)_itemId;
}

- (BOOL)isEqual:(id)object
{
    if (![object isKindOfClass:[TGTodoItem class]])
        return false;
    TGTodoItem *other = object;
    return _itemId == other->_itemId && [_text isEqualToString:other->_text] && (_entities.count == 0 ? other->_entities.count == 0 : [_entities isEqualToArray:other->_entities]);
}

- (TGTLDynamicObject *)telegraphObject
{
    return [TGTLDynamicObject objectWithConstructor:@"todoItem" fields:@{@"id": @(_itemId), @"title": TGTodoTextObject(_text, _entities)}];
}

@end

@implementation TGTodoCompletion

- (instancetype)initWithItemId:(int32_t)itemId date:(int32_t)date peerId:(int64_t)peerId
{
    self = [super init];
    if (self != nil)
    {
        _itemId = itemId;
        _date = date;
        _peerId = peerId;
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    return [self initWithItemId:[coder decodeInt32ForKey:@"id"] date:[coder decodeInt32ForKey:@"date"] peerId:[coder decodeInt64ForKey:@"peerId"]];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInt32:_itemId forKey:@"id"];
    [coder encodeInt32:_date forKey:@"date"];
    [coder encodeInt64:_peerId forKey:@"peerId"];
}

- (NSUInteger)hash
{
    return (NSUInteger)_itemId;
}

- (BOOL)isEqual:(id)object
{
    if (![object isKindOfClass:[TGTodoCompletion class]])
        return false;
    TGTodoCompletion *other = object;
    return _itemId == other->_itemId && _date == other->_date && _peerId == other->_peerId;
}

@end

@implementation TGTodoMediaAttachment

- (instancetype)init
{
    self = [super init];
    if (self != nil)
        self.type = TGTodoMediaAttachmentType;
    return self;
}

- (instancetype)initWithTitle:(NSString *)title titleEntities:(NSArray *)titleEntities items:(NSArray *)items completions:(NSArray *)completions othersCanAppend:(bool)othersCanAppend othersCanComplete:(bool)othersCanComplete
{
    self = [self init];
    if (self != nil)
    {
        _title = [title copy] ?: @"";
        _titleEntities = [titleEntities copy];
        _items = [items copy] ?: @[];
        _completions = [completions copy] ?: @[];
        _othersCanAppend = othersCanAppend;
        _othersCanComplete = othersCanComplete;
    }
    return self;
}

- (instancetype)initWithTelegraphObject:(TGTLDynamicObject *)object
{
    TGTLDynamicObject *list = [object objectField:@"todo"];
    TGTLDynamicObject *title = [list objectField:@"title"];
    NSMutableArray *items = [[NSMutableArray alloc] init];
    for (TGTLDynamicObject *item in [list arrayField:@"list"])
    {
        TGTLDynamicObject *itemTitle = [item objectField:@"title"];
        [items addObject:[[TGTodoItem alloc] initWithItemId:[item int32Field:@"id"] text:[itemTitle stringField:@"text"] entities:[TGFormattedCaption entitiesFromServerObjects:[itemTitle arrayField:@"entities"]]]];
    }
    NSMutableArray *completions = [[NSMutableArray alloc] init];
    for (TGTLDynamicObject *completion in [object arrayField:@"completions"])
        [completions addObject:[[TGTodoCompletion alloc] initWithItemId:[completion int32Field:@"id"] date:[completion int32Field:@"date"] peerId:TGStoryPeerIdFromObject([completion objectField:@"completed_by"])]];
    return [self initWithTitle:[title stringField:@"text"] titleEntities:[TGFormattedCaption entitiesFromServerObjects:[title arrayField:@"entities"]] items:items completions:completions othersCanAppend:[list flag:@"others_can_append"] othersCanComplete:[list flag:@"others_can_complete"]];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    return [self initWithTitle:[coder decodeObjectForKey:@"title"] titleEntities:[coder decodeObjectForKey:@"titleEntities"] items:[coder decodeObjectForKey:@"items"] completions:[coder decodeObjectForKey:@"completions"] othersCanAppend:[coder decodeBoolForKey:@"canAppend"] othersCanComplete:[coder decodeBoolForKey:@"canComplete"]];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_title forKey:@"title"];
    [coder encodeObject:_titleEntities forKey:@"titleEntities"];
    [coder encodeObject:_items forKey:@"items"];
    [coder encodeObject:_completions forKey:@"completions"];
    [coder encodeBool:_othersCanAppend forKey:@"canAppend"];
    [coder encodeBool:_othersCanComplete forKey:@"canComplete"];
}

- (NSUInteger)hash
{
    return [_title hash] ^ _items.count;
}

- (BOOL)isEqual:(id)object
{
    if (![object isKindOfClass:[TGTodoMediaAttachment class]])
        return false;
    TGTodoMediaAttachment *other = object;
    return _othersCanAppend == other->_othersCanAppend && _othersCanComplete == other->_othersCanComplete && [_title isEqualToString:other->_title] && [_items isEqualToArray:other->_items] && [_completions isEqualToArray:other->_completions];
}

- (NSString *)previewText
{
    return [@"☑️ " stringByAppendingString:_title];
}

- (NSString *)chatListTextWithAttachments:(NSArray *)__unused attachments isChannelGroup:(bool)__unused isChannelGroup
{
    return _title;
}

- (TGTodoItem *)itemWithId:(int32_t)itemId
{
    for (TGTodoItem *item in _items)
    {
        if (item.itemId == itemId)
            return item;
    }
    return nil;
}

- (TGTodoCompletion *)completionForItemId:(int32_t)itemId
{
    for (TGTodoCompletion *completion in _completions)
    {
        if (completion.itemId == itemId)
            return completion;
    }
    return nil;
}

- (int32_t)nextItemId
{
    int32_t maximumId = 0;
    for (TGTodoItem *item in _items)
        maximumId = MAX(maximumId, item.itemId);
    return maximumId + 1;
}

- (NSArray *)completerPeerIds
{
    NSMutableArray *peerIds = [[NSMutableArray alloc] init];
    for (TGTodoCompletion *completion in _completions)
    {
        NSNumber *peerId = @(completion.peerId);
        if (completion.peerId != 0 && ![peerIds containsObject:peerId])
            [peerIds addObject:peerId];
    }
    return peerIds;
}

- (TGTodoMediaAttachment *)attachmentByCompletingItemIds:(NSArray *)completedIds incompletedIds:(NSArray *)incompletedIds peerId:(int64_t)peerId date:(int32_t)date
{
    NSMutableArray *completions = [[NSMutableArray alloc] init];
    for (TGTodoCompletion *completion in _completions)
    {
        NSNumber *itemId = @(completion.itemId);
        if (![completedIds containsObject:itemId] && ![incompletedIds containsObject:itemId])
            [completions addObject:completion];
    }
    for (NSNumber *itemId in completedIds)
        [completions addObject:[[TGTodoCompletion alloc] initWithItemId:[itemId intValue] date:date peerId:peerId]];
    return [[TGTodoMediaAttachment alloc] initWithTitle:_title titleEntities:_titleEntities items:_items completions:completions othersCanAppend:_othersCanAppend othersCanComplete:_othersCanComplete];
}

- (TGTodoMediaAttachment *)attachmentByAppendingItems:(NSArray *)items
{
    return [[TGTodoMediaAttachment alloc] initWithTitle:_title titleEntities:_titleEntities items:[_items arrayByAddingObjectsFromArray:items] completions:_completions othersCanAppend:_othersCanAppend othersCanComplete:_othersCanComplete];
}

- (TGTLDynamicObject *)telegraphTodoList
{
    NSMutableArray *items = [[NSMutableArray alloc] init];
    for (TGTodoItem *item in _items)
        [items addObject:[item telegraphObject]];
    return [TGTLDynamicObject objectWithConstructor:@"todoList" fields:@{@"others_can_append": @(_othersCanAppend), @"others_can_complete": @(_othersCanComplete), @"title": TGTodoTextObject(_title, _titleEntities), @"list": items}];
}

- (TGStructuredMediaAttachment *)attachmentForSending
{
    return [[TGTodoMediaAttachment alloc] initWithTitle:_title titleEntities:_titleEntities items:_items completions:nil othersCanAppend:_othersCanAppend othersCanComplete:_othersCanComplete];
}

- (TGTLDynamicObject *)telegraphInputMedia
{
    return [TGTLDynamicObject objectWithConstructor:@"inputMediaTodo" fields:@{@"todo": [self telegraphTodoList]}];
}

@end
