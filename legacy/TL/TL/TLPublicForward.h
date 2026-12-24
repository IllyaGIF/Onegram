#ifndef OG_TL_TLPUBLICFORWARD_DECLARED
#define OG_TL_TLPUBLICFORWARD_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLMessage;
@class TLPeer;
@class TLStoryItem;

@interface TLPublicForward : NSObject <TLObject>
@end

@interface TLPublicForward$publicForwardMessage : TLPublicForward
@property (retain, nonatomic) TLMessage *message;
@end

@interface TLPublicForward$publicForwardStory : TLPublicForward
@property (retain, nonatomic) TLPeer *peer;
@property (retain, nonatomic) TLStoryItem *story;
@end

#endif
