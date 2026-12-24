#ifndef OG_TL_TLPHONE_EXPORTEDGROUPCALLINVITE_DECLARED
#define OG_TL_TLPHONE_EXPORTEDGROUPCALLINVITE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLphone_ExportedGroupCallInvite : NSObject <TLObject>
@property (retain, nonatomic) NSString *link;
@end

@interface TLphone_ExportedGroupCallInvite$phone_exportedGroupCallInvite : TLphone_ExportedGroupCallInvite
@end

#endif
