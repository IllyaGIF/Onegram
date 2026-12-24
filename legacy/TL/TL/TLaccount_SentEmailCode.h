#ifndef OG_TL_TLACCOUNT_SENTEMAILCODE_DECLARED
#define OG_TL_TLACCOUNT_SENTEMAILCODE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLaccount_SentEmailCode : NSObject <TLObject>

@property (retain, nonatomic) NSString *email_pattern;
@property (assign, nonatomic) int32_t length;

@end

@interface TLaccount_SentEmailCode$account_sentEmailCode : TLaccount_SentEmailCode
@end

#endif
