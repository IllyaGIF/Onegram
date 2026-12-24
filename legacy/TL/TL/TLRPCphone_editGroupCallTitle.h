#ifndef OG_TL_TLRPCPHONE_EDITGROUPCALLTITLE_DECLARED
#define OG_TL_TLRPCPHONE_EDITGROUPCALLTITLE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputGroupCall;
@class TLUpdates;

@interface TLRPCphone_editGroupCallTitle : TLMetaRpc
@property (retain, nonatomic) TLInputGroupCall *call;
@property (retain, nonatomic) NSString *title;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphone_editGroupCallTitle$phone_editGroupCallTitle : TLRPCphone_editGroupCallTitle
@end

#endif
