#ifndef OG_TL_TLDATAJSON_DECLARED
#define OG_TL_TLDATAJSON_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLDataJSON : NSObject <TLObject>

@property (retain, nonatomic) NSString *data;

@end

@interface TLDataJSON$dataJSON : TLDataJSON
@end

#endif
