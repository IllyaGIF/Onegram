#import "TLhelp_Support.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLUser.h"

@implementation TLhelp_Support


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

@implementation TLhelp_Support$help_support

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x17c6b5f6U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x3e56b684U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLhelp_Support$help_support *instance = [[TLhelp_Support$help_support alloc] init];
    [instance setPhone_number:metaObject->getString((int32_t)0xaecb6c79U)];
    [instance setUser:metaObject->getObject((int32_t)0x2275eda7U)];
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
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.user;
        values->insert(std::make_pair((int32_t)0x2275eda7U, slot));
    }
}

@end
