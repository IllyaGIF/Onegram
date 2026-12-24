#ifndef OG_TL_TLINPUTPRIVACYRULE_DECLARED
#define OG_TL_TLINPUTPRIVACYRULE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInputPrivacyRule : NSObject <TLObject>


@end

@interface TLInputPrivacyRule$inputPrivacyValueAllowContacts : TLInputPrivacyRule
@end

@interface TLInputPrivacyRule$inputPrivacyValueAllowAll : TLInputPrivacyRule
@end

@interface TLInputPrivacyRule$inputPrivacyValueAllowUsers : TLInputPrivacyRule
@property (retain, nonatomic) NSArray *users;
@end

@interface TLInputPrivacyRule$inputPrivacyValueDisallowContacts : TLInputPrivacyRule
@end

@interface TLInputPrivacyRule$inputPrivacyValueDisallowAll : TLInputPrivacyRule
@end

@interface TLInputPrivacyRule$inputPrivacyValueDisallowUsers : TLInputPrivacyRule
@property (retain, nonatomic) NSArray *users;
@end

#endif
