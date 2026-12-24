#ifndef OG_TL_TLPHONECONNECTION_DECLARED
#define OG_TL_TLPHONECONNECTION_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLPhoneConnection : NSObject <TLObject>


@end

@interface TLPhoneConnection$phoneConnectionNotReady : TLPhoneConnection


@end

@interface TLPhoneConnection$phoneConnection : TLPhoneConnection

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t n_id;
@property (retain, nonatomic) NSString *ip;
@property (retain, nonatomic) NSString *ipv6;
@property (assign, nonatomic) int32_t port;
@property (retain, nonatomic) NSData *peer_tag;

@end

@interface TLPhoneConnection$phoneConnectionWebrtc : TLPhoneConnection

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t n_id;
@property (retain, nonatomic) NSString *ip;
@property (retain, nonatomic) NSString *ipv6;
@property (assign, nonatomic) int32_t port;
@property (retain, nonatomic) NSString *username;
@property (retain, nonatomic) NSString *password;

@end

#endif
