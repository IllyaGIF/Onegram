#ifndef OG_TL_TLCONTACTS_FOUND_DECLARED
#define OG_TL_TLCONTACTS_FOUND_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLcontacts_Found : NSObject <TLObject>

@property (retain, nonatomic) NSArray *my_results;
@property (retain, nonatomic) NSArray *results;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLcontacts_Found$contacts_found : TLcontacts_Found
@end

#endif
