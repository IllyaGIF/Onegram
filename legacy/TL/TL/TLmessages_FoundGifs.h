#ifndef OG_TL_TLMESSAGES_FOUNDGIFS_DECLARED
#define OG_TL_TLMESSAGES_FOUNDGIFS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLmessages_FoundGifs : NSObject <TLObject>

@property (assign, nonatomic) int32_t next_offset;
@property (retain, nonatomic) NSArray *results;

@end

@interface TLmessages_FoundGifs$messages_foundGifs : TLmessages_FoundGifs


@end

#endif
