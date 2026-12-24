#ifndef OG_TL_TLMESSAGES_SAVEDGIFS_DECLARED
#define OG_TL_TLMESSAGES_SAVEDGIFS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLmessages_SavedGifs : NSObject <TLObject>


@end

@interface TLmessages_SavedGifs$messages_savedGifsNotModified : TLmessages_SavedGifs
@end

@interface TLmessages_SavedGifs$messages_savedGifs : TLmessages_SavedGifs

@property (assign, nonatomic) int32_t n_hash;
@property (retain, nonatomic) NSArray *gifs;

@end

#endif
