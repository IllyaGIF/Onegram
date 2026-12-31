#import "OGCrashSymbols.h"
#import "../OnegramPlatform/OGPlatformVersion.h"

#import <objc/runtime.h>

#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/sysctl.h>

#ifndef LC_FUNCTION_STARTS
#define LC_FUNCTION_STARTS 0x26
#endif

static const NSUInteger OGCrashSymbolicationMaximumAttempts = 2;

#ifdef __LP64__
typedef struct mach_header_64 OGCrashImageHeader;
typedef struct segment_command_64 OGCrashImageSegment;
typedef struct section_64 OGCrashImageSection;
#define OG_CRASH_IMAGE_SEGMENT_COMMAND LC_SEGMENT_64
#else
typedef struct mach_header OGCrashImageHeader;
typedef struct segment_command OGCrashImageSegment;
typedef struct section OGCrashImageSection;
#define OG_CRASH_IMAGE_SEGMENT_COMMAND LC_SEGMENT
#endif

typedef struct {
    uintptr_t start;
    uintptr_t end;
    const uint8_t *functionStarts;
    size_t functionStartsLength;
    const uint8_t *categories;
    size_t categoriesLength;
    char uuid[37];
} OGCrashImageLayout;

typedef struct {
    uintptr_t address;
    uintptr_t lookup;
    uintptr_t symbol;
    uintptr_t functionStart;
    char *name;
} OGCrashSymbolQuery;

typedef struct {
    const char *name;
    const char *types;
    uintptr_t implementation;
} OGCrashCategoryMethod;

typedef struct {
    uint32_t entrySize;
    uint32_t count;
    OGCrashCategoryMethod methods[];
} OGCrashCategoryMethodList;

typedef struct {
    const char *name;
    const void *target;
    const OGCrashCategoryMethodList *instanceMethods;
    const OGCrashCategoryMethodList *classMethods;
} OGCrashCategory;

static bool OGCrashReadImageLayout(const struct mach_header *header, OGCrashImageLayout *layout)
{
    memset(layout, 0, sizeof(*layout));
    const uint8_t *commands = (const uint8_t *)header + sizeof(OGCrashImageHeader);
    const uint8_t *commandsEnd = commands + header->sizeofcmds;
    const OGCrashImageSegment *linkEdit = NULL;
    const struct linkedit_data_command *functionStarts = NULL;
    uintptr_t textAddress = 0;
    uintptr_t categoriesAddress = 0;
    const uint8_t *cursor = commands;
    for (uint32_t i = 0; i < header->ncmds && (size_t)(commandsEnd - cursor) >= sizeof(struct load_command); i++)
    {
        const struct load_command *command = (const struct load_command *)cursor;
        if (command->cmdsize < sizeof(*command) || command->cmdsize > (size_t)(commandsEnd - cursor))
            return false;
        if (command->cmd == OG_CRASH_IMAGE_SEGMENT_COMMAND && command->cmdsize >= sizeof(OGCrashImageSegment))
        {
            const OGCrashImageSegment *segment = (const OGCrashImageSegment *)command;
            if (strncmp(segment->segname, SEG_TEXT, sizeof(segment->segname)) == 0)
            {
                textAddress = (uintptr_t)segment->vmaddr;
                layout->start = (uintptr_t)header;
                layout->end = layout->start + (uintptr_t)segment->vmsize;
            }
            else if (strncmp(segment->segname, SEG_LINKEDIT, sizeof(segment->segname)) == 0)
                linkEdit = segment;
            const OGCrashImageSection *sections = (const OGCrashImageSection *)(segment + 1);
            size_t capacity = (command->cmdsize - sizeof(OGCrashImageSegment)) / sizeof(OGCrashImageSection);
            for (uint32_t index = 0; index < segment->nsects && index < capacity; index++)
            {
                if (strncmp(sections[index].sectname, "__objc_catlist", sizeof(sections[index].sectname)) == 0)
                {
                    categoriesAddress = (uintptr_t)sections[index].addr;
                    layout->categoriesLength = (size_t)sections[index].size;
                }
            }
        }
        else if (command->cmd == LC_FUNCTION_STARTS && command->cmdsize >= sizeof(struct linkedit_data_command))
            functionStarts = (const struct linkedit_data_command *)command;
        else if (command->cmd == LC_UUID && command->cmdsize >= sizeof(struct uuid_command))
        {
            const uint8_t *uuid = ((const struct uuid_command *)command)->uuid;
            snprintf(layout->uuid, sizeof(layout->uuid), "%02x%02x%02x%02x-%02x%02x-%02x%02x-%02x%02x-%02x%02x%02x%02x%02x%02x", uuid[0], uuid[1], uuid[2], uuid[3], uuid[4], uuid[5], uuid[6], uuid[7], uuid[8], uuid[9], uuid[10], uuid[11], uuid[12], uuid[13], uuid[14], uuid[15]);
        }
        cursor += command->cmdsize;
    }
    if (layout->end <= layout->start)
        return false;
    uintptr_t slide = layout->start - textAddress;
    if (categoriesAddress != 0)
        layout->categories = (const uint8_t *)(categoriesAddress + slide);
    if (linkEdit != NULL && functionStarts != NULL && functionStarts->dataoff >= linkEdit->fileoff &&
        (uint64_t)functionStarts->dataoff + functionStarts->datasize <= (uint64_t)linkEdit->fileoff + linkEdit->filesize)
    {
        layout->functionStarts = (const uint8_t *)((uintptr_t)linkEdit->vmaddr + slide + (uintptr_t)(functionStarts->dataoff - linkEdit->fileoff));
        layout->functionStartsLength = functionStarts->datasize;
    }
    return true;
}

