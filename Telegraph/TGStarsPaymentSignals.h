#import <Foundation/Foundation.h>

@class SSignal;
@class TGImageMediaAttachment;
@class TGTLDynamicObject;

@interface TGStarsPaymentForm : NSObject

@property (nonatomic, strong, readonly) TGTLDynamicObject *inputInvoice;
@property (nonatomic, readonly) int64_t formId;
@property (nonatomic, readonly) int64_t botId;
@property (nonatomic, strong, readonly) NSString *title;
@property (nonatomic, strong, readonly) TGImageMediaAttachment *photo;
@property (nonatomic, readonly) int64_t stars;
@property (nonatomic, readonly) int32_t subscriptionPeriod;

@end

@interface TGStarsPaymentReceipt : NSObject

@property (nonatomic, readonly) int64_t botId;
@property (nonatomic, readonly) int32_t date;
@property (nonatomic, strong, readonly) NSString *title;
@property (nonatomic, strong, readonly) NSString *text;
@property (nonatomic, strong, readonly) TGImageMediaAttachment *photo;
@property (nonatomic, readonly) int64_t stars;
@property (nonatomic, strong, readonly) NSString *transactionId;

@end

@interface TGStarsPaymentSignals : NSObject

+ (TGTLDynamicObject *)inputInvoiceForPeerId:(int64_t)peerId messageId:(int32_t)messageId;
+ (TGTLDynamicObject *)inputInvoiceForSlug:(NSString *)slug;

+ (TGImageMediaAttachment *)photoWithWebDocument:(TGTLDynamicObject *)document;

+ (SSignal *)starsFormForInvoice:(TGTLDynamicObject *)inputInvoice;
+ (SSignal *)payStarsForm:(TGStarsPaymentForm *)form;
+ (SSignal *)starsReceiptForPeerId:(int64_t)peerId messageId:(int32_t)messageId;

@end
