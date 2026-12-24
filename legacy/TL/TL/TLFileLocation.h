#ifndef OG_TL_TLFILELOCATION_DECLARED
#define OG_TL_TLFILELOCATION_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLFileLocation : NSObject <TLObject>

@property (assign, nonatomic) int64_t volume_id;
@property (assign, nonatomic) int32_t local_id;
@property (assign, nonatomic) int64_t secret;

@end

@interface TLFileLocation$fileLocationUnavailable : TLFileLocation


@end

@interface TLFileLocation$fileLocation : TLFileLocation

@property (assign, nonatomic) int32_t dc_id;
@property (retain, nonatomic) NSData *file_reference;

@end

#endif
