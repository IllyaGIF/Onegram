#ifndef OG_TL_TLINITCONNECTION_DECLARED
#define OG_TL_TLINITCONNECTION_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInitConnection : NSObject <TLObject>

@property (assign, nonatomic) int32_t api_id;
@property (retain, nonatomic) NSString *device_model;
@property (retain, nonatomic) NSString *system_version;
@property (retain, nonatomic) NSString *app_version;
@property (retain, nonatomic) NSString *lang_code;
@property (retain, nonatomic) id<NSObject> query;

@end

@interface TLInitConnection$initConnection : TLInitConnection


@end

#endif
