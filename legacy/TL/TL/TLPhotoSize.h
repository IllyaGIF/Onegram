#ifndef OG_TL_TLPHOTOSIZE_DECLARED
#define OG_TL_TLPHOTOSIZE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLFileLocation;

@interface TLPhotoSize : NSObject <TLObject>

@property (retain, nonatomic) NSString *type;

@end

@interface TLPhotoSize$photoSizeEmpty : TLPhotoSize


@end

@interface TLPhotoSize$photoSize : TLPhotoSize

@property (retain, nonatomic) TLFileLocation *location;
@property (assign, nonatomic) int32_t w;
@property (assign, nonatomic) int32_t h;
@property (assign, nonatomic) int32_t size;

@end

@interface TLPhotoSize$photoCachedSize : TLPhotoSize

@property (retain, nonatomic) TLFileLocation *location;
@property (assign, nonatomic) int32_t w;
@property (assign, nonatomic) int32_t h;
@property (retain, nonatomic) NSData *bytes;

@end

#endif
