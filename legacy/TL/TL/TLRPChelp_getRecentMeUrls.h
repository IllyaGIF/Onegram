#ifndef OG_TL_TLRPCHELP_GETRECENTMEURLS_DECLARED
#define OG_TL_TLRPCHELP_GETRECENTMEURLS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class NSArray_string;

@interface TLRPChelp_getRecentMeUrls : TLMetaRpc

@property (retain, nonatomic) NSString *referer;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPChelp_getRecentMeUrls$help_getRecentMeUrls : TLRPChelp_getRecentMeUrls


@end

#endif
