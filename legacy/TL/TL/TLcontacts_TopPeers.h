#ifndef OG_TL_TLCONTACTS_TOPPEERS_DECLARED
#define OG_TL_TLCONTACTS_TOPPEERS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLcontacts_TopPeers : NSObject <TLObject>


@end

@interface TLcontacts_TopPeers$contacts_topPeersNotModified : TLcontacts_TopPeers
@end

@interface TLcontacts_TopPeers$contacts_topPeers : TLcontacts_TopPeers
@property (retain, nonatomic) NSArray *categories;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;
@end

@interface TLcontacts_TopPeers$contacts_topPeersDisabled : TLcontacts_TopPeers


@end

#endif
