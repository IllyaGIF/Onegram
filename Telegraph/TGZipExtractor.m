#import "TGZipExtractor.h"

#import <zlib.h>

static const uint32_t TGZipEndSignature = 0x06054b50;
static const uint32_t TGZipCentralSignature = 0x02014b50;
static const uint32_t TGZipLocalSignature = 0x04034b50;
static const NSUInteger TGZipEndRecordSize = 22;
static const NSUInteger TGZipCentralRecordSize = 46;
static const NSUInteger TGZipLocalRecordSize = 30;
static const NSUInteger TGZipMaximumCommentSize = 0xffff;
static const uint32_t TGZipMaximumEntrySize = 128 * 1024 * 1024;
static const uint16_t TGZipMethodStored = 0;
static const uint16_t TGZipMethodDeflated = 8;

static uint16_t TGZipRead16(const uint8_t *bytes)
{
    return (uint16_t)(bytes[0] | (bytes[1] << 8));
}

static uint32_t TGZipRead32(const uint8_t *bytes)
{
    return (uint32_t)bytes[0] | ((uint32_t)bytes[1] << 8) | ((uint32_t)bytes[2] << 16) | ((uint32_t)bytes[3] << 24);
}

@implementation TGZipExtractor

+ (const uint8_t *)endRecordInArchive:(NSData *)archive
{
    if (archive.length < TGZipEndRecordSize)
        return NULL;
    const uint8_t *bytes = archive.bytes;
    NSUInteger latestOffset = archive.length - TGZipEndRecordSize;
    NSUInteger earliestOffset = latestOffset > TGZipMaximumCommentSize ? latestOffset - TGZipMaximumCommentSize : 0;
    for (NSUInteger offset = latestOffset + 1; offset > earliestOffset; offset--)
    {
        if (TGZipRead32(bytes + offset - 1) == TGZipEndSignature)
            return bytes + offset - 1;
    }
    return NULL;
}

+ (bool)isSafePath:(NSString *)path
{
    return path.length != 0 && ![path hasPrefix:@"/"] && ![[path pathComponents] containsObject:@".."];
}

+ (NSData *)inflatedData:(NSData *)compressed size:(uint32_t)size
{
    NSMutableData *result = [[NSMutableData alloc] initWithLength:size];
    z_stream stream;
    memset(&stream, 0, sizeof(stream));
    if (result == nil || inflateInit2(&stream, -MAX_WBITS) != Z_OK)
        return nil;
    stream.next_in = (Bytef *)compressed.bytes;
    stream.avail_in = (uInt)compressed.length;
    stream.next_out = result.mutableBytes;
    stream.avail_out = size;
    int status = inflate(&stream, Z_FINISH);
    bool finished = status == Z_STREAM_END && stream.total_out == size;
    inflateEnd(&stream);
    return finished ? result : nil;
}

+ (bool)extractEntry:(const uint8_t *)entry fromArchive:(NSData *)archive toPath:(NSString *)path
{
    uint16_t method = TGZipRead16(entry + 10);
    uint32_t checksum = TGZipRead32(entry + 16);
    uint32_t compressedSize = TGZipRead32(entry + 20);
    uint32_t size = TGZipRead32(entry + 24);
    uint64_t localOffset = TGZipRead32(entry + 42);
    if (size > TGZipMaximumEntrySize || localOffset + TGZipLocalRecordSize > archive.length)
        return false;

    const uint8_t *local = (const uint8_t *)archive.bytes + localOffset;
    if (TGZipRead32(local) != TGZipLocalSignature)
        return false;
    uint64_t dataOffset = localOffset + TGZipLocalRecordSize + TGZipRead16(local + 26) + TGZipRead16(local + 28);
    if (dataOffset + compressedSize > archive.length)
        return false;

    NSData *contents = [archive subdataWithRange:NSMakeRange((NSUInteger)dataOffset, compressedSize)];
    if (method == TGZipMethodDeflated)
        contents = [self inflatedData:contents size:size];
    else if (method != TGZipMethodStored)
        return false;
    if (contents == nil || contents.length != size || (uint32_t)crc32(crc32(0, Z_NULL, 0), contents.bytes, (uInt)contents.length) != checksum)
        return false;

    [[NSFileManager defaultManager] createDirectoryAtPath:[path stringByDeletingLastPathComponent] withIntermediateDirectories:true attributes:nil error:NULL];
    return [contents writeToFile:path atomically:true];
}

+ (bool)extractArchiveAtPath:(NSString *)archivePath toDirectory:(NSString *)directory
{
    NSData *archive = [[NSData alloc] initWithContentsOfFile:archivePath options:NSDataReadingMappedIfSafe error:NULL];
    const uint8_t *end = [self endRecordInArchive:archive];
    if (end == NULL)
        return false;

    const uint8_t *bytes = archive.bytes;
    uint16_t entryCount = TGZipRead16(end + 10);
    uint64_t offset = TGZipRead32(end + 16);
    for (uint16_t index = 0; index < entryCount; index++)
    {
        if (offset + TGZipCentralRecordSize > archive.length || TGZipRead32(bytes + offset) != TGZipCentralSignature)
            return false;
        const uint8_t *entry = bytes + offset;
        uint16_t nameLength = TGZipRead16(entry + 28);
        uint64_t nextOffset = offset + TGZipCentralRecordSize + nameLength + TGZipRead16(entry + 30) + TGZipRead16(entry + 32);
        if (nextOffset > archive.length)
            return false;
        offset = nextOffset;

        NSString *name = [[NSString alloc] initWithBytes:entry + TGZipCentralRecordSize length:nameLength encoding:NSUTF8StringEncoding];
        if (![self isSafePath:name])
            return false;
        if ([name hasSuffix:@"/"])
            continue;
        @autoreleasepool
        {
            if (![self extractEntry:entry fromArchive:archive toPath:[directory stringByAppendingPathComponent:name]])
                return false;
        }
    }
    return entryCount != 0;
}

@end
