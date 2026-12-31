#import <Foundation/Foundation.h>

#import "TGMusicPlayerItem.h"

@class SSignal;

typedef SSignal *(^TGMusicPlayerPlaylistContinuation)(TGMusicPlayerItem *lastItem);

@interface TGMusicPlayerPlaylist : NSObject

@property (nonatomic, readonly) bool voice;
@property (nonatomic, strong, readonly) NSArray *items;
@property (nonatomic, strong, readonly) NSDictionary *itemKeyAliases;
@property (nonatomic, copy, readonly) void (^markItemAsViewed)(TGMusicPlayerItem *item);
@property (nonatomic, readonly) bool bounded;
@property (nonatomic, copy, readonly) TGMusicPlayerPlaylistContinuation continuation;

@property (nonatomic, strong, readonly) NSArray *shuffledItems;

- (instancetype)initWithVoice:(bool)voice items:(NSArray *)items itemKeyAliases:(NSDictionary *)itemKeyAliases markItemAsViewed:(void (^)(TGMusicPlayerItem *item))markItemAsViewed;
- (instancetype)initWithItems:(NSArray *)items bounded:(bool)bounded continuation:(TGMusicPlayerPlaylistContinuation)continuation;

- (TGMusicPlayerPlaylist *)playlistReplacingItem:(TGMusicPlayerItem *)item withItem:(TGMusicPlayerItem *)replacement;
- (bool)hasShuffle;

- (TGMusicPlayerPlaylist *)playlistWithShuffledItems;
- (TGMusicPlayerPlaylist *)playlistWithShuffleFromPlaylist:(TGMusicPlayerPlaylist *)playlist currentItem:(TGMusicPlayerItem *)currentItem;
- (TGMusicPlayerPlaylist *)playlistArrangedByKeys:(NSArray *)keys;
- (TGMusicPlayerPlaylist *)playlistContinuedWithItems:(NSArray *)items ascending:(bool)ascending;

@end
