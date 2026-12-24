#ifndef OG_TL_TLHELP_DEEPLINKINFO_DECLARED
#define OG_TL_TLHELP_DEEPLINKINFO_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLhelp_DeepLinkInfo : NSObject <TLObject>

@end

@interface TLhelp_DeepLinkInfo$help_deepLinkInfoEmpty : TLhelp_DeepLinkInfo
@end

@interface TLhelp_DeepLinkInfo$help_deepLinkInfoMeta : TLhelp_DeepLinkInfo

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *message;
@property (retain, nonatomic) NSArray *entities;

@end

#endif
