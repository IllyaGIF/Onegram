#ifndef OG_TL_TLACCOUNT_PRIVACYRULES_DECLARED
#define OG_TL_TLACCOUNT_PRIVACYRULES_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLaccount_PrivacyRules : NSObject <TLObject>

@property (retain, nonatomic) NSArray *rules;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLaccount_PrivacyRules$account_privacyRules : TLaccount_PrivacyRules


@end

#endif
