#ifndef OG_TL_TLCONTACTS_RESOLVEDPEER_DECLARED
#define OG_TL_TLCONTACTS_RESOLVEDPEER_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPeer;

@interface TLcontacts_ResolvedPeer : NSObject <TLObject>

@property (retain, nonatomic) TLPeer *peer;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLcontacts_ResolvedPeer$contacts_resolvedPeer : TLcontacts_ResolvedPeer
@end

#endif
