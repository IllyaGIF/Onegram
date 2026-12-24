#import "TGOnegramCardOverlay.h"

@class TGStarsPaymentForm;
@class TGStarsPaymentReceipt;

typedef enum {
    TGStarsPaymentStatusCancelled,
    TGStarsPaymentStatusPaid,
    TGStarsPaymentStatusPending,
    TGStarsPaymentStatusFailed
} TGStarsPaymentStatus;

@interface TGStarsPaymentSheetView : TGOnegramCardView

@property (nonatomic, copy) void (^finished)(TGStarsPaymentStatus status);

- (instancetype)initWithForm:(TGStarsPaymentForm *)form;
- (void)presentFromController:(UIViewController *)controller;

@end

@interface TGStarsPaymentReceiptSheetView : TGOnegramCardView

- (instancetype)initWithReceipt:(TGStarsPaymentReceipt *)receipt;
- (void)presentFromController:(UIViewController *)controller;

@end
