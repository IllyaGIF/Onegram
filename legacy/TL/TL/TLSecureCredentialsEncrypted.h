#ifndef OG_TL_TLSECURECREDENTIALSENCRYPTED_DECLARED
#define OG_TL_TLSECURECREDENTIALSENCRYPTED_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLSecureCredentialsEncrypted : NSObject <TLObject>

@property (retain, nonatomic) NSData *data;
@property (retain, nonatomic) NSData *n_hash;
@property (retain, nonatomic) NSData *secret;

@end

@interface TLSecureCredentialsEncrypted$secureCredentialsEncrypted : TLSecureCredentialsEncrypted
@end

#endif