static OGCrashSymbolQuery *OGCrashQueryForSymbol(OGCrashSymbolQuery *queries, size_t count, uintptr_t symbol)
{
    size_t low = 0;
    size_t high = count;
    while (low < high)
    {
        size_t middle = low + (high - low) / 2;
        if (queries[middle].lookup < symbol)
            low = middle + 1;
        else
            high = middle;
    }
    return low < count && queries[low].symbol < symbol ? &queries[low] : NULL;
}

static void OGCrashAssignSymbol(OGCrashSymbolQuery *query, uintptr_t symbol, char *name)
{
    if (name == NULL)
        return;
    free(query->name);
    query->name = name;
    query->symbol = symbol;
}

static void OGCrashOfferMethod(const OGCrashImageLayout *layout, OGCrashSymbolQuery *queries, size_t count, uintptr_t implementation, char kind, const char *className, const char *categoryName, const char *selector)
{
    uintptr_t symbol = implementation & ~(uintptr_t)1;
    if (symbol < layout->start || symbol >= layout->end || className == NULL || selector == NULL)
        return;
    OGCrashSymbolQuery *query = OGCrashQueryForSymbol(queries, count, symbol);
    if (query == NULL)
        return;
    char *name = NULL;
    int length = categoryName == NULL ? asprintf(&name, "%c[%s %s]", kind, className, selector) : asprintf(&name, "%c[%s(%s) %s]", kind, className, categoryName, selector);
    OGCrashAssignSymbol(query, symbol, length < 0 ? NULL : name);
}

static void OGCrashOfferClass(const OGCrashImageLayout *layout, OGCrashSymbolQuery *queries, size_t count, Class target, char kind, const char *className)
{
    unsigned int methodCount = 0;
    Method *methods = class_copyMethodList(target, &methodCount);
    for (unsigned int index = 0; index < methodCount; index++)
        OGCrashOfferMethod(layout, queries, count, (uintptr_t)method_getImplementation(methods[index]), kind, className, NULL, sel_getName(method_getName(methods[index])));
    free(methods);
}

