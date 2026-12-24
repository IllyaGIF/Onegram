#import "TGStarsPaymentSignals.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGStoriesSignals.h"
#import "TGTelegramNetworking.h"
#import "TGTLDynamic.h"
#import "TL/TLMetaScheme.h"

static TGImageMediaAttachment *TGStarsPaymentPhoto(TGTLDynamicObject *document)
{
    if (![document isKindOfClass:[TGTLDynamicObject class]])
        return nil;
    bool noProxy = [document isConstructor:@"webDocumentNoProxy"];
    if (!noProxy && ![document isConstructor:@"webDocument"])
        return nil;
    CGSize size = CGSizeZero;
    for (TGTLDynamicObject *attribute in [document arrayField:@"attributes"])
    {
        if ([attribute isKindOfClass:[TGTLDynamicObject class]] && [attribute isConstructor:@"documentAttributeImageSize"])
            size = CGSizeMake([attribute int32Field:@"w"], [attribute int32Field:@"h"]);
    }
    NSArray *attributes = @[[[TGDocumentAttributeImageSize alloc] initWithSize:size]];
    TGWebDocument *photo = [[TGWebDocument alloc] initWithNoProxy:noProxy url:[document stringField:@"url"] accessHash:noProxy ? 0 : [document int64Field:@"access_hash"] size:[document int32Field:@"size"] mimeType:[document stringField:@"mime_type"] attributes:attributes datacenterId:noProxy ? 0 : -1];
    TGInvoiceMediaAttachment *invoice = [[TGInvoiceMediaAttachment alloc] initWithTitle:nil text:nil photo:photo currency:nil totalAmount:0 receiptMessageId:0 invoiceStartParam:nil shippingAddressRequested:false isTest:false];
    return [invoice webpage].photo;
}

@implementation TGStarsPaymentForm

- (instancetype)initWithObject:(TGTLDynamicObject *)object inputInvoice:(TGTLDynamicObject *)inputInvoice
{
    self = [super init];
    if (self != nil)
    {
        _inputInvoice = inputInvoice;
        _formId = [object int64Field:@"form_id"];
        _botId = TGPeerIdFromUserId([object int64Field:@"bot_id"]);
        _title = [object stringField:@"title"] ?: @"";
        _photo = TGStarsPaymentPhoto([object objectField:@"photo"]);
        TGTLDynamicObject *invoice = [object objectField:@"invoice"];
        _subscriptionPeriod = [invoice int32Field:@"subscription_period"];
        for (TGTLDynamicObject *price in [invoice arrayField:@"prices"])
        {
            if ([price isKindOfClass:[TGTLDynamicObject class]])
                _stars += [price int64Field:@"amount"];
        }
    }
    return self;
}

@end

@implementation TGStarsPaymentReceipt

- (instancetype)initWithObject:(TGTLDynamicObject *)object
{
    self = [super init];
    if (self != nil)
    {
        _botId = TGPeerIdFromUserId([object int64Field:@"bot_id"]);
        _date = [object int32Field:@"date"];
        _title = [object stringField:@"title"] ?: @"";
        _text = [object stringField:@"description"] ?: @"";
        _photo = TGStarsPaymentPhoto([object objectField:@"photo"]);
        _stars = [object int64Field:@"total_amount"];
        _transactionId = [object stringField:@"transaction_id"] ?: @"";
    }
    return self;
}

@end

@implementation TGStarsPaymentSignals

+ (TGTLDynamicObject *)inputInvoiceForPeerId:(int64_t)peerId messageId:(int32_t)messageId
{
    id inputPeer = [TGStoriesSignals inputPeerForPeerId:peerId];
    if (inputPeer == nil || messageId == 0)
        return nil;
    return [TGTLDynamicObject objectWithConstructor:@"inputInvoiceMessage" fields:@{@"peer": inputPeer, @"msg_id": @(messageId)}];
}

+ (TGTLDynamicObject *)inputInvoiceForSlug:(NSString *)slug
{
    if (slug.length == 0)
        return nil;
    return [TGTLDynamicObject objectWithConstructor:@"inputInvoiceSlug" fields:@{@"slug": slug}];
}

+ (TGImageMediaAttachment *)photoWithWebDocument:(TGTLDynamicObject *)document
{
    return TGStarsPaymentPhoto(document);
}

+ (SSignal *)starsFormForInvoice:(TGTLDynamicObject *)inputInvoice
{
    if (inputInvoice == nil)
        return [SSignal fail:nil];
    return [[TGTLDynamicRpc requestSignalWithMethod:@"payments.getPaymentForm" parameters:@{@"invoice": inputInvoice}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]])
            return [SSignal fail:nil];
        if ([result isConstructor:@"payments.paymentForm"])
            return [SSignal single:nil];
        if (![result isConstructor:@"payments.paymentFormStars"])
            return [SSignal fail:nil];
        [TGStoriesSignals processUsers:[result arrayField:@"users"] chats:nil];
        TGStarsPaymentForm *form = [[TGStarsPaymentForm alloc] initWithObject:result inputInvoice:inputInvoice];
        if (form.stars <= 0)
            return [SSignal fail:nil];
        return [SSignal single:form];
    }];
}

+ (SSignal *)payStarsForm:(TGStarsPaymentForm *)form
{
    if (form == nil)
        return [SSignal fail:nil];
    return [[TGTLDynamicRpc requestSignalWithMethod:@"payments.sendStarsForm" parameters:@{@"form_id": @(form.formId), @"invoice": form.inputInvoice} dynamicTypes:[NSSet setWithObject:@"payments.PaymentResult"]] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]] || ![result isConstructor:@"payments.paymentResult"])
            return [SSignal fail:nil];
        id updates = [result field:@"updates"];
        if ([updates isKindOfClass:[TLUpdates class]])
            [[TGTelegramNetworking instance] addUpdates:updates];
        return [SSignal single:@true];
    }];
}

+ (SSignal *)starsReceiptForPeerId:(int64_t)peerId messageId:(int32_t)messageId
{
    id inputPeer = [TGStoriesSignals inputPeerForPeerId:peerId];
    if (inputPeer == nil || messageId == 0)
        return [SSignal fail:nil];
    return [[TGTLDynamicRpc requestSignalWithMethod:@"payments.getPaymentReceipt" parameters:@{@"peer": inputPeer, @"msg_id": @(messageId)}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]])
            return [SSignal fail:nil];
        if ([result isConstructor:@"payments.paymentReceipt"])
            return [SSignal single:nil];
        if (![result isConstructor:@"payments.paymentReceiptStars"])
            return [SSignal fail:nil];
        [TGStoriesSignals processUsers:[result arrayField:@"users"] chats:nil];
        return [SSignal single:[[TGStarsPaymentReceipt alloc] initWithObject:result]];
    }];
}

@end
