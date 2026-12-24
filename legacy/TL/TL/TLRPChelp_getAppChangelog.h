#ifndef OG_TL_TLRPCHELP_GETAPPCHANGELOG_DECLARED
#define OG_TL_TLRPCHELP_GETAPPCHANGELOG_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLUpdates;

@interface TLRPChelp_getAppChangelog : TLMetaRpc

@property (retain, nonatomic) NSString *prev_app_version;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPChelp_getAppChangelog$help_getAppChangelog : TLRPChelp_getAppChangelog


@end

#endif
