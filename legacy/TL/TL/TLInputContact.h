#ifndef OG_TL_TLINPUTCONTACT_DECLARED
#define OG_TL_TLINPUTCONTACT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLInputContact : NSObject <TLObject>

@property (assign, nonatomic) int64_t client_id;
@property (retain, nonatomic) NSString *phone;
@property (retain, nonatomic) NSString *first_name;
@property (retain, nonatomic) NSString *last_name;

@end

@interface TLInputContact$inputPhoneContact : TLInputContact


@end

#endif
