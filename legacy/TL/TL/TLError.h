#ifndef OG_TL_TLERROR_DECLARED
#define OG_TL_TLERROR_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLError : NSObject <TLObject>

@property (assign, nonatomic) int32_t code;

@end

@interface TLError$error : TLError
@property (retain, nonatomic) NSString *text;
@end

@interface TLError$richError : TLError

@property (retain, nonatomic) NSString *type;
@property (retain, nonatomic) NSString *n_description;
@property (retain, nonatomic) NSString *debug;
@property (retain, nonatomic) NSString *request_params;

@end

#endif
