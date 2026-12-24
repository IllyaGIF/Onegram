#ifndef OG_TL_TLSECUREPLAINDATA_DECLARED
#define OG_TL_TLSECUREPLAINDATA_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLSecurePlainData : NSObject <TLObject>

@end

@interface TLSecurePlainData$securePlainPhone : TLSecurePlainData
@property (retain, nonatomic) NSString *phone;
@end

@interface TLSecurePlainData$securePlainEmail : TLSecurePlainData
@property (retain, nonatomic) NSString *email;
@end

#endif
