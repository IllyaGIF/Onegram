#ifndef OG_TL_TLAUTHORIZATION_DECLARED
#define OG_TL_TLAUTHORIZATION_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLAuthorization : NSObject <TLObject>

@property (assign, nonatomic) int64_t n_hash;
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *device_model;
@property (retain, nonatomic) NSString *platform;
@property (retain, nonatomic) NSString *system_version;
@property (assign, nonatomic) int32_t api_id;
@property (retain, nonatomic) NSString *app_name;
@property (retain, nonatomic) NSString *app_version;
@property (assign, nonatomic) int32_t date_created;
@property (assign, nonatomic) int32_t date_active;
@property (retain, nonatomic) NSString *ip;
@property (retain, nonatomic) NSString *country;
@property (retain, nonatomic) NSString *region;

@end

@interface TLAuthorization$authorization : TLAuthorization


@end

#endif
