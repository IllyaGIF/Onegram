#import "TGCollectionMenuController.h"

#import "TGStarsPaymentSheetView.h"

@class TGMessage;
@class TGTLDynamicObject;

@interface TGPaymentCheckoutController : TGCollectionMenuController

@property (nonatomic, copy) void (^finished)(TGStarsPaymentStatus status);

- (instancetype)initWithMessage:(TGMessage *)message;
- (instancetype)initWithInputInvoice:(TGTLDynamicObject *)inputInvoice;

@end
