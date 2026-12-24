#ifndef OG_TL_TLCHANNELS_FEEDSOURCES_DECLARED
#define OG_TL_TLCHANNELS_FEEDSOURCES_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLchannels_FeedSources : NSObject <TLObject>

@end

@interface TLchannels_FeedSources$channels_feedSourcesNotModified : TLchannels_FeedSources

@end

@interface TLchannels_FeedSources$channels_feedSourcesMeta : TLchannels_FeedSources

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t newly_joined_feed;
@property (retain, nonatomic) NSArray *feeds;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;

@end

#endif
