#ifndef OG_TL_TLWEBDOCUMENT_DECLARED
#define OG_TL_TLWEBDOCUMENT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLWebDocument : NSObject <TLObject>

@property (retain, nonatomic) NSString *url;
@property (assign, nonatomic) int32_t size;
@property (retain, nonatomic) NSString *mime_type;
@property (retain, nonatomic) NSArray *attributes;

@end

@interface TLWebDocument$webDocument : TLWebDocument
@property (assign, nonatomic) int64_t access_hash;
@end


@interface TLWebDocument$webDocumentNoProxy : TLWebDocument

@end

#endif
