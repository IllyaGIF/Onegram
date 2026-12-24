#ifndef OG_TL_TLRPCHELP_GETAPPPREFS_DECLARED
#define OG_TL_TLRPCHELP_GETAPPPREFS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLhelp_AppPrefs;

@interface TLRPChelp_getAppPrefs : TLMetaRpc

@property (assign, nonatomic) int32_t api_id;
@property (retain, nonatomic) NSString *api_hash;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPChelp_getAppPrefs$help_getAppPrefs : TLRPChelp_getAppPrefs


@end

#endif
