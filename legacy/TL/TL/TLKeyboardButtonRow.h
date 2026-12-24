#ifndef OG_TL_TLKEYBOARDBUTTONROW_DECLARED
#define OG_TL_TLKEYBOARDBUTTONROW_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLKeyboardButtonRow : NSObject <TLObject>

@property (retain, nonatomic) NSArray *buttons;

@end

@interface TLKeyboardButtonRow$keyboardButtonRow : TLKeyboardButtonRow
@end

#endif
