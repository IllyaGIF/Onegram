#import "TLMessageMedia.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLGeoPoint.h"
#import "TLWebPage.h"
#import "TLGame.h"
#import "TLWebDocument.h"
#import "TLPhoto.h"
#import "TLDocument.h"

@implementation TLMessageMedia


- (int32_t)TLconstructorSignature
{
    return 0;
}

- (int32_t)TLconstructorName
{
    return 0;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    return nil;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}


@end

@implementation TLMessageMedia$messageMediaEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x3ded6320U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xfb752ca9U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLMessageMedia$messageMediaEmpty *instance = [[TLMessageMedia$messageMediaEmpty alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLMessageMedia$messageMediaGeo

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x56e0d474U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7f81253U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageMedia$messageMediaGeo *instance = [[TLMessageMedia$messageMediaGeo alloc] init];
    [instance setGeo:metaObject->getObject((int32_t)0x3c803e05U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.geo;
        values->insert(std::make_pair((int32_t)0x3c803e05U, slot));
    }
}

@end

@implementation TLMessageMedia$messageMediaContact

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xcbf24940U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xbe4c9beeU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageMedia$messageMediaContact *instance = [[TLMessageMedia$messageMediaContact alloc] init];
    [instance setPhone_number:metaObject->getString((int32_t)0xaecb6c79U)];
    [instance setFirst_name:metaObject->getString((int32_t)0xa604f05dU)];
    [instance setLast_name:metaObject->getString((int32_t)0x10662e0eU)];
    [instance setVcard:metaObject->getString((int32_t)0x5116b203U)];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.phone_number;
        values->insert(std::make_pair((int32_t)0xaecb6c79U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.first_name;
        values->insert(std::make_pair((int32_t)0xa604f05dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.last_name;
        values->insert(std::make_pair((int32_t)0x10662e0eU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.vcard;
        values->insert(std::make_pair((int32_t)0x5116b203U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
}

@end

@implementation TLMessageMedia$messageMediaUnsupported

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9f84f49eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8bdaec28U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLMessageMedia$messageMediaUnsupported *instance = [[TLMessageMedia$messageMediaUnsupported alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLMessageMedia$messageMediaWebPage

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa32dd600U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7b38c3ebU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageMedia$messageMediaWebPage *instance = [[TLMessageMedia$messageMediaWebPage alloc] init];
    [instance setWebpage:metaObject->getObject((int32_t)0x9ae475f8U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.webpage;
        values->insert(std::make_pair((int32_t)0x9ae475f8U, slot));
    }
}

@end

@implementation TLMessageMedia$messageMediaGame

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xfdb19008U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x5c9f29a3U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageMedia$messageMediaGame *instance = [[TLMessageMedia$messageMediaGame alloc] init];
    [instance setGame:metaObject->getObject((int32_t)0x1ed73bd7U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.game;
        values->insert(std::make_pair((int32_t)0x1ed73bd7U, slot));
    }
}

@end

@implementation TLMessageMedia$messageMediaInvoiceMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb0e774bdU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x127e5278U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageMedia$messageMediaInvoiceMeta *instance = [[TLMessageMedia$messageMediaInvoiceMeta alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setTitle:metaObject->getString((int32_t)0xcdebf414U)];
    [instance setN_description:metaObject->getString((int32_t)0x9e47ce86U)];
    [instance setPhoto:metaObject->getObject((int32_t)0xe6c52372U)];
    [instance setReceipt_msg_id:metaObject->getInt32((int32_t)0x33b4dedbU)];
    [instance setCurrency:metaObject->getString((int32_t)0xd2a84177U)];
    [instance setTotal_amount:metaObject->getInt64((int32_t)0x662699d7U)];
    [instance setStart_param:metaObject->getString((int32_t)0x90d398cbU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.title;
        values->insert(std::make_pair((int32_t)0xcdebf414U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.n_description;
        values->insert(std::make_pair((int32_t)0x9e47ce86U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.photo;
        values->insert(std::make_pair((int32_t)0xe6c52372U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.receipt_msg_id;
        values->insert(std::make_pair((int32_t)0x33b4dedbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.currency;
        values->insert(std::make_pair((int32_t)0xd2a84177U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.total_amount;
        values->insert(std::make_pair((int32_t)0x662699d7U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.start_param;
        values->insert(std::make_pair((int32_t)0x90d398cbU, slot));
    }
}

@end

@implementation TLMessageMedia$messageMediaPhotoMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x17dace6cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xaa0b9bccU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageMedia$messageMediaPhotoMeta *instance = [[TLMessageMedia$messageMediaPhotoMeta alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setPhoto:metaObject->getObject((int32_t)0xe6c52372U)];
    [instance setTtl_seconds:metaObject->getInt32((int32_t)0x401ae035U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.photo;
        values->insert(std::make_pair((int32_t)0xe6c52372U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.ttl_seconds;
        values->insert(std::make_pair((int32_t)0x401ae035U, slot));
    }
}

@end

@implementation TLMessageMedia$messageMediaDocumentMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xfac83debU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x634056b1U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageMedia$messageMediaDocumentMeta *instance = [[TLMessageMedia$messageMediaDocumentMeta alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setDocument:metaObject->getObject((int32_t)0xf1465b5fU)];
    [instance setTtl_seconds:metaObject->getInt32((int32_t)0x401ae035U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.document;
        values->insert(std::make_pair((int32_t)0xf1465b5fU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.ttl_seconds;
        values->insert(std::make_pair((int32_t)0x401ae035U, slot));
    }
}

@end

@implementation TLMessageMedia$messageMediaGeoLive

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7c3c2609U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x76b1effaU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageMedia$messageMediaGeoLive *instance = [[TLMessageMedia$messageMediaGeoLive alloc] init];
    [instance setGeo:metaObject->getObject((int32_t)0x3c803e05U)];
    [instance setPeriod:metaObject->getInt32((int32_t)0xc19ffb71U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.geo;
        values->insert(std::make_pair((int32_t)0x3c803e05U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.period;
        values->insert(std::make_pair((int32_t)0xc19ffb71U, slot));
    }
}

@end

@implementation TLMessageMedia$messageMediaVenue

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x2ec0533fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7c9dd24fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLMessageMedia$messageMediaVenue *instance = [[TLMessageMedia$messageMediaVenue alloc] init];
    [instance setGeo:metaObject->getObject((int32_t)0x3c803e05U)];
    [instance setTitle:metaObject->getString((int32_t)0xcdebf414U)];
    [instance setAddress:metaObject->getString((int32_t)0x1a893feaU)];
    [instance setProvider:metaObject->getString((int32_t)0x49eaf8edU)];
    [instance setVenue_id:metaObject->getString((int32_t)0x8aaa3ed3U)];
    [instance setVenue_type:metaObject->getString((int32_t)0x345205b8U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.geo;
        values->insert(std::make_pair((int32_t)0x3c803e05U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.title;
        values->insert(std::make_pair((int32_t)0xcdebf414U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.address;
        values->insert(std::make_pair((int32_t)0x1a893feaU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.provider;
        values->insert(std::make_pair((int32_t)0x49eaf8edU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.venue_id;
        values->insert(std::make_pair((int32_t)0x8aaa3ed3U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.venue_type;
        values->insert(std::make_pair((int32_t)0x345205b8U, slot));
    }
}

@end

@implementation TLMessageMedia$messageMediaStory

@end

@implementation TLMessageMedia$messageMediaDynamic

@end

@implementation TLMessageMedia$messageMediaPollModern

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x773f4e66;
}

- (int32_t)TLconstructorName
{
    return -1;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    return nil;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
