#ifndef OG_TL_TLIMPORTEDCONTACT_DECLARED
#define OG_TL_TLIMPORTEDCONTACT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLImportedContact : NSObject <TLObject>

@property (assign, nonatomic) int64_t user_id;
@property (assign, nonatomic) int64_t client_id;

@end

@interface TLImportedContact$importedContact : TLImportedContact


@end

#endif
