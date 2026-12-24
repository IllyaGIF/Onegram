#ifndef OG_TL_TLINPUTENCRYPTEDFILE_DECLARED
#define OG_TL_TLINPUTENCRYPTEDFILE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInputEncryptedFile : NSObject <TLObject>


@end

@interface TLInputEncryptedFile$inputEncryptedFileEmpty : TLInputEncryptedFile
@end

@interface TLInputEncryptedFile$inputEncryptedFileUploaded : TLInputEncryptedFile
@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int32_t parts;
@property (retain, nonatomic) NSString *md5_checksum;
@property (assign, nonatomic) int32_t key_fingerprint;
@end

@interface TLInputEncryptedFile$inputEncryptedFile : TLInputEncryptedFile
@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int64_t access_hash;
@end

@interface TLInputEncryptedFile$inputEncryptedFileBigUploaded : TLInputEncryptedFile
@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int32_t parts;
@property (assign, nonatomic) int32_t key_fingerprint;
@end

#endif
