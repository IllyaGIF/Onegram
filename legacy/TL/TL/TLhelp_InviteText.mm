#import "TLhelp_InviteText.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLhelp_InviteText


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

@implementation TLhelp_InviteText$help_inviteText

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x18cb9f78U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7383601U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLhelp_InviteText$help_inviteText *instance = [[TLhelp_InviteText$help_inviteText alloc] init];
    [instance setMessage:metaObject->getString((int32_t)0xc43b7853U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.message;
        values->insert(std::make_pair((int32_t)0xc43b7853U, slot));
    }
}

@end
