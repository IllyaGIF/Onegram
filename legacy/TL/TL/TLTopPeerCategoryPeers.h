#ifndef OG_TL_TLTOPPEERCATEGORYPEERS_DECLARED
#define OG_TL_TLTOPPEERCATEGORYPEERS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLTopPeerCategory;

@interface TLTopPeerCategoryPeers : NSObject <TLObject>

@property (retain, nonatomic) TLTopPeerCategory *category;
@property (assign, nonatomic) int32_t count;
@property (retain, nonatomic) NSArray *peers;

@end

@interface TLTopPeerCategoryPeers$topPeerCategoryPeers : TLTopPeerCategoryPeers
@end

#endif
