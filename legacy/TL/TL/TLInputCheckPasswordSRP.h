#ifndef OG_TL_TLINPUTCHECKPASSWORDSRP_DECLARED
#define OG_TL_TLINPUTCHECKPASSWORDSRP_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInputCheckPasswordSRP : NSObject <TLObject>

@end

@interface TLInputCheckPasswordSRP$inputCheckPasswordSRP : TLInputCheckPasswordSRP

@property (assign, nonatomic) int64_t srp_id;
@property (retain, nonatomic) NSData *A;
@property (retain, nonatomic) NSData *M1;

@end

@interface TLInputCheckPasswordSRP$inputCheckPasswordEmpty : TLInputCheckPasswordSRP
@end

#endif
