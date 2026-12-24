#ifndef OG_TL_TLINPUTDOCUMENT_DECLARED
#define OG_TL_TLINPUTDOCUMENT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInputDocument : NSObject <TLObject>


@end

@interface TLInputDocument$inputDocumentEmpty : TLInputDocument


@end

@interface TLInputDocument$inputDocument : TLInputDocument

@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int64_t access_hash;
@property (retain, nonatomic) NSData *file_reference;

@end

#endif