static void OGCrashOfferCategoryMethods(const OGCrashImageLayout *layout, OGCrashSymbolQuery *queries, size_t count, const OGCrashCategoryMethodList *list, char kind, const char *className, const char *categoryName)
{
    if (list == NULL || (list->entrySize & 0xffff0000) != 0 || (list->entrySize & ~(uint32_t)3) != sizeof(OGCrashCategoryMethod))
        return;
    for (uint32_t index = 0; index < list->count; index++)
        OGCrashOfferMethod(layout, queries, count, list->methods[index].implementation, kind, className, categoryName, list->methods[index].name);
}

static void OGCrashOfferObjectiveCMethods(const OGCrashImageLayout *layout, const char *path, bool includeCategories, OGCrashSymbolQuery *queries, size_t count)
{
    unsigned int classCount = 0;
    const char **names = objc_copyClassNamesForImage(path, &classCount);
    for (unsigned int index = 0; index < classCount; index++)
    {
        Class target = (Class)objc_getClass(names[index]);
        if (target == Nil)
            continue;
        OGCrashOfferClass(layout, queries, count, target, '-', names[index]);
        OGCrashOfferClass(layout, queries, count, object_getClass(target), '+', names[index]);
    }
    free(names);
    if (!includeCategories || layout->categories == NULL)
        return;
    const OGCrashCategory *const *categories = (const OGCrashCategory *const *)(const void *)layout->categories;
    for (size_t index = 0; index < layout->categoriesLength / sizeof(*categories); index++)
    {
        const OGCrashCategory *category = categories[index];
        if (category == NULL || category->target == NULL)
            continue;
        const char *className = class_getName((__bridge Class)category->target);
        OGCrashOfferCategoryMethods(layout, queries, count, category->instanceMethods, '-', className, category->name);
        OGCrashOfferCategoryMethods(layout, queries, count, category->classMethods, '+', className, category->name);
    }
}

static bool OGCrashOfferExportedSymbols(const OGCrashImageLayout *layout, OGCrashSymbolQuery *queries, size_t count)
{
    bool complete = true;
    for (size_t index = 0; index < count; index++)
    {
        OGCrashSymbolQuery *query = &queries[index];
        Dl_info info;
        memset(&info, 0, sizeof(info));
        uintptr_t symbol = dladdr((const void *)query->lookup, &info) == 0 ? 0 : (uintptr_t)info.dli_saddr & ~(uintptr_t)1;
        if (info.dli_sname == NULL || symbol < layout->start || symbol > query->lookup || strcmp(info.dli_sname, "<redacted>") == 0)
        {
            complete = false;
            continue;
        }
        if (symbol > query->symbol)
            OGCrashAssignSymbol(query, symbol, strdup(info.dli_sname));
    }
    return complete;
}

static void OGCrashLocateFunctionStarts(const OGCrashImageLayout *layout, OGCrashSymbolQuery *queries, size_t count)
{
    const uint8_t *cursor = layout->functionStarts;
    const uint8_t *end = cursor + layout->functionStartsLength;
    uintptr_t address = layout->start;
    uintptr_t previous = 0;
    size_t index = 0;
    while (cursor < end && index < count)
    {
        uintptr_t delta = 0;
        unsigned int shift = 0;
        uint8_t byte = 0;
        do
        {
            byte = *cursor++;
            if (shift < sizeof(delta) * 8)
                delta |= (uintptr_t)(byte & 0x7f) << shift;
            shift += 7;
        } while ((byte & 0x80) != 0 && cursor < end);
        if (delta == 0)
            break;
        address += delta;
        uintptr_t start = address & ~(uintptr_t)1;
        while (index < count && queries[index].lookup < start)
            queries[index++].functionStart = previous;
        previous = start;
    }
    while (index < count)
        queries[index++].functionStart = previous;
}

static NSString *OGCrashQueryDescription(const OGCrashSymbolQuery *query)
{
    NSString *name = query->name == NULL ? nil : [NSString stringWithUTF8String:query->name];
    if (query->functionStart > query->symbol)
    {
        unsigned long offset = (unsigned long)(query->address - query->functionStart);
        return name == nil ? [NSString stringWithFormat:@"[function+0x%lx]", offset] : [NSString stringWithFormat:@"[function+0x%lx after %@]", offset, name];
    }
    return name == nil ? nil : [NSString stringWithFormat:@"[%@+0x%lx]", name, (unsigned long)(query->address - query->symbol)];
}

