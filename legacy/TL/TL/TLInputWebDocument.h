#ifndef OG_TL_TLINPUTWEBDOCUMENT_DECLARED
#define OG_TL_TLINPUTWEBDOCUMENT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInputWebDocument : NSObject <TLObject>

@property (retain, nonatomic) NSString *url;
@property (assign, nonatomic) int32_t size;
@property (retain, nonatomic) NSString *mime_type;
@property (retain, nonatomic) NSArray *attributes;

@end

@interface TLInputWebDocument$inputWebDocument : TLInputWebDocument
@end

#endif
