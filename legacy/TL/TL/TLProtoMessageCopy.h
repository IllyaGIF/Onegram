#ifndef OG_TL_TLPROTOMESSAGECOPY_DECLARED
#define OG_TL_TLPROTOMESSAGECOPY_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLProtoMessage;

@interface TLProtoMessageCopy : NSObject <TLObject>

@property (retain, nonatomic) TLProtoMessage *orig_message;

@end

@interface TLProtoMessageCopy$msg_copy : TLProtoMessageCopy


@end

#endif
