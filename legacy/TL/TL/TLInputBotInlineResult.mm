#import "TLInputBotInlineResult.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputBotInlineMessage.h"

@implementation TLInputBotInlineResult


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

@implementation TLInputBotInlineResult$inputBotInlineResultGame

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x4fa417f2U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x37249336U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputBotInlineResult$inputBotInlineResultGame *instance = [[TLInputBotInlineResult$inputBotInlineResultGame alloc] init];
    [instance setN_id:metaObject->getString((int32_t)0x7a5601fbU)];
    [instance setShort_name:metaObject->getString((int32_t)0xfccec594U)];
    [instance setSend_message:metaObject->getObject((int32_t)0x6d920caeU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.short_name;
        values->insert(std::make_pair((int32_t)0xfccec594U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.send_message;
        values->insert(std::make_pair((int32_t)0x6d920caeU, slot));
    }
}

@end
