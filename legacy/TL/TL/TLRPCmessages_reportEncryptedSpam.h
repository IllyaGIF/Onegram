#ifndef OG_TL_TLRPCMESSAGES_REPORTENCRYPTEDSPAM_DECLARED
#define OG_TL_TLRPCMESSAGES_REPORTENCRYPTEDSPAM_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputEncryptedChat;

@interface TLRPCmessages_reportEncryptedSpam : TLMetaRpc
@property (retain, nonatomic) TLInputEncryptedChat *peer;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_reportEncryptedSpam$messages_reportEncryptedSpam : TLRPCmessages_reportEncryptedSpam
@end

#endif
