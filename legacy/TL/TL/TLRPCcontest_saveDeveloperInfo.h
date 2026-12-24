#ifndef OG_TL_TLRPCCONTEST_SAVEDEVELOPERINFO_DECLARED
#define OG_TL_TLRPCCONTEST_SAVEDEVELOPERINFO_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCcontest_saveDeveloperInfo : TLMetaRpc

@property (assign, nonatomic) int32_t vk_id;
@property (retain, nonatomic) NSString *name;
@property (retain, nonatomic) NSString *phone_number;
@property (assign, nonatomic) int32_t age;
@property (retain, nonatomic) NSString *city;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCcontest_saveDeveloperInfo$contest_saveDeveloperInfo : TLRPCcontest_saveDeveloperInfo


@end

#endif
