#ifndef OG_TL_TLUPLOAD_WEBFILE_DECLARED
#define OG_TL_TLUPLOAD_WEBFILE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLstorage_FileType;

@interface TLupload_WebFile : NSObject <TLObject>

@property (assign, nonatomic) int32_t size;
@property (retain, nonatomic) NSString *mime_type;
@property (retain, nonatomic) TLstorage_FileType *file_type;
@property (assign, nonatomic) int32_t mtime;
@property (retain, nonatomic) NSData *bytes;

@end

@interface TLupload_WebFile$upload_webFile : TLupload_WebFile
@end

#endif
