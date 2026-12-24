#import "TLPageBlock.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLRichText.h"
#import "TLPageBlock.h"
#import "TLChat.h"

@implementation TLPageBlock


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

@implementation TLPageBlock$pageBlockTitle

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x70abc3fdU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1c50d52cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageBlock$pageBlockTitle *instance = [[TLPageBlock$pageBlockTitle alloc] init];
    [instance setText:metaObject->getObject((int32_t)0x94f1580dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.text;
        values->insert(std::make_pair((int32_t)0x94f1580dU, slot));
    }
}

@end

@implementation TLPageBlock$pageBlockSubtitle

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x8ffa9a1fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc128b427U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageBlock$pageBlockSubtitle *instance = [[TLPageBlock$pageBlockSubtitle alloc] init];
    [instance setText:metaObject->getObject((int32_t)0x94f1580dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.text;
        values->insert(std::make_pair((int32_t)0x94f1580dU, slot));
    }
}

@end

@implementation TLPageBlock$pageBlockHeader

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xbfd064ecU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x2a05cd39U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageBlock$pageBlockHeader *instance = [[TLPageBlock$pageBlockHeader alloc] init];
    [instance setText:metaObject->getObject((int32_t)0x94f1580dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.text;
        values->insert(std::make_pair((int32_t)0x94f1580dU, slot));
    }
}

@end

@implementation TLPageBlock$pageBlockSubheader

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf12bb6e1U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x5724a932U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageBlock$pageBlockSubheader *instance = [[TLPageBlock$pageBlockSubheader alloc] init];
    [instance setText:metaObject->getObject((int32_t)0x94f1580dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.text;
        values->insert(std::make_pair((int32_t)0x94f1580dU, slot));
    }
}

@end

@implementation TLPageBlock$pageBlockParagraph

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x467a0766U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xf763f6U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageBlock$pageBlockParagraph *instance = [[TLPageBlock$pageBlockParagraph alloc] init];
    [instance setText:metaObject->getObject((int32_t)0x94f1580dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.text;
        values->insert(std::make_pair((int32_t)0x94f1580dU, slot));
    }
}

@end

