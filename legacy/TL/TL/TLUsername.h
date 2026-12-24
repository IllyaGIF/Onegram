#ifndef OG_TL_TLUSERNAME_DECLARED
#define OG_TL_TLUSERNAME_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLUsername : NSObject <TLObject>
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *username;
@end

@interface TLUsername$username : TLUsername
@end

#endif
