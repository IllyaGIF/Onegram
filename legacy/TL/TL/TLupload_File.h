#ifndef OG_TL_TLUPLOAD_FILE_DECLARED
#define OG_TL_TLUPLOAD_FILE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLstorage_FileType;

@interface TLupload_File : NSObject <TLObject>


@end

@interface TLupload_File$upload_file : TLupload_File

@property (retain, nonatomic) TLstorage_FileType *type;
@property (assign, nonatomic) int32_t mtime;
@property (retain, nonatomic) NSData *bytes;

@end

@interface TLupload_File$upload_fileCdnRedirect : TLupload_File
@property (assign, nonatomic) int32_t dc_id;
@property (retain, nonatomic) NSData *file_token;
@property (retain, nonatomic) NSData *encryption_key;
@property (retain, nonatomic) NSData *encryption_iv;
@property (retain, nonatomic) NSArray *file_hashes;
@end

#endif
