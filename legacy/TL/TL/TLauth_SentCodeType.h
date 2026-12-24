#ifndef OG_TL_TLAUTH_SENTCODETYPE_DECLARED
#define OG_TL_TLAUTH_SENTCODETYPE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLauth_SentCodeType : NSObject <TLObject>


@end

@interface TLauth_SentCodeType$auth_sentCodeTypeApp : TLauth_SentCodeType
@property (assign, nonatomic) int32_t length;
@end

@interface TLauth_SentCodeType$auth_sentCodeTypeSms : TLauth_SentCodeType
@property (assign, nonatomic) int32_t length;
@end

@interface TLauth_SentCodeType$auth_sentCodeTypeCall : TLauth_SentCodeType
@property (assign, nonatomic) int32_t length;
@end

@interface TLauth_SentCodeType$auth_sentCodeTypeFlashCall : TLauth_SentCodeType
@property (retain, nonatomic) NSString *pattern;
@end

#endif
