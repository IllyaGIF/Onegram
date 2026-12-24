#ifndef OG_TL_TLCHANNELS_ADMINLOGRESULTS_DECLARED
#define OG_TL_TLCHANNELS_ADMINLOGRESULTS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLchannels_AdminLogResults : NSObject <TLObject>

@property (retain, nonatomic) NSArray *events;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLchannels_AdminLogResults$channels_adminLogResults : TLchannels_AdminLogResults
@end

#endif
