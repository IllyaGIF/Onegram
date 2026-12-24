#import "TLInlineBotSwitchPM.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLInlineBotSwitchPM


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

@implementation TLInlineBotSwitchPM$inlineBotSwitchPM

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x3c20629fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x17d7b5b9U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInlineBotSwitchPM$inlineBotSwitchPM *instance = [[TLInlineBotSwitchPM$inlineBotSwitchPM alloc] init];
    [instance setText:metaObject->getString((int32_t)0x94f1580dU)];
    [instance setStart_param:metaObject->getString((int32_t)0x90d398cbU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.text;
        values->insert(std::make_pair((int32_t)0x94f1580dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.start_param;
        values->insert(std::make_pair((int32_t)0x90d398cbU, slot));
    }
}

@end
