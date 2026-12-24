#import <Foundation/Foundation.h>
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@class TGMusicPlayerItem;

@interface TGGenericPeerPlaylistSignals : NSObject

+ (SSignal *)playlistForPeerId:(int64_t)peerId important:(bool)important atMessageId:(int32_t)messageId voice:(bool)voice;
+ (SSignal *)playlistForItem:(TGMusicPlayerItem *)item voice:(bool)voice;
+ (SSignal *)playlistWithItems:(NSArray *)items voice:(bool)voice;

@end
