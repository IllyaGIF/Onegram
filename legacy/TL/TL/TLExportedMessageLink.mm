#import "TLExportedMessageLink.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLExportedMessageLink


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

@implementation TLExportedMessageLink$exportedMessageLink

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x5dab1af4U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xcc4d4449U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLExportedMessageLink$exportedMessageLink *instance = [[TLExportedMessageLink$exportedMessageLink alloc] init];
    [instance setLink:metaObject->getString((int32_t)0xc58224f9U)];
    [instance setHtml:metaObject->getString((int32_t)0x914719f6U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.link;
        values->insert(std::make_pair((int32_t)0xc58224f9U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.html;
        values->insert(std::make_pair((int32_t)0x914719f6U, slot));
    }
}

@end
