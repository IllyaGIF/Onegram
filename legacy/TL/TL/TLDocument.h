#ifndef OG_TL_TLDOCUMENT_DECLARED
#define OG_TL_TLDOCUMENT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPhotoSize;

@interface TLDocument : NSObject <TLObject>

@property (assign, nonatomic) int64_t n_id;

@end

@interface TLDocument$documentEmpty : TLDocument
@end

@interface TLDocument$document : TLDocument

@property (assign, nonatomic) int64_t access_hash;
@property (assign, nonatomic) int32_t date;
@property (retain, nonatomic) NSString *mime_type;
@property (assign, nonatomic) int32_t size;
@property (retain, nonatomic) TLPhotoSize *thumb;
@property (retain, nonatomic) NSArray *thumbs;
@property (retain, nonatomic) NSArray *video_thumbs;
@property (assign, nonatomic) int32_t dc_id;
@property (assign, nonatomic) int32_t version;
@property (retain, nonatomic) NSArray *attributes;
@property (retain, nonatomic) NSData *file_reference;

@end

#endif
