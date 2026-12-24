#ifndef OG_TL_TLINPUTWEBFILELOCATION_DECLARED
#define OG_TL_TLINPUTWEBFILELOCATION_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInputWebFileLocation : NSObject <TLObject>

@property (retain, nonatomic) NSString *url;
@property (assign, nonatomic) int64_t access_hash;

@end

@interface TLInputWebFileLocation$inputWebFileLocation : TLInputWebFileLocation
@end

#endif
