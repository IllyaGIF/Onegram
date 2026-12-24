#ifndef OG_TL_TLCONTACTS_LOCATED_DECLARED
#define OG_TL_TLCONTACTS_LOCATED_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLcontacts_Located : NSObject <TLObject>

@property (retain, nonatomic) NSArray *results;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLcontacts_Located$contacts_located : TLcontacts_Located


@end

#endif
