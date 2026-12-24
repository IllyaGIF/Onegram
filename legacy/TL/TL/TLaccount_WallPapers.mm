#import "TLaccount_WallPapers.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLaccount_WallPapers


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

@implementation TLaccount_WallPapers$account_wallPapers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xcdc3858cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x22679dd3U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLaccount_WallPapers$account_wallPapers *instance = [[TLaccount_WallPapers$account_wallPapers alloc] init];
    [instance setN_hash:metaObject->getInt64((int32_t)0xc152e470U)];
    [instance setWallpapers:metaObject->getArray((int32_t)0xa9a3c91eU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_hash;
        values->insert(std::make_pair((int32_t)0xc152e470U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.wallpapers;
        values->insert(std::make_pair((int32_t)0xa9a3c91eU, slot));
    }
}

@end

@implementation TLaccount_WallPapers$account_wallPapersNotModified

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1c199183U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xf9be2933U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLaccount_WallPapers$account_wallPapersNotModified *instance = [[TLaccount_WallPapers$account_wallPapersNotModified alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
