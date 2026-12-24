#ifndef OG_TL_TLFILEHASH_DECLARED
#define OG_TL_TLFILEHASH_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLFileHash : NSObject <TLObject>

@property (assign, nonatomic) int32_t offset;
@property (assign, nonatomic) int32_t limit;
@property (retain, nonatomic) NSData *n_hash;

@end

@interface TLFileHash$fileHash : TLFileHash


@end

#endif
