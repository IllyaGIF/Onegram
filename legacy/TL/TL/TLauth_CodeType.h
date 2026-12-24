#ifndef OG_TL_TLAUTH_CODETYPE_DECLARED
#define OG_TL_TLAUTH_CODETYPE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLauth_CodeType : NSObject <TLObject>


@end

@interface TLauth_CodeType$auth_codeTypeSms : TLauth_CodeType
@end

@interface TLauth_CodeType$auth_codeTypeCall : TLauth_CodeType
@end

@interface TLauth_CodeType$auth_codeTypeFlashCall : TLauth_CodeType
@end

#endif
