#ifndef OG_TL_TLSECUREFILE_DECLARED
#define OG_TL_TLSECUREFILE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLSecureFile : NSObject <TLObject>

@end

@interface TLSecureFile$secureFileEmpty : TLSecureFile
@end

@interface TLSecureFile$secureFile : TLSecureFile

@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int64_t access_hash;
@property (assign, nonatomic) int32_t size;
@property (assign, nonatomic) int32_t dc_id;
@property (assign, nonatomic) int32_t date;
@property (retain, nonatomic) NSData *file_hash;
@property (retain, nonatomic) NSData *secret;

@end

#endif
