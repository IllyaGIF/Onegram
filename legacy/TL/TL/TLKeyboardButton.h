#ifndef OG_TL_TLKEYBOARDBUTTON_DECLARED
#define OG_TL_TLKEYBOARDBUTTON_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLKeyboardButton : NSObject <TLObject>

@property (retain, nonatomic) NSString *text;

@end

@interface TLKeyboardButton$keyboardButton : TLKeyboardButton


@end

@interface TLKeyboardButton$keyboardButtonUrl : TLKeyboardButton

@property (retain, nonatomic) NSString *url;

@end

@interface TLKeyboardButton$keyboardButtonCallback : TLKeyboardButton

@property (retain, nonatomic) NSData *data;

@end

@interface TLKeyboardButton$keyboardButtonRequestPhone : TLKeyboardButton


@end

@interface TLKeyboardButton$keyboardButtonRequestGeoLocation : TLKeyboardButton


@end

@interface TLKeyboardButton$keyboardButtonSwitchInline : TLKeyboardButton

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *query;

@end

@interface TLKeyboardButton$keyboardButtonGame : TLKeyboardButton


@end

@interface TLKeyboardButton$keyboardButtonBuy : TLKeyboardButton


@end

@interface TLKeyboardButton$keyboardButtonWebView : TLKeyboardButton

@property (retain, nonatomic) NSString *url;

@end

@interface TLKeyboardButton$keyboardButtonCopy : TLKeyboardButton

@property (retain, nonatomic) NSString *copiedText;

@end

#endif
