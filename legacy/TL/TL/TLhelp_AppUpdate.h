#ifndef OG_TL_TLHELP_APPUPDATE_DECLARED
#define OG_TL_TLHELP_APPUPDATE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLDocument;

@interface TLhelp_AppUpdate : NSObject <TLObject>


@end

@interface TLhelp_AppUpdate$help_appUpdateMeta : TLhelp_AppUpdate

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t n_id;
@property (retain, nonatomic) NSString *version;
@property (retain, nonatomic) NSString *text;
@property (retain, nonatomic) NSArray *entities;
@property (retain, nonatomic) TLDocument *document;
@property (retain, nonatomic) NSString *url;

@end

@interface TLhelp_AppUpdate$help_noAppUpdate : TLhelp_AppUpdate
@end

#endif
