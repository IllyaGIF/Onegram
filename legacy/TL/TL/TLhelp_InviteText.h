#ifndef OG_TL_TLHELP_INVITETEXT_DECLARED
#define OG_TL_TLHELP_INVITETEXT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLhelp_InviteText : NSObject <TLObject>

@property (retain, nonatomic) NSString *message;

@end

@interface TLhelp_InviteText$help_inviteText : TLhelp_InviteText
@end

#endif
