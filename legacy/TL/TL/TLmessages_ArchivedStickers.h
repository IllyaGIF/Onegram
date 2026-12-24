#ifndef OG_TL_TLMESSAGES_ARCHIVEDSTICKERS_DECLARED
#define OG_TL_TLMESSAGES_ARCHIVEDSTICKERS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLmessages_ArchivedStickers : NSObject <TLObject>

@property (assign, nonatomic) int32_t count;
@property (retain, nonatomic) NSArray *sets;

@end

@interface TLmessages_ArchivedStickers$messages_archivedStickers : TLmessages_ArchivedStickers
@end

#endif
