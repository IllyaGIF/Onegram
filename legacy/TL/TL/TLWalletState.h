#ifndef OG_TL_TLWALLETSTATE_DECLARED
#define OG_TL_TLWALLETSTATE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLWalletState : NSObject <TLObject>
@end

@interface TLWalletState$walletStateEmpty : TLWalletState
@property (assign, nonatomic) int32_t flags;
@end

@interface TLWalletState$walletState : TLWalletState
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *address;
@property (retain, nonatomic) NSData *public_key;
@property (assign, nonatomic) int64_t balance;
@end

#endif
