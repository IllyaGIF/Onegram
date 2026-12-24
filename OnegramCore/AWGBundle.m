#import "AWGBundle.h"
#import "AWGCrypto.h"
#import "OGCoreJSON.h"
#import "VLESSEncoding.h"

#include <zlib.h>

static NSString * const AWGBundleScheme = @"vpn://";

enum {
    AWGBundleDocumentLimit = 4 * 1024 * 1024,
    AWGBundleFrameMagic = 1984,
    AWGBundleFrameHeader = 8,
    AWGBundleFrameTextLimit = 8192
};

static NSString *AWGBundleTrimmed(NSString *text) {
    NSCharacterSet *spacing = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    NSString *trimmed = [text stringByTrimmingCharactersInSet:spacing];
    if ([trimmed hasPrefix:@"\uFEFF"]) trimmed = [[trimmed substringFromIndex:1] stringByTrimmingCharactersInSet:spacing];
    return trimmed;
}

static NSData *AWGBundleDecodeBase64(NSString *text) {
    NSData *source = [text dataUsingEncoding:NSASCIIStringEncoding allowLossyConversion:NO];
    if (!source.length) return nil;
    NSMutableData *decoded = [NSMutableData dataWithLength:source.length];
    size_t length = 0;
    if (!VLDecodeBase64Bytes(source.bytes, source.length, decoded.mutableBytes, decoded.length, &length) || !length) return nil;
    [decoded setLength:length];
    return decoded;
}

static NSData *AWGBundleInflate(NSData *packed) {
    if (packed.length < 6) return nil;
    const uint8_t *bytes = packed.bytes;
    NSUInteger declared = ((NSUInteger)bytes[0] << 24) | ((NSUInteger)bytes[1] << 16) | ((NSUInteger)bytes[2] << 8) | bytes[3];
    NSUInteger capacity = declared < 1024 ? 1024 : declared > AWGBundleDocumentLimit ? AWGBundleDocumentLimit : declared;
    NSMutableData *output = [NSMutableData dataWithLength:capacity];
    z_stream stream;
    memset(&stream, 0, sizeof(stream));
    stream.next_in = (Bytef *)(bytes + 4);
    stream.avail_in = (uInt)(packed.length - 4);
    if (inflateInit(&stream) != Z_OK) return nil;
    int result = Z_OK;
    for (;;) {
        stream.next_out = (Bytef *)output.mutableBytes + stream.total_out;
        stream.avail_out = (uInt)(output.length - stream.total_out);
        result = inflate(&stream, Z_NO_FLUSH);
        if (result == Z_STREAM_END || (result != Z_OK && result != Z_BUF_ERROR) || stream.avail_out != 0) break;
        if (output.length >= AWGBundleDocumentLimit) break;
        [output setLength:MIN(output.length * 2, (NSUInteger)AWGBundleDocumentLimit)];
    }
    NSUInteger produced = stream.total_out;
    inflateEnd(&stream);
    if (result != Z_STREAM_END || !produced) return nil;
    [output setLength:produced];
    return output;
}

@implementation AWGBundle

+ (BOOL)isBundleText:(NSString *)text {
    if (![text isKindOfClass:[NSString class]]) return NO;
    NSString *trimmed = AWGBundleTrimmed(text);
    if ([trimmed rangeOfString:AWGBundleScheme options:NSCaseInsensitiveSearch | NSAnchoredSearch].location == 0)
        return trimmed.length > AWGBundleScheme.length;
    return [trimmed hasPrefix:@"{"] &&
        ([trimmed rangeOfString:@"\"containers\""].location != NSNotFound || [trimmed rangeOfString:@"\"last_config\""].location != NSNotFound ||
         [trimmed rangeOfString:@"\"auth_data\""].location != NSNotFound);
}

+ (NSDictionary *)documentFromData:(NSData *)data {
    if (!data.length || data.length > AWGBundleDocumentLimit) return nil;
    NSData *json = ((const uint8_t *)data.bytes)[0] == '{' ? data : AWGBundleInflate(data);
    id document = json ? OGCoreJSONObjectWithData(json, NULL) : nil;
    return [document isKindOfClass:[NSDictionary class]] ? document : nil;
}

+ (NSDictionary *)documentFromText:(NSString *)text {
    if (![self isBundleText:text]) return nil;
    NSString *trimmed = AWGBundleTrimmed(text);
    if (trimmed.length > AWGBundleDocumentLimit) return nil;
    if ([trimmed hasPrefix:@"{"]) return [self documentFromData:[trimmed dataUsingEncoding:NSUTF8StringEncoding]];
    return [self documentFromData:AWGBundleDecodeBase64([trimmed substringFromIndex:AWGBundleScheme.length])];
}

@end

@implementation AWGBundleFrames {
    NSMutableArray *_parts;
    NSUInteger _length;
}

- (instancetype)init {
    self = [super init];
    if (self) _parts = [[NSMutableArray alloc] init];
    return self;
}

- (void)dealloc {
    [_parts release];
    [super dealloc];
}

- (void)reset {
    [_parts removeAllObjects];
    _received = 0;
    _expected = 0;
    _length = 0;
}

- (AWGBundleFrame)addText:(NSString *)text {
    NSString *trimmed = [text isKindOfClass:[NSString class]] ? AWGBundleTrimmed(text) : nil;
    if (trimmed.length < 8 || trimmed.length > AWGBundleFrameTextLimit) return AWGBundleFrameForeign;
    NSData *frame = AWGBundleDecodeBase64(trimmed);
    if (frame.length < AWGBundleFrameHeader) return AWGBundleFrameForeign;
    const uint8_t *bytes = frame.bytes;
    NSUInteger count = bytes[2], index = bytes[3];
    NSUInteger body = ((NSUInteger)bytes[4] << 24) | ((NSUInteger)bytes[5] << 16) | ((NSUInteger)bytes[6] << 8) | bytes[7];
    if ((((NSUInteger)bytes[0] << 8) | bytes[1]) != AWGBundleFrameMagic || !count || index >= count || body != frame.length - AWGBundleFrameHeader)
        return AWGBundleFrameForeign;
    if (_expected != count) {
        [self reset];
        _expected = count;
        for (NSUInteger i = 0; i < count; i++) [_parts addObject:[NSNull null]];
    }
    if ([_parts objectAtIndex:index] == [NSNull null]) {
        if (_length + body > AWGBundleDocumentLimit) {
            [self reset];
            return AWGBundleFrameForeign;
        }
        [_parts replaceObjectAtIndex:index withObject:[frame subdataWithRange:NSMakeRange(AWGBundleFrameHeader, body)]];
        _length += body;
        _received++;
    }
    return _received == _expected ? AWGBundleFrameComplete : AWGBundleFramePart;
}

- (NSString *)joinedText {
    if (!_expected || _received != _expected || !_length) return nil;
    NSMutableData *joined = [NSMutableData dataWithCapacity:_length];
    for (NSData *part in _parts) [joined appendData:part];
    if (((const uint8_t *)joined.bytes)[0] == '{') return [[[NSString alloc] initWithData:joined encoding:NSUTF8StringEncoding] autorelease];
    return [AWGBundleScheme stringByAppendingString:[AWGCrypto base64Encode:joined]];
}

@end