static bool OGCrashPathIsSystem(NSString *path)
{
    return [path hasPrefix:@"/System/"] || [path hasPrefix:@"/usr/lib/"];
}

@interface OGCrashSymbolImage : NSObject
{
@public
    const struct mach_header *_header;
    OGCrashImageLayout _layout;
}

@property (nonatomic, strong) NSString *path;
@property (nonatomic, strong) NSMutableSet *frames;
@property (nonatomic, strong) NSDictionary *symbols;

@end

@implementation OGCrashSymbolImage

- (void)resolveFrames
{
    NSArray *ordered = [[self.frames allObjects] sortedArrayUsingSelector:@selector(compare:)];
    size_t count = ordered.count;
    OGCrashSymbolQuery *queries = count == 0 ? NULL : (OGCrashSymbolQuery *)calloc(count, sizeof(OGCrashSymbolQuery));
    if (queries == NULL)
        return;
    for (size_t index = 0; index < count; index++)
    {
        unsigned long long frame = [[ordered objectAtIndex:index] unsignedLongLongValue];
        queries[index].address = _layout.start + (uintptr_t)(frame >> 1);
        queries[index].lookup = queries[index].address - ((frame & 1) != 0 ? 0 : 1);
    }

    Dl_info info;
    memset(&info, 0, sizeof(info));
    const char *path = dladdr(_header, &info) != 0 && info.dli_fname != NULL ? info.dli_fname : self.path.fileSystemRepresentation;
    bool isSystem = OGCrashPathIsSystem(self.path);
    if (!OGCrashOfferExportedSymbols(&_layout, queries, count) || !isSystem)
        OGCrashOfferObjectiveCMethods(&_layout, path, !isSystem, queries, count);
    if (_layout.functionStarts != NULL)
        OGCrashLocateFunctionStarts(&_layout, queries, count);

    NSMutableDictionary *symbols = [[NSMutableDictionary alloc] init];
    const OGCrashSymbolQuery *nearest = NULL;
    for (size_t index = 0; index < count; index++)
    {
        OGCrashSymbolQuery query = queries[index];
        if (query.name != NULL && (nearest == NULL || query.symbol >= nearest->symbol))
            nearest = &queries[index];
        else if (nearest != NULL)
        {
            query.name = nearest->name;
            query.symbol = nearest->symbol;
        }
        NSString *description = OGCrashQueryDescription(&query);
        if (description != nil)
            [symbols setObject:description forKey:[ordered objectAtIndex:index]];
    }
    for (size_t index = 0; index < count; index++)
        free(queries[index].name);
    free(queries);
    self.symbols = symbols;
}

@end

static bool OGCrashCharacterEndsImageName(unichar character)
{
    return character == ' ' || character == '\t' || character == '=' || character == ',' || character == '[';
}

static bool OGCrashCharacterIsHexadecimal(unichar character)
{
    return (character >= '0' && character <= '9') || (character >= 'a' && character <= 'f') || (character >= 'A' && character <= 'F');
}

