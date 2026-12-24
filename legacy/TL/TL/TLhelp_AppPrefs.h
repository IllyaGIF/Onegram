#ifndef OG_TL_TLHELP_APPPREFS_DECLARED
#define OG_TL_TLHELP_APPPREFS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLhelp_AppPrefs : NSObject <TLObject>

@property (retain, nonatomic) NSData *bytes;

@end

@interface TLhelp_AppPrefs$help_appPrefs : TLhelp_AppPrefs


@end

#endif
