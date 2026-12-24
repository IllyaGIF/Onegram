#ifndef OG_TL_TLTOPPEER_DECLARED
#define OG_TL_TLTOPPEER_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPeer;

@interface TLTopPeer : NSObject <TLObject>

@property (retain, nonatomic) TLPeer *peer;
@property (assign, nonatomic) double rating;

@end

@interface TLTopPeer$topPeer : TLTopPeer
@end

#endif
