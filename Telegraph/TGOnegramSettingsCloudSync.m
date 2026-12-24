#import "TGOnegramSettingsCloudSync.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGOnegramSettings.h"
#import "TGTLDynamic.h"
#import "TGTelegramNetworking.h"
#import "TLUpdates+TG.h"

static NSString *const TGOnegramCloudSyncTag = @"#onegram_settings";
static const NSUInteger TGOnegramCloudSyncChunkLength = 3500;

@implementation TGOnegramSettingsCloudSync

+ (TGTLDynamicObject *)selfPeer
{
    return [TGTLDynamicObject objectWithConstructor:@"inputPeerSelf" fields:@{}];
}

+ (SSignal *)sendText:(NSString *)text
{
    int64_t randomId = (int64_t)(((uint64_t)arc4random() << 32) | arc4random());
    NSDictionary *parameters = @{@"peer": [self selfPeer], @"message": text, @"random_id": @(randomId), @"no_webpage": @true};
    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.sendMessage" parameters:parameters dynamicTypes:[NSSet set]] mapToSignal:^SSignal *(id updates)
    {
        if (![updates isKindOfClass:[TLUpdates class]])
            return [SSignal fail:nil];
        [[TGTelegramNetworking instance] addUpdates:updates];
        return [SSignal complete];
    }];
}

+ (SSignal *)uploadSettings
{
    NSString *exported = [TGOnegramSettings exportedSettings];
    if (exported.length == 0)
        return [SSignal fail:nil];
    NSMutableArray *chunks = [[NSMutableArray alloc] init];
    NSUInteger offset = 0;
    while (offset < exported.length)
    {
        NSRange range = [exported rangeOfComposedCharacterSequencesForRange:NSMakeRange(offset, MIN(TGOnegramCloudSyncChunkLength, exported.length - offset))];
        [chunks addObject:[exported substringWithRange:range]];
        offset = NSMaxRange(range);
    }
    NSString *setId = [[NSString alloc] initWithFormat:@"%08x", arc4random()];
    SSignal *signal = [SSignal complete];
    for (NSUInteger index = 0; index < chunks.count; index++)
    {
        NSString *text = [[NSString alloc] initWithFormat:@"%@ v1 %@ %d/%d\n%@", TGOnegramCloudSyncTag, setId, (int)(index + 1), (int)chunks.count, chunks[index]];
        signal = [signal then:[self sendText:text]];
    }
    return [signal then:[SSignal single:@(chunks.count)]];
}

+ (SSignal *)latestCloudSettings
{
    TGTLDynamicObject *filter = [TGTLDynamicObject objectWithConstructor:@"inputMessagesFilterEmpty" fields:@{}];
    NSDictionary *parameters = @{@"peer": [self selfPeer], @"q": TGOnegramCloudSyncTag, @"filter": filter, @"min_date": @0, @"max_date": @0, @"offset_id": @0, @"add_offset": @0, @"limit": @100, @"max_id": @0, @"min_id": @0, @"hash": @0LL};
    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.search" parameters:parameters] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        NSMutableDictionary *sets = [[NSMutableDictionary alloc] init];
        NSMutableDictionary *setDates = [[NSMutableDictionary alloc] init];
        NSMutableDictionary *setCounts = [[NSMutableDictionary alloc] init];
        if ([result isKindOfClass:[TGTLDynamicObject class]])
        {
            for (TGTLDynamicObject *message in [result arrayField:@"messages"])
            {
                if (![message isKindOfClass:[TGTLDynamicObject class]])
                    continue;
                NSString *text = [message stringField:@"message"];
                NSRange lineBreak = [text rangeOfString:@"\n"];
                if (![text hasPrefix:TGOnegramCloudSyncTag] || lineBreak.location == NSNotFound)
                    continue;
                NSArray *header = [[text substringToIndex:lineBreak.location] componentsSeparatedByString:@" "];
                if (header.count != 4 || ![header[1] isEqualToString:@"v1"])
                    continue;
                NSArray *position = [header[3] componentsSeparatedByString:@"/"];
                if (position.count != 2)
                    continue;
                NSInteger index = [position[0] integerValue];
                NSInteger count = [position[1] integerValue];
                if (index < 1 || count < 1 || index > count || count > 200)
                    continue;
                NSString *setId = header[2];
                NSMutableDictionary *parts = sets[setId];
                if (parts == nil)
                {
                    parts = [[NSMutableDictionary alloc] init];
                    sets[setId] = parts;
                }
                parts[@(index)] = [text substringFromIndex:lineBreak.location + 1];
                setCounts[setId] = @(count);
                setDates[setId] = @(MAX([setDates[setId] intValue], [message int32Field:@"date"]));
            }
        }
        NSString *bestSetId = nil;
        for (NSString *setId in sets)
        {
            NSInteger count = [setCounts[setId] integerValue];
            if ((NSInteger)((NSDictionary *)sets[setId]).count != count)
                continue;
            if (bestSetId == nil || [setDates[setId] intValue] > [setDates[bestSetId] intValue])
                bestSetId = setId;
        }
        if (bestSetId == nil)
            return [SSignal single:nil];
        NSMutableString *joined = [[NSMutableString alloc] init];
        NSInteger count = [setCounts[bestSetId] integerValue];
        for (NSInteger index = 1; index <= count; index++)
            [joined appendString:sets[bestSetId][@(index)]];
        return [SSignal single:@{@"settings": joined, @"date": setDates[bestSetId]}];
    }];
}

@end
