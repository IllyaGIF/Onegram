#ifndef OG_TL_TLCONTACTS_SUGGESTED_DECLARED
#define OG_TL_TLCONTACTS_SUGGESTED_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLcontacts_Suggested : NSObject <TLObject>

@property (retain, nonatomic) NSArray *results;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLcontacts_Suggested$contacts_suggested : TLcontacts_Suggested


@end

#endif
