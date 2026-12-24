#ifndef OG_TL_TLEXPORTEDMESSAGELINK_DECLARED
#define OG_TL_TLEXPORTEDMESSAGELINK_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLExportedMessageLink : NSObject <TLObject>

@property (retain, nonatomic) NSString *link;
@property (retain, nonatomic) NSString *html;

@end

@interface TLExportedMessageLink$exportedMessageLink : TLExportedMessageLink
@end

#endif
