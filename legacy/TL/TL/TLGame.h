#ifndef OG_TL_TLGAME_DECLARED
#define OG_TL_TLGAME_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPhoto;
@class TLDocument;

@interface TLGame : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int64_t access_hash;
@property (retain, nonatomic) NSString *short_name;
@property (retain, nonatomic) NSString *title;
@property (retain, nonatomic) NSString *n_description;
@property (retain, nonatomic) TLPhoto *photo;
@property (retain, nonatomic) TLDocument *document;

@end

@interface TLGame$gameMeta : TLGame


@end

#endif
