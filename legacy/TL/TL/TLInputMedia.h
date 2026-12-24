#ifndef OG_TL_TLINPUTMEDIA_DECLARED
#define OG_TL_TLINPUTMEDIA_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputGeoPoint;
@class TLInputPhoto;
@class TLInputDocument;
@class TLInputFile;
@class TLInputGame;

@interface TLInputMedia : NSObject <TLObject>


@end

@interface TLInputMedia$inputMediaEmpty : TLInputMedia
@end

@interface TLInputMedia$inputMediaGeoPoint : TLInputMedia
@property (retain, nonatomic) TLInputGeoPoint *geo_point;
@end

@interface TLInputMedia$inputMediaContact : TLInputMedia
@property (retain, nonatomic) NSString *phone_number;
@property (retain, nonatomic) NSString *first_name;
@property (retain, nonatomic) NSString *last_name;
@property (retain, nonatomic) NSString *vcard;
@end

@interface TLInputMedia$inputMediaPhotoMeta : TLInputMedia

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPhoto *n_id;
@property (assign, nonatomic) int32_t ttl_seconds;

@end

@interface TLInputMedia$inputMediaGifExternal : TLInputMedia

@property (retain, nonatomic) NSString *url;
@property (retain, nonatomic) NSString *q;

@end

@interface TLInputMedia$inputMediaDocumentMeta : TLInputMedia

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputDocument *n_id;
@property (assign, nonatomic) int32_t ttl_seconds;

@end

@interface TLInputMedia$inputMediaPhotoExternalMeta : TLInputMedia

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *url;
@property (assign, nonatomic) int32_t ttl_seconds;

@end

@interface TLInputMedia$inputMediaDocumentExternalMeta : TLInputMedia

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *url;
@property (assign, nonatomic) int32_t ttl_seconds;

@end

@interface TLInputMedia$inputMediaGame : TLInputMedia
@property (retain, nonatomic) TLInputGame *n_id;
@end

@interface TLInputMedia$inputMediaUploadedPhotoMeta : TLInputMedia

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputFile *file;
@property (retain, nonatomic) NSArray *stickers;
@property (assign, nonatomic) int32_t ttl_seconds;

@end

@interface TLInputMedia$inputMediaUploadedDocumentMeta : TLInputMedia

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputFile *file;
@property (retain, nonatomic) TLInputFile *thumb;
@property (retain, nonatomic) NSString *mime_type;
@property (retain, nonatomic) NSArray *attributes;
@property (retain, nonatomic) NSArray *stickers;
@property (assign, nonatomic) int32_t ttl_seconds;

@end

@interface TLInputMedia$inputMediaGeoLive : TLInputMedia
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputGeoPoint *geo_point;
@property (assign, nonatomic) int32_t heading;
@property (assign, nonatomic) int32_t period;
@property (assign, nonatomic) int32_t proximity_notification_radius;
@end

@interface TLInputMedia$inputMediaVenue : TLInputMedia
@property (retain, nonatomic) TLInputGeoPoint *geo_point;
@property (retain, nonatomic) NSString *title;
@property (retain, nonatomic) NSString *address;
@property (retain, nonatomic) NSString *provider;
@property (retain, nonatomic) NSString *venue_id;
@property (retain, nonatomic) NSString *venue_type;
@end

#endif
