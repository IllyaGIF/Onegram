#import "TLKeyboardButtonRow.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLKeyboardButtonRow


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

@implementation TLKeyboardButtonRow$keyboardButtonRow

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x77608b83U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x844efad3U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLKeyboardButtonRow$keyboardButtonRow *instance = [[TLKeyboardButtonRow$keyboardButtonRow alloc] init];
    [instance setButtons:metaObject->getArray((int32_t)0x93d43879U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.buttons;
        values->insert(std::make_pair((int32_t)0x93d43879U, slot));
    }
}

@end
