#ifndef OG_TL_TLINPUTSECUREFILE_DECLARED
#define OG_TL_TLINPUTSECUREFILE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInputSecureFile : NSObject <TLObject>

@end

@interface TLInputSecureFile$inputSecureFileUploaded : TLInputSecureFile
@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int32_t parts;
@property (retain, nonatomic) NSString *md5_checksum;
@property (retain, nonatomic) NSData *file_hash;
@property (retain, nonatomic) NSData *secret;
@end

@interface TLInputSecureFile$inputSecureFile : TLInputSecureFile
@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int64_t access_hash;
@end

#endif
