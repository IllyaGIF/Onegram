#ifndef OG_TL_TLRPCHELP_GETINVITETEXT_DECLARED
#define OG_TL_TLRPCHELP_GETINVITETEXT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLhelp_InviteText;

@interface TLRPChelp_getInviteText : TLMetaRpc

@property (retain, nonatomic) NSString *lang_code;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPChelp_getInviteText$help_getInviteText : TLRPChelp_getInviteText


@end

#endif
