#ifndef OG_TL_TLRPCPHONE_SAVECALLDEBUG_DECLARED
#define OG_TL_TLRPCPHONE_SAVECALLDEBUG_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLDataJSON;
@class TLInputPhoneCall;

@interface TLRPCphone_saveCallDebug : TLMetaRpc
@property (retain, nonatomic) TLInputPhoneCall *peer;
@property (retain, nonatomic) TLDataJSON *debug;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphone_saveCallDebug$phone_saveCallDebug : TLRPCphone_saveCallDebug
@end

#endif
