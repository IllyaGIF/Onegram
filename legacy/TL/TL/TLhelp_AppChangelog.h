#ifndef OG_TL_TLHELP_APPCHANGELOG_DECLARED
#define OG_TL_TLHELP_APPCHANGELOG_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLMessageMedia;

@interface TLhelp_AppChangelog : NSObject <TLObject>


@end

@interface TLhelp_AppChangelog$help_appChangelogEmpty : TLhelp_AppChangelog


@end

@interface TLhelp_AppChangelog$help_appChangelog : TLhelp_AppChangelog

@property (retain, nonatomic) NSString *message;
@property (retain, nonatomic) TLMessageMedia *media;
@property (retain, nonatomic) NSArray *entities;

@end

#endif
