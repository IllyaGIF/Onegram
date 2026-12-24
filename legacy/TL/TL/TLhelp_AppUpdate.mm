#import "TLhelp_AppUpdate.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLhelp_AppUpdate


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

@implementation TLhelp_AppUpdate$help_appUpdateMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x8987f311U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x11b83f18U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLhelp_AppUpdate$help_appUpdateMeta *instance = [[TLhelp_AppUpdate$help_appUpdateMeta alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLhelp_AppUpdate$help_noAppUpdate

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc45a6536U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xf22462b1U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLhelp_AppUpdate$help_noAppUpdate *instance = [[TLhelp_AppUpdate$help_noAppUpdate alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
