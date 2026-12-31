#ifndef OG_TL_TLMESSAGEMEDIA_DECLARED
#define OG_TL_TLMESSAGEMEDIA_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLGeoPoint;
@class TLWebPage;
@class TLGame;
@class TLWebDocument;
@class TLPhoto;
@class TLDocument;
@class TLPeer;
@class TGTLDynamicObject;

@interface TLMessageMedia : NSObject <TLObject>


@end

@interface TLMessageMedia$messageMediaEmpty : TLMessageMedia
@end

@interface TLMessageMedia$messageMediaGeo : TLMessageMedia
@property (retain, nonatomic) TLGeoPoint *geo;
@end

@interface TLMessageMedia$messageMediaContact : TLMessageMedia

@property (retain, nonatomic) NSString *phone_number;
@property (retain, nonatomic) NSString *first_name;
@property (retain, nonatomic) NSString *last_name;
@property (retain, nonatomic) NSString *vcard;
@property (assign, nonatomic) int64_t user_id;

@end

@interface TLMessageMedia$messageMediaUnsupported : TLMessageMedia
@end

@interface TLMessageMedia$messageMediaWebPage : TLMessageMedia

@property (retain, nonatomic) TLWebPage *webpage;

@end

@interface TLMessageMedia$messageMediaGame : TLMessageMedia
@property (retain, nonatomic) TLGame *game;
@end

@interface TLMessageMedia$messageMediaInvoiceMeta : TLMessageMedia

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *title;
@property (retain, nonatomic) NSString *n_description;
@property (retain, nonatomic) TLWebDocument *photo;
@property (assign, nonatomic) int32_t receipt_msg_id;
@property (retain, nonatomic) NSString *currency;
@property (assign, nonatomic) int64_t total_amount;
@property (retain, nonatomic) NSString *start_param;

@end

@interface TLMessageMedia$messageMediaPhotoMeta : TLMessageMedia

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLPhoto *photo;
@property (assign, nonatomic) int32_t ttl_seconds;

@end

@interface TLMessageMedia$messageMediaDocumentMeta : TLMessageMedia

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLDocument *document;
@property (assign, nonatomic) int32_t ttl_seconds;

@end

@interface TLMessageMedia$messageMediaGeoLive : TLMessageMedia

@property (retain, nonatomic) TLGeoPoint *geo;
@property (assign, nonatomic) int32_t period;

@end

@interface TLMessageMedia$messageMediaStory : TLMessageMedia

@property (assign, nonatomic) bool viaMention;
@property (retain, nonatomic) TLPeer *peer;
@property (assign, nonatomic) int32_t storyId;
@property (retain, nonatomic) TGTLDynamicObject *story;

@end

@interface TLMessageMedia$messageMediaDynamic : TLMessageMedia

@property (retain, nonatomic) TGTLDynamicObject *object;

@end

@interface TLMessageMedia$messageMediaVenue : TLMessageMedia
@property (retain, nonatomic) TLGeoPoint *geo;
@property (retain, nonatomic) NSString *title;
@property (retain, nonatomic) NSString *address;
@property (retain, nonatomic) NSString *provider;
@property (retain, nonatomic) NSString *venue_id;
@property (retain, nonatomic) NSString *venue_type;
@end

@interface OGTLPollAnswerValue : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *text;
@property (retain, nonatomic) NSArray *entities;
@property (retain, nonatomic) NSData *option;
@property (retain, nonatomic) id media;
@property (retain, nonatomic) id inputMedia;
@property (retain, nonatomic) id addedBy;
@property (assign, nonatomic) int32_t date;

@end

@interface OGTLPollValue : NSObject <TLObject>

@property (assign, nonatomic) int64_t pollId;
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *question;
@property (retain, nonatomic) NSArray *questionEntities;
@property (retain, nonatomic) NSArray *answers;
@property (assign, nonatomic) int32_t closePeriod;
@property (assign, nonatomic) int32_t closeDate;
@property (retain, nonatomic) NSArray *countries;
@property (assign, nonatomic) int64_t pollHash;

@end

@interface OGTLPollAnswerVotersValue : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSData *option;
@property (assign, nonatomic) int32_t voters;
@property (retain, nonatomic) NSArray *recentVoters;

@end

@interface OGTLPollResultsValue : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSArray *results;
@property (assign, nonatomic) int32_t totalVoters;
@property (retain, nonatomic) NSArray *recentVoters;
@property (retain, nonatomic) NSString *solution;
@property (retain, nonatomic) NSArray *solutionEntities;
@property (retain, nonatomic) id solutionMedia;

@end

@interface TLMessageMedia$messageMediaPollModern : TLMessageMedia

@property (retain, nonatomic) OGTLPollValue *poll;
@property (retain, nonatomic) OGTLPollResultsValue *results;
@property (retain, nonatomic) id attachedMedia;

@end

#endif
