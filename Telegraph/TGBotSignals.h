#import <Foundation/Foundation.h>
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TL/TLMetaScheme.h"

#import "TGPaymentForm.h"

@class TGTLDynamicObject;

@interface TGBotSignals : NSObject

+ (TGBotInfo *)botInfoForInfo:(TLBotInfo *)info;
+ (TGBotReplyMarkup *)botReplyMarkupForMarkup:(TLReplyMarkup *)markup userId:(int64_t)userId messageId:(int32_t)messageId hidePreviousMarkup:(bool *)hidePreviousMarkup forceReply:(bool *)forceReply onlyIfRelevantToUser:(bool *)onlyIfRelevantToUser;

+ (SSignal *)botInfoForUserId:(int64_t)userId;
+ (SSignal *)botStartForUserId:(int64_t)userId payload:(NSString *)payload;
+ (SSignal *)botInviteUserId:(int64_t)userId toPeerId:(int64_t)peerId accessHash:(int64_t)accessHash payload:(NSString *)payload;

+ (SSignal *)botContextResultForUserId:(int64_t)userId peerId:(int64_t)peerId accessHash:(int64_t)accessHash query:(NSString *)query geoPoint:(SSignal *)geoPoint offset:(NSString *)offset forceAllowLocation:(bool)forceAllowLocation;
+ (SSignal *)botCallback:(int64_t)conversationId accessHash:(int64_t)accessHash messageId:(int32_t)messageId data:(NSData *)data isGame:(bool)isGame;

+ (SSignal *)shareBotGame:(int64_t)fromPeerId messageId:(int32_t)messageId toPeerId:(int64_t)peerId withScore:(bool)withScore;
+ (SSignal *)sendBotGame:(NSString *)shortName toPeerId:(int64_t)peerId botId:(int64_t)botId;

+ (SSignal *)paymentFormForInvoice:(TGTLDynamicObject *)inputInvoice;
+ (SSignal *)paymentReceiptForPeerId:(int64_t)peerId messageId:(int32_t)messageId;
+ (SSignal *)validateRequestedPaymentInfo:(TGPaymentRequestedInfo *)info invoice:(TGTLDynamicObject *)inputInvoice saveInfo:(bool)saveInfo;
+ (SSignal *)sendPaymentFormWithId:(int64_t)formId invoice:(TGTLDynamicObject *)inputInvoice infoId:(NSString *)infoId shippingOptionId:(NSString *)shippingOptionId credentials:(id)credentials;

@end
