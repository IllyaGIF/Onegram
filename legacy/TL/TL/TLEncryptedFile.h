#ifndef OG_TL_TLENCRYPTEDFILE_DECLARED
#define OG_TL_TLENCRYPTEDFILE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLEncryptedFile : NSObject <TLObject>


@end

@interface TLEncryptedFile$encryptedFileEmpty : TLEncryptedFile
@end

@interface TLEncryptedFile$encryptedFile : TLEncryptedFile

@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int64_t access_hash;
@property (assign, nonatomic) int32_t size;
@property (assign, nonatomic) int32_t dc_id;
@property (assign, nonatomic) int32_t key_fingerprint;

@end

#endif
