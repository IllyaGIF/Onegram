#import "TGMusicPlayerPlaylist.h"

@implementation TGMusicPlayerPlaylist

- (instancetype)initWithVoice:(bool)voice items:(NSArray *)items itemKeyAliases:(NSDictionary *)itemKeyAliases markItemAsViewed:(void (^)(TGMusicPlayerItem *item))markItemAsViewed
{
    self = [super init];
    if (self != nil)
    {
        _voice = voice;
        _items = items;
        _itemKeyAliases = itemKeyAliases;
        _markItemAsViewed = [markItemAsViewed copy];
    }
    return self;
}

- (instancetype)initWithItems:(NSArray *)items bounded:(bool)bounded continuation:(TGMusicPlayerPlaylistContinuation)continuation
{
    self = [self initWithVoice:false items:items itemKeyAliases:@{} markItemAsViewed:nil];
    if (self != nil)
    {
        _bounded = bounded;
        _continuation = [continuation copy];
    }
    return self;
}

- (TGMusicPlayerPlaylist *)playlistWithItems:(NSArray *)items
{
    TGMusicPlayerPlaylist *playlist = [[TGMusicPlayerPlaylist alloc] initWithVoice:_voice items:items itemKeyAliases:_itemKeyAliases markItemAsViewed:[_markItemAsViewed copy]];
    playlist->_bounded = _bounded;
    playlist->_continuation = [_continuation copy];
    return playlist;
}

- (TGMusicPlayerPlaylist *)playlistReplacingItem:(TGMusicPlayerItem *)item withItem:(TGMusicPlayerItem *)replacement
{
    NSArray *(^replace)(NSArray *) = ^NSArray *(NSArray *list) {
        NSMutableArray *items = [list mutableCopy];
        for (NSUInteger i = 0; i < items.count; i++) {
            TGMusicPlayerItem *entry = items[i];
            if ([entry.key isEqual:item.key]) items[i] = replacement;
            else if ([entry.key isEqual:replacement.key]) items[i] = item;
        }
        return items;
    };
    TGMusicPlayerPlaylist *playlist = [self playlistWithItems:replace(_items)];
    playlist->_shuffledItems = replace(_shuffledItems);
    return playlist;
}

- (bool)hasShuffle
{
    return (_shuffledItems != nil);
}

- (TGMusicPlayerPlaylist *)playlistWithShuffledItems
{
    TGMusicPlayerPlaylist *playlist = [self playlistWithItems:_items];
    
    NSMutableArray *itemsToShuffle = [_items mutableCopy];
    NSMutableArray *shuffledItems = [[NSMutableArray alloc] init];
    NSUInteger count = itemsToShuffle.count;
    
    for (NSUInteger i = 0; i < count; i++)
    {
        NSUInteger idx = arc4random_uniform((uint32_t)itemsToShuffle.count);
        [shuffledItems addObject:itemsToShuffle[idx]];
        [itemsToShuffle removeObjectAtIndex:idx];
    }
    
    playlist->_shuffledItems = shuffledItems;
    
    return playlist;
}

- (TGMusicPlayerPlaylist *)playlistArrangedByKeys:(NSArray *)keys
{
    NSMutableDictionary *itemsByKey = [[NSMutableDictionary alloc] init];
    for (TGMusicPlayerItem *item in _items)
    {
        if (item.key != nil)
            itemsByKey[item.key] = item;
    }
    NSMutableArray *arranged = [[NSMutableArray alloc] init];
    NSMutableSet *arrangedKeys = [[NSMutableSet alloc] init];
    for (id key in keys)
    {
        TGMusicPlayerItem *item = itemsByKey[key];
        if (item == nil || [arrangedKeys containsObject:key])
            continue;
        [arranged addObject:item];
        [arrangedKeys addObject:key];
    }
    TGMusicPlayerItem *precedingItem = nil;
    for (TGMusicPlayerItem *item in _items)
    {
        if (item.key == nil || ![arrangedKeys containsObject:item.key])
        {
            NSUInteger precedingIndex = precedingItem != nil ? [arranged indexOfObjectIdenticalTo:precedingItem] : NSNotFound;
            [arranged insertObject:item atIndex:precedingIndex != NSNotFound ? precedingIndex + 1 : 0];
        }
        precedingItem = item;
    }
    TGMusicPlayerPlaylist *playlist = [self playlistWithItems:arranged];
    playlist->_shuffledItems = _shuffledItems;
    return playlist;
}

- (TGMusicPlayerPlaylist *)playlistContinuedWithItems:(NSArray *)items ascending:(bool)ascending
{
    NSMutableDictionary *existing = [[NSMutableDictionary alloc] init];
    for (TGMusicPlayerItem *item in _items)
    {
        if (item.key != nil)
            existing[item.key] = item;
    }
    NSMutableSet *keys = [[NSMutableSet alloc] init];
    NSMutableArray *continuation = [[NSMutableArray alloc] init];
    for (TGMusicPlayerItem *item in items)
    {
        if (item.key == nil || [keys containsObject:item.key])
            continue;
        [keys addObject:item.key];
        [continuation addObject:existing[item.key] ?: item];
    }
    if (continuation.count == 0)
        return self;
    
    NSArray *(^continued)(NSArray *, bool) = ^NSArray *(NSArray *base, bool towardsEnd)
    {
        NSMutableArray *rest = [[NSMutableArray alloc] init];
        for (TGMusicPlayerItem *item in base)
        {
            if (item.key == nil || ![keys containsObject:item.key])
                [rest addObject:item];
        }
        if (towardsEnd)
            return [rest arrayByAddingObjectsFromArray:continuation];
        return [continuation.reverseObjectEnumerator.allObjects arrayByAddingObjectsFromArray:rest];
    };
    TGMusicPlayerPlaylist *playlist = [self playlistWithItems:continued(_items, ascending)];
    if (_shuffledItems != nil)
        playlist->_shuffledItems = continued(_shuffledItems, false);
    return playlist;
}

- (TGMusicPlayerPlaylist *)playlistWithShuffleFromPlaylist:(TGMusicPlayerPlaylist *)previousPlaylist currentItem:(TGMusicPlayerItem *)currentItem
{
    if (![previousPlaylist hasShuffle])
        return [self playlistWithShuffledItems];
    
    TGMusicPlayerPlaylist *playlist = [self playlistWithItems:_items];
    
    NSMutableArray *itemsToShuffle = [_items mutableCopy];
    NSMutableArray *shuffledItems = [[NSMutableArray alloc] init];
    
    NSMutableDictionary *map = [[NSMutableDictionary alloc] init];
    for (TGMusicPlayerItem *item in itemsToShuffle)
    {
        if (item.key != nil)
            map[item.key] = item;
    }
    
    for (TGMusicPlayerItem *item in previousPlaylist.shuffledItems)
    {
        TGMusicPlayerItem *newItem = map[item.key];
        if (newItem != nil)
        {
            [shuffledItems addObject:newItem];
            [itemsToShuffle removeObject:newItem];
        }
        
        if (newItem.key == currentItem.key)
            break;
    }
    
    NSUInteger count = itemsToShuffle.count;

    for (NSUInteger i = 0; i < count; i++)
    {
        NSUInteger idx = arc4random_uniform((uint32_t)itemsToShuffle.count);
        [shuffledItems addObject:itemsToShuffle[idx]];
        [itemsToShuffle removeObjectAtIndex:idx];
    }
    
    playlist->_shuffledItems = shuffledItems;
    
    return playlist;
}

@end
