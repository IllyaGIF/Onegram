#ifndef OG_TL_TLINPUTSINGLEMEDIA_DECLARED
#define OG_TL_TLINPUTSINGLEMEDIA_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputMedia;

@interface TLInputSingleMedia : NSObject <TLObject>


@end

@interface TLInputSingleMedia$inputSingleMediaMeta : TLInputSingleMedia

@property (retain, nonatomic) TLInputMedia *media;
@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t random_id;
@property (retain, nonatomic) NSString *message;
@property (retain, nonatomic) NSArray *entities;

@end

#endif
