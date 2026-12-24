#ifndef OG_TL_TLMESSAGES_DHCONFIG_DECLARED
#define OG_TL_TLMESSAGES_DHCONFIG_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLmessages_DhConfig : NSObject <TLObject>

@property (retain, nonatomic) NSData *random;

@end

@interface TLmessages_DhConfig$messages_dhConfigNotModified : TLmessages_DhConfig
@end

@interface TLmessages_DhConfig$messages_dhConfig : TLmessages_DhConfig
@property (assign, nonatomic) int32_t g;
@property (retain, nonatomic) NSData *p;
@property (assign, nonatomic) int32_t version;
@end

#endif