@implementation TLPageBlock$pageBlockPreformatted

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc070d93eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb42c6a2eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageBlock$pageBlockPreformatted *instance = [[TLPageBlock$pageBlockPreformatted alloc] init];
    [instance setText:metaObject->getObject((int32_t)0x94f1580dU)];
    [instance setLanguage:metaObject->getString((int32_t)0x672497b4U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.text;
        values->insert(std::make_pair((int32_t)0x94f1580dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.language;
        values->insert(std::make_pair((int32_t)0x672497b4U, slot));
    }
}

@end

@implementation TLPageBlock$pageBlockFooter

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x48870999U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x5cd504e7U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageBlock$pageBlockFooter *instance = [[TLPageBlock$pageBlockFooter alloc] init];
    [instance setText:metaObject->getObject((int32_t)0x94f1580dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.text;
        values->insert(std::make_pair((int32_t)0x94f1580dU, slot));
    }
}

@end

@implementation TLPageBlock$pageBlockDivider

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xdb20b188U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x71a070bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLPageBlock$pageBlockDivider *instance = [[TLPageBlock$pageBlockDivider alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLPageBlock$pageBlockList

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe4e88011U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xf4ace92dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageBlock$pageBlockList *instance = [[TLPageBlock$pageBlockList alloc] init];
    [instance setItems:metaObject->getArray((int32_t)0x18406025U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.items;
        values->insert(std::make_pair((int32_t)0x18406025U, slot));
    }
}

@end

@implementation TLPageBlock$pageBlockBlockquote

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x66d1670bU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8ebaca59U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageBlock$pageBlockBlockquote *instance = [[TLPageBlock$pageBlockBlockquote alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setText:metaObject->getObject((int32_t)0x94f1580dU)];
    [instance setCaption:metaObject->getObject((int32_t)0x9bcfcf5aU)];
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
        slot.nativeObject = self.text;
        values->insert(std::make_pair((int32_t)0x94f1580dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.caption;
        values->insert(std::make_pair((int32_t)0x9bcfcf5aU, slot));
    }
}

@end

@implementation TLPageBlock$pageBlockPullquote

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x4f4456d3U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9d8ee9fdU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageBlock$pageBlockPullquote *instance = [[TLPageBlock$pageBlockPullquote alloc] init];
    [instance setText:metaObject->getObject((int32_t)0x94f1580dU)];
    [instance setCaption:metaObject->getObject((int32_t)0x9bcfcf5aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.text;
        values->insert(std::make_pair((int32_t)0x94f1580dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.caption;
        values->insert(std::make_pair((int32_t)0x9bcfcf5aU, slot));
    }
}

@end

@implementation TLPageBlock$pageBlockPhoto

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe9c69982U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4c5df270U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageBlock$pageBlockPhoto *instance = [[TLPageBlock$pageBlockPhoto alloc] init];
    [instance setPhoto_id:metaObject->getInt64((int32_t)0xa4b26129U)];
    [instance setCaption:metaObject->getObject((int32_t)0x9bcfcf5aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.photo_id;
        values->insert(std::make_pair((int32_t)0xa4b26129U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.caption;
        values->insert(std::make_pair((int32_t)0x9bcfcf5aU, slot));
    }
}

@end

@implementation TLPageBlock$pageBlockVideo

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd9d71866U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9a2d2fceU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageBlock$pageBlockVideo *instance = [[TLPageBlock$pageBlockVideo alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setVideo_id:metaObject->getInt64((int32_t)0xa09c03efU)];
    [instance setCaption:metaObject->getObject((int32_t)0x9bcfcf5aU)];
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
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.video_id;
        values->insert(std::make_pair((int32_t)0xa09c03efU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.caption;
        values->insert(std::make_pair((int32_t)0x9bcfcf5aU, slot));
    }
}

@end

@implementation TLPageBlock$pageBlockCover

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x39f23300U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xfcc73ba5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageBlock$pageBlockCover *instance = [[TLPageBlock$pageBlockCover alloc] init];
    [instance setCover:metaObject->getObject((int32_t)0x7c051309U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.cover;
        values->insert(std::make_pair((int32_t)0x7c051309U, slot));
    }
}

@end

@implementation TLPageBlock$pageBlockEmbedPost

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x292c7be9U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x10b2cd34U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageBlock$pageBlockEmbedPost *instance = [[TLPageBlock$pageBlockEmbedPost alloc] init];
    [instance setUrl:metaObject->getString((int32_t)0xeaf7861eU)];
    [instance setWebpage_id:metaObject->getInt64((int32_t)0xcf81f3fU)];
    [instance setAuthor_photo_id:metaObject->getInt64((int32_t)0xa932b003U)];
    [instance setAuthor:metaObject->getString((int32_t)0x476841e7U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setBlocks:metaObject->getArray((int32_t)0x277ee766U)];
    [instance setCaption:metaObject->getObject((int32_t)0x9bcfcf5aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.url;
        values->insert(std::make_pair((int32_t)0xeaf7861eU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.webpage_id;
        values->insert(std::make_pair((int32_t)0xcf81f3fU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.author_photo_id;
        values->insert(std::make_pair((int32_t)0xa932b003U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.author;
        values->insert(std::make_pair((int32_t)0x476841e7U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.blocks;
        values->insert(std::make_pair((int32_t)0x277ee766U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.caption;
        values->insert(std::make_pair((int32_t)0x9bcfcf5aU, slot));
    }
}

@end

@implementation TLPageBlock$pageBlockCollage

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x8b31c4fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4bc2a414U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageBlock$pageBlockCollage *instance = [[TLPageBlock$pageBlockCollage alloc] init];
    [instance setItems:metaObject->getArray((int32_t)0x18406025U)];
    [instance setCaption:metaObject->getObject((int32_t)0x9bcfcf5aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.items;
        values->insert(std::make_pair((int32_t)0x18406025U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.caption;
        values->insert(std::make_pair((int32_t)0x9bcfcf5aU, slot));
    }
}

@end

@implementation TLPageBlock$pageBlockSlideshow

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x130c8963U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1974634aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageBlock$pageBlockSlideshow *instance = [[TLPageBlock$pageBlockSlideshow alloc] init];
    [instance setItems:metaObject->getArray((int32_t)0x18406025U)];
    [instance setCaption:metaObject->getObject((int32_t)0x9bcfcf5aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.items;
        values->insert(std::make_pair((int32_t)0x18406025U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.caption;
        values->insert(std::make_pair((int32_t)0x9bcfcf5aU, slot));
    }
}

@end

@implementation TLPageBlock$pageBlockUnsupported

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x13567e8aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc81baebcU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLPageBlock$pageBlockUnsupported *instance = [[TLPageBlock$pageBlockUnsupported alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLPageBlock$pageBlockAnchor

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xce0d37b0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xebe5709dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageBlock$pageBlockAnchor *instance = [[TLPageBlock$pageBlockAnchor alloc] init];
    [instance setName:metaObject->getString((int32_t)0x798b364aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.name;
        values->insert(std::make_pair((int32_t)0x798b364aU, slot));
    }
}

@end

@implementation TLPageBlock$pageBlockEmbedMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe78f3d36U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9211319eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageBlock$pageBlockEmbedMeta *instance = [[TLPageBlock$pageBlockEmbedMeta alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setUrl:metaObject->getString((int32_t)0xeaf7861eU)];
    [instance setHtml:metaObject->getString((int32_t)0x914719f6U)];
    [instance setPoster_photo_id:metaObject->getInt64((int32_t)0x40c1ba91U)];
    [instance setW:metaObject->getInt32((int32_t)0x98407fc3U)];
    [instance setH:metaObject->getInt32((int32_t)0x27243f49U)];
    [instance setCaption:metaObject->getObject((int32_t)0x9bcfcf5aU)];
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
        slot.nativeObject = self.url;
        values->insert(std::make_pair((int32_t)0xeaf7861eU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.html;
        values->insert(std::make_pair((int32_t)0x914719f6U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.poster_photo_id;
        values->insert(std::make_pair((int32_t)0x40c1ba91U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.w;
        values->insert(std::make_pair((int32_t)0x98407fc3U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.h;
        values->insert(std::make_pair((int32_t)0x27243f49U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.caption;
        values->insert(std::make_pair((int32_t)0x9bcfcf5aU, slot));
    }
}

@end

@implementation TLPageBlock$pageBlockAuthorDate

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xbaafe5e0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x33f71e25U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageBlock$pageBlockAuthorDate *instance = [[TLPageBlock$pageBlockAuthorDate alloc] init];
    [instance setAuthor:metaObject->getObject((int32_t)0x476841e7U)];
    [instance setPublished_date:metaObject->getInt32((int32_t)0x1e4acafU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.author;
        values->insert(std::make_pair((int32_t)0x476841e7U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.published_date;
        values->insert(std::make_pair((int32_t)0x1e4acafU, slot));
    }
}

@end

@implementation TLPageBlock$pageBlockChannel

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xef1751b5U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xdc17e55dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageBlock$pageBlockChannel *instance = [[TLPageBlock$pageBlockChannel alloc] init];
    [instance setChannel:metaObject->getObject((int32_t)0xe11f3d41U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.channel;
        values->insert(std::make_pair((int32_t)0xe11f3d41U, slot));
    }
}

@end

@implementation TLPageBlock$pageBlockAudio

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x31b81a7fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x6f27310aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageBlock$pageBlockAudio *instance = [[TLPageBlock$pageBlockAudio alloc] init];
    [instance setAudio_id:metaObject->getInt64((int32_t)0xda4b2e15U)];
    [instance setCaption:metaObject->getObject((int32_t)0x9bcfcf5aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.audio_id;
        values->insert(std::make_pair((int32_t)0xda4b2e15U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.caption;
        values->insert(std::make_pair((int32_t)0x9bcfcf5aU, slot));
    }
}

@end

@implementation TLPageBlock$pageBlockOrderedList

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1fd6f6c1U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xf31424cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPageBlock$pageBlockOrderedList *instance = [[TLPageBlock$pageBlockOrderedList alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setItems:metaObject->getArray((int32_t)0x18406025U)];
    [instance setStart:metaObject->getInt32((int32_t)0x7539e5dcU)];
    [instance setN_type:metaObject->getString((int32_t)0x9211ab0aU)];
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
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.items;
        values->insert(std::make_pair((int32_t)0x18406025U, slot));
    }
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.start;
        values->insert(std::make_pair((int32_t)0x7539e5dcU, slot));
    }
    if ((self.flags >> 1) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.n_type;
        values->insert(std::make_pair((int32_t)0x9211ab0aU, slot));
    }
}

@end
