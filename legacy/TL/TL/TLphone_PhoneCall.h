#ifndef OG_TL_TLPHONE_PHONECALL_DECLARED
#define OG_TL_TLPHONE_PHONECALL_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPhoneCall;

@interface TLphone_PhoneCall : NSObject <TLObject>

@property (retain, nonatomic) TLPhoneCall *phone_call;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLphone_PhoneCall$phone_phoneCall : TLphone_PhoneCall
@end

#endif