static void OGCrashEnumerateFrames(NSString *line, void (^visitor)(NSUInteger end, NSString *image, NSNumber *frame))
{
    bool startsWithProgramCounter = [line hasPrefix:@"CRASH pc_image="] || [line hasPrefix:@"CRASH thread_pc="] || [line rangeOfString:@" frames="].location != NSNotFound;
    bool isFirst = true;
    NSUInteger position = 0;
    while (position < line.length)
    {
        NSRange marker = [line rangeOfString:@"+0x" options:0 range:NSMakeRange(position, line.length - position)];
        if (marker.location == NSNotFound)
            break;
        NSUInteger start = marker.location;
        while (start > position && !OGCrashCharacterEndsImageName([line characterAtIndex:start - 1]))
            start--;
        NSUInteger digits = NSMaxRange(marker);
        NSUInteger end = digits;
        while (end < line.length && OGCrashCharacterIsHexadecimal([line characterAtIndex:end]))
            end++;
        if (start < marker.location && end > digits)
        {
            unsigned long long offset = strtoull([[line substringWithRange:NSMakeRange(digits, end - digits)] UTF8String], NULL, 16);
            bool isProgramCounter = isFirst && startsWithProgramCounter;
            if (offset != 0)
                visitor(end, [line substringWithRange:NSMakeRange(start, marker.location - start)], [NSNumber numberWithUnsignedLongLong:(offset << 1) | (isProgramCounter ? 1 : 0)]);
            isFirst = false;
        }
        position = end;
    }
}

static NSDictionary *OGCrashReportedImageIdentifiers(NSArray *lines)
{
    NSMutableDictionary *identifiers = [[NSMutableDictionary alloc] init];
    NSString *executablePrefix = @"CRASH executable_uuid=";
    for (NSString *line in lines)
    {
        if ([line hasPrefix:executablePrefix])
        {
            [identifiers setObject:[line substringFromIndex:executablePrefix.length] forKey:@"Telegram"];
            continue;
        }
        NSRange identifier = [line rangeOfString:@" uuid=" options:NSBackwardsSearch];
        NSRange slide = [line rangeOfString:@" slide="];
        NSRange address = [line rangeOfString:@" 0x"];
        if (identifier.location == NSNotFound || slide.location == NSNotFound || address.location == NSNotFound || address.location == 0)
            continue;
        [identifiers setObject:[line substringFromIndex:NSMaxRange(identifier)] forKey:[line substringToIndex:address.location]];
    }
    return identifiers;
}

static NSString *OGCrashSystemBuild(void)
{
    char build[64] = {0};
    size_t size = sizeof(build) - 1;
    return sysctlbyname("kern.osversion", build, &size, NULL, 0) == 0 && build[0] != 0 ? [NSString stringWithUTF8String:build] : nil;
}

static NSDictionary *OGCrashMatchingImages(NSArray *lines)
{
    NSDictionary *identifiers = OGCrashReportedImageIdentifiers(lines);
    NSString *systemBuild = OGCrashSystemBuild();
    bool sameSystem = systemBuild != nil && [lines containsObject:[@"CRASH system_build=" stringByAppendingString:systemBuild]];
    NSMutableDictionary *images = [[NSMutableDictionary alloc] init];
    uint32_t count = _dyld_image_count();
    for (uint32_t index = 0; index < count; index++)
    {
        const struct mach_header *header = _dyld_get_image_header(index);
        const char *name = _dyld_get_image_name(index);
        NSString *path = name == NULL ? nil : [NSString stringWithUTF8String:name];
        if (header == NULL || path == nil)
            continue;
        OGCrashSymbolImage *image = [[OGCrashSymbolImage alloc] init];
        if (!OGCrashReadImageLayout(header, &image->_layout))
            continue;
        bool isExecutable = header->filetype == MH_EXECUTE;
        NSString *imageName = [path lastPathComponent];
        NSString *reported = [identifiers objectForKey:isExecutable ? @"Telegram" : imageName];
        if (reported == nil ? !(sameSystem && OGCrashPathIsSystem(path)) : ![reported isEqualToString:[NSString stringWithUTF8String:image->_layout.uuid]])
            continue;
        image->_header = header;
        image.path = path;
        image.frames = [[NSMutableSet alloc] init];
        if (isExecutable)
            [images setObject:image forKey:@"Telegram"];
        if (isExecutable || [images objectForKey:imageName] == nil)
            [images setObject:image forKey:imageName];
    }
    return images;
}

