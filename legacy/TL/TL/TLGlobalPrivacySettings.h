#ifndef OG_TL_TLGLOBALPRIVACYSETTINGS_DECLARED
#define OG_TL_TLGLOBALPRIVACYSETTINGS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLGlobalPrivacySettings : NSObject <TLObject>

@property (assign, nonatomic) bool no_suggestions;
@property (assign, nonatomic) bool hide_contacts;
@property (assign, nonatomic) bool hide_located;
@property (assign, nonatomic) bool hide_last_visit;

@end

@interface TLGlobalPrivacySettings$globalPrivacySettings : TLGlobalPrivacySettings


@end

#endif
