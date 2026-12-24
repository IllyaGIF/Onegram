#ifndef OG_TL_TLAUTH_EXPORTEDAUTHORIZATION_DECLARED
#define OG_TL_TLAUTH_EXPORTEDAUTHORIZATION_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLauth_ExportedAuthorization : NSObject <TLObject>

@property (assign, nonatomic) int64_t n_id;
@property (retain, nonatomic) NSData *bytes;

@end

@interface TLauth_ExportedAuthorization$auth_exportedAuthorization : TLauth_ExportedAuthorization


@end

#endif