static NSString *OGCrashTextByResolvingFrames(NSString *text)
{
    NSArray *lines = [text componentsSeparatedByString:@"\n"];
    NSDictionary *images = OGCrashMatchingImages(lines);
    for (NSString *line in lines)
    {
        OGCrashEnumerateFrames(line, ^(__unused NSUInteger end, NSString *imageName, NSNumber *frame)
        {
            OGCrashSymbolImage *image = [images objectForKey:imageName];
            if (image != nil && ([frame unsignedLongLongValue] >> 1) < image->_layout.end - image->_layout.start)
                [image.frames addObject:frame];
        });
    }
    for (OGCrashSymbolImage *image in [NSSet setWithArray:[images allValues]])
    {
        @autoreleasepool
        {
            [image resolveFrames];
        }
    }

    __block NSUInteger resolvedCount = 0;
    __block NSUInteger frameCount = 0;
    NSMutableArray *resolvedLines = [[NSMutableArray alloc] initWithCapacity:lines.count + 1];
    for (NSString *line in lines)
    {
        NSMutableString *resolvedLine = [[NSMutableString alloc] init];
        __block NSUInteger copied = 0;
        OGCrashEnumerateFrames(line, ^(NSUInteger end, NSString *imageName, NSNumber *frame)
        {
            frameCount++;
            OGCrashSymbolImage *image = [images objectForKey:imageName];
            NSString *symbol = [image.symbols objectForKey:frame];
            if (symbol == nil)
                return;
            [resolvedLine appendString:[line substringWithRange:NSMakeRange(copied, end - copied)]];
            [resolvedLine appendString:symbol];
            copied = end;
            resolvedCount++;
        });
        [resolvedLine appendString:[line substringFromIndex:copied]];
        [resolvedLines addObject:resolvedLine];
    }
    if ([[resolvedLines lastObject] length] == 0)
        [resolvedLines removeLastObject];
    [resolvedLines addObject:[NSString stringWithFormat:@"CRASH symbolication=on_device resolved_frames=%lu total_frames=%lu\n", (unsigned long)resolvedCount, (unsigned long)frameCount]];
    return [resolvedLines componentsJoinedByString:@"\n"];
}

NSString *OGCrashSymbolicatedText(NSString *text)
{
    if (text.length == 0)
        return text;
    OGCrashImageLayout layout;
    const struct mach_header *executable = OGPlatformExecutableImage(NULL);
    if (executable == NULL || !OGCrashReadImageLayout(executable, &layout))
        return text;
    NSString *attemptsPath = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"crash-symbolication-%s", layout.uuid]];
    NSUInteger attempts = [[NSData dataWithContentsOfFile:attemptsPath] length];
    if (attempts >= OGCrashSymbolicationMaximumAttempts)
        return [text stringByAppendingString:@"\nCRASH symbolication=skipped_after_failed_attempts\n"];
    if (![[NSMutableData dataWithLength:attempts + 1] writeToFile:attemptsPath atomically:true])
        return [text stringByAppendingString:@"\nCRASH symbolication=skipped_attempts_not_recorded\n"];
    NSString *resolved = OGCrashTextByResolvingFrames(text);
    [[NSFileManager defaultManager] removeItemAtPath:attemptsPath error:nil];
    return resolved;
}

NSString *OGCrashTextFromData(NSData *data)
{
    if (data == nil)
        return nil;
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (text != nil)
        return text;
    NSMutableString *recovered = [[NSMutableString alloc] init];
    const uint8_t *bytes = data.bytes;
    NSUInteger length = data.length;
    NSUInteger position = 0;
    while (position < length)
    {
        const uint8_t *newline = memchr(bytes + position, '\n', length - position);
        NSUInteger end = newline == NULL ? length : (NSUInteger)(newline - bytes) + 1;
        NSString *line = [[NSString alloc] initWithBytes:bytes + position length:end - position encoding:NSUTF8StringEncoding];
        if (line == nil)
            line = [[NSString alloc] initWithBytes:bytes + position length:end - position encoding:NSISOLatin1StringEncoding];
        if (line != nil)
            [recovered appendString:line];
        position = end;
    }
    return recovered;
}
