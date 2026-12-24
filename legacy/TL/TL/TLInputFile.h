#ifndef OG_TL_TLINPUTFILE_DECLARED
#define OG_TL_TLINPUTFILE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInputFile : NSObject <TLObject>

@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int32_t parts;
@property (retain, nonatomic) NSString *name;

@end

@interface TLInputFile$inputFile : TLInputFile
@property (retain, nonatomic) NSString *md5_checksum;
@end

@interface TLInputFile$inputFileBig : TLInputFile
@end

#endif
