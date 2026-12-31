#import "TGFormattedCaption.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityCashtag.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityPhone.h"

#import "TGModernSendCommonMessageActor.h"
#import "TGTLDynamic.h"

@implementation TGFormattedCaption

+ (NSDictionary *)classesOfPlainEntities
{
    return @{
        @"messageEntityMention": [TGMessageEntityMention class],
        @"messageEntityHashtag": [TGMessageEntityHashtag class],
        @"messageEntityCashtag": [TGMessageEntityCashtag class],
        @"messageEntityBotCommand": [TGMessageEntityBotCommand class],
        @"messageEntityUrl": [TGMessageEntityUrl class],
        @"messageEntityEmail": [TGMessageEntityEmail class],
        @"messageEntityPhone": [TGMessageEntityPhone class],
        @"messageEntityBold": [TGMessageEntityBold class],
        @"messageEntityItalic": [TGMessageEntityItalic class],
        @"messageEntityUnderline": [TGMessageEntityUnderline class],
        @"messageEntityStrike": [TGMessageEntityStrikethrough class],
        @"messageEntitySpoiler": [TGMessageEntitySpoiler class],
        @"messageEntityBlockquote": [TGMessageEntityBlockquote class],
        @"messageEntityCode": [TGMessageEntityCode class]
    };
}

+ (TGMessageEntity *)entityFromServerObject:(TGTLDynamicObject *)object
{
    int32_t offset = [object int32Field:@"offset"];
    int32_t length = [object int32Field:@"length"];
    if (offset < 0 || length <= 0)
        return nil;
    NSRange range = NSMakeRange((NSUInteger)offset, (NSUInteger)length);
    Class plainClass = [self classesOfPlainEntities][object.constructor];
    if (plainClass != nil)
        return [(TGMessageEntity *)[plainClass alloc] initWithRange:range];
    if ([object isConstructor:@"messageEntityPre"])
        return [[TGMessageEntityPre alloc] initWithRange:range language:[object stringField:@"language"]];
    if ([object isConstructor:@"messageEntityTextUrl"])
        return [[TGMessageEntityTextUrl alloc] initWithRange:range url:[object stringField:@"url"]];
    if ([object isConstructor:@"messageEntityMentionName"])
        return [[TGMessageEntityMentionName alloc] initWithRange:range userId:[object int64Field:@"user_id"]];
    if ([object isConstructor:@"messageEntityCustomEmoji"])
        return [[TGMessageEntityCustomEmoji alloc] initWithRange:range documentId:[object int64Field:@"document_id"]];
    if ([object isConstructor:@"messageEntityFormattedDate"])
        return [[TGMessageEntityFormattedDate alloc] initWithRange:range date:[object int32Field:@"date"] formatFlags:[object int32Field:@"flags"]];
    return nil;
}

+ (NSArray *)entitiesFromServerObjects:(NSArray *)objects
{
    NSMutableArray *entities = [[NSMutableArray alloc] init];
    for (id object in objects)
    {
        if (![object isKindOfClass:[TGTLDynamicObject class]])
            continue;
        TGMessageEntity *entity = [self entityFromServerObject:object];
        if (entity != nil)
            [entities addObject:entity];
    }
    return entities;
}

+ (NSArray *)inputObjectsForEntities:(NSArray *)entities
{
    return entities.count == 0 ? @[] : [TGModernSendCommonMessageActor convertEntities:entities];
}

+ (NSArray *)textCheckingResultsForText:(NSString *)text entities:(NSArray *)entities
{
    if (text.length == 0)
        return nil;
    return [TGMessage textCheckingResultsForText:text highlightMentionsAndTags:true highlightCommands:false entities:entities.count == 0 ? nil : entities];
}

@end
