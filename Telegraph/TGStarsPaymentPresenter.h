#import <UIKit/UIKit.h>

#import "TGStarsPaymentSheetView.h"

@class TGMessage;

@interface TGStarsPaymentPresenter : NSObject

+ (void)presentPaymentForMessage:(TGMessage *)message controller:(UIViewController *)controller currencyPayment:(void (^)(void))currencyPayment;
+ (void)presentPaymentForSlug:(NSString *)slug controller:(UIViewController *)controller completion:(void (^)(TGStarsPaymentStatus status))completion;
+ (void)presentReceiptForMessage:(TGMessage *)message receiptMessageId:(int32_t)receiptMessageId controller:(UIViewController *)controller currencyReceipt:(void (^)(void))currencyReceipt;

@end
