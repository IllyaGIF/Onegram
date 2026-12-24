#import "TGOnegramLyrics.h"
#import <libxml/HTMLparser.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGMusicPlayer.h"
#import <QuartzCore/QuartzCore.h>
#import "TGMusicPlayerItemSignals.h"

#import "../OnegramCore/OGCoreHTTPSFetch.h"
#import "../OnegramCore/OGCoreJSON.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGDocumentMediaAttachment.h"

@interface TGOnegramLyricsLookup : NSObject
@property (atomic) bool cancelled;
@property (nonatomic) bool libraryUnavailable;
@property (nonatomic) bool failed;
@property (nonatomic) bool limited;
@property (nonatomic, strong) NSMutableData *body;
@end

@implementation TGOnegramLyricsLookup
@end

static int TGOnegramLyricsCancelled(void *context)
{
    return [(__bridge TGOnegramLyricsLookup *)context cancelled];
}

static int TGOnegramLyricsReceive(void *context, const uint8_t *bytes, size_t length, int64_t __unused expected)
{
    TGOnegramLyricsLookup *lookup = (__bridge TGOnegramLyricsLookup *)context;
    [lookup.body appendBytes:bytes length:length];
    return lookup.cancelled ? 1 : 0;
}

@interface TGOnegramLyricsLine ()

@property (nonatomic) NSTimeInterval time;
@property (nonatomic, strong) NSString *text;

@end

@implementation TGOnegramLyricsLine

@end

@interface TGOnegramLyricsResult ()

@property (nonatomic, strong) NSArray *lines;
@property (nonatomic) bool synced;
@property (nonatomic) bool instrumental;
@property (nonatomic, strong) NSString *source;

@end

@implementation TGOnegramLyricsResult

+ (NSArray *)cuesFromLines:(NSMutableArray *)syncedLines
{
    [syncedLines sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(TGOnegramLyricsLine *left, TGOnegramLyricsLine *right)
    {
        return left.time < right.time ? NSOrderedAscending : (left.time > right.time ? NSOrderedDescending : NSOrderedSame);
    }];
    NSMutableArray *cues = [NSMutableArray array];
    for (TGOnegramLyricsLine *line in syncedLines)
    {
        TGOnegramLyricsLine *cue = cues.lastObject;
        if (!cue || line.time - cue.time > 0.05)
            [cues addObject:line];
        else if (!cue.text.length)
        {
            cue.time = line.time;
            cue.text = line.text;
        }
        else if (line.text.length && ![[cue.text componentsSeparatedByString:@"\n"] containsObject:line.text])
            cue.text = [cue.text stringByAppendingFormat:@"\n%@", line.text];
    }
    return cues;
}

+ (instancetype)resultWithTimeline:(NSArray *)timeline
{
    NSMutableArray *lines = [NSMutableArray arrayWithCapacity:timeline.count];
    for (NSDictionary *entry in timeline)
    {
        if (![entry isKindOfClass:[NSDictionary class]] || ![entry[@"at"] respondsToSelector:@selector(doubleValue)] || ![entry[@"text"] isKindOfClass:[NSString class]])
            continue;
        NSTimeInterval time = [entry[@"at"] doubleValue];
        if (!isfinite(time) || time < 0)
            continue;
        TGOnegramLyricsLine *line = [[TGOnegramLyricsLine alloc] init];
        line.time = time;
        line.text = entry[@"text"];
        [lines addObject:line];
    }
    if (!lines.count)
        return nil;
    TGOnegramLyricsResult *result = [[self alloc] init];
    result.lines = [self cuesFromLines:lines];
    result.synced = true;
    return result;
}

- (NSInteger)lineForStatus:(TGMusicPlayerStatus *)status nextDelay:(NSTimeInterval *)nextDelay
{
    *nextDelay = 0;
    if (!_synced || !isfinite(status.duration) || status.duration <= 0 || !isfinite(status.offset))
        return -1;
    double rate = MAX(0.1, (double)status.rate);
    double elapsed = status.paused ? 0 : MAX(0.0, CACurrentMediaTime() - status.timestamp) * rate;
    double time = MIN((double)status.duration, (double)status.offset * status.duration + elapsed);
    NSInteger low = 0;
    NSInteger high = (NSInteger)_lines.count;
    while (low < high)
    {
        NSInteger middle = low + (high - low) / 2;
        if (((TGOnegramLyricsLine *)_lines[middle]).time <= time)
            low = middle + 1;
        else
            high = middle;
    }
    if (!status.paused && low < (NSInteger)_lines.count)
        *nextDelay = MAX(0.01, (((TGOnegramLyricsLine *)_lines[low]).time - time) / rate);
    return low - 1;
}

- (NSString *)plainText
{
    NSMutableArray *texts = [[NSMutableArray alloc] init];
    for (TGOnegramLyricsLine *line in _lines)
        [texts addObject:line.text];
    return [texts componentsJoinedByString:@"\n"];
}

@end

static void TGCollectGeniusText(xmlNodePtr node, bool inside, NSMutableString *text)
{
    for (; node != NULL; node = node->next)
    {
        if (node->type == XML_TEXT_NODE && inside && node->content != NULL)
        {
            NSString *value = [NSString stringWithUTF8String:(const char *)node->content];
            if (value != nil)
                [text appendString:value];
        }
        if (node->type != XML_ELEMENT_NODE || xmlHasProp(node, BAD_CAST "data-exclude-from-selection") ||
            xmlStrEqual(node->name, BAD_CAST "script") || xmlStrEqual(node->name, BAD_CAST "style") ||
            xmlStrEqual(node->name, BAD_CAST "button") || xmlStrEqual(node->name, BAD_CAST "noscript"))
            continue;
        if (inside && xmlStrEqual(node->name, BAD_CAST "br"))
            [text appendString:@"\n"];
        bool container = false;
        if (!inside && xmlStrEqual(node->name, BAD_CAST "div"))
        {
            xmlChar *flag = xmlGetProp(node, BAD_CAST "data-lyrics-container");
            container = xmlStrEqual(flag, BAD_CAST "true");
            xmlFree(flag);
        }
        TGCollectGeniusText(node->children, inside || container, text);
        if (container)
            [text appendString:@"\n"];
    }
}

@implementation TGOnegramLyrics

+ (NSString *)cacheDirectory
{
    NSString *directory = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, true).firstObject stringByAppendingPathComponent:@"onegram-lyrics"];
    [[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:true attributes:nil error:NULL];
    return directory;
}

+ (NSString *)normalizedName:(NSString *)name
{
    NSMutableString *result = [[NSMutableString alloc] init];
    NSString *lowercase = [name lowercaseString];
    NSCharacterSet *allowed = [NSCharacterSet alphanumericCharacterSet];
    for (NSUInteger index = 0; index < lowercase.length; index++)
    {
        unichar character = [lowercase characterAtIndex:index];
        if ([allowed characterIsMember:character])
            [result appendFormat:@"%C", character];
        else if (result.length != 0 && ![result hasSuffix:@"-"])
            [result appendString:@"-"];
    }
    if ([result hasSuffix:@"-"])
        [result deleteCharactersInRange:NSMakeRange(result.length - 1, 1)];
    return result;
}

+ (NSString *)cleanLabel:(NSString *)label
{
    NSString *text = [label stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    if ([@[@"unknown artist", @"unknown title", @"<unknown>", @"неизвестный исполнитель", @"без названия"] containsObject:text.lowercaseString])
        return @"";
    return text;
}

+ (NSArray *)metadataForItem:(TGMusicPlayerItem *)item
{
    NSString *artist = [self cleanLabel:item.performer];
    NSString *title = [self cleanLabel:item.title];
    if (title.length == 0 && [item.media isKindOfClass:[TGDocumentMediaAttachment class]])
    {
        NSString *filename = [(TGDocumentMediaAttachment *)item.media fileName];
        title = [self cleanLabel:[[filename lastPathComponent] stringByDeletingPathExtension]];
    }
    if ([@[@"mp3", @"m4a", @"flac", @"aac", @"opus", @"wav", @"ogg"] containsObject:title.pathExtension.lowercaseString])
        title = title.stringByDeletingPathExtension;
    title = [title stringByReplacingOccurrencesOfString:@"_" withString:@" "];
    for (NSString *delimiter in @[@" - ", @" – ", @" — "])
    {
        NSRange split = [title rangeOfString:delimiter];
        if (split.location == NSNotFound)
            continue;
        NSString *prefix = [self cleanLabel:[title substringToIndex:split.location]];
        NSString *suffix = [self cleanLabel:[title substringFromIndex:NSMaxRange(split)]];
        if (prefix.length != 0 && suffix.length != 0 && (artist.length == 0 || [[self normalizedName:artist] isEqualToString:[self normalizedName:prefix]]))
        {
            if (artist.length == 0)
                artist = prefix;
            title = suffix;
            break;
        }
    }
    return @[[self cleanLabel:title], artist];
}

+ (NSString *)cachePathForItem:(TGMusicPlayerItem *)item
{
    NSArray *metadata = [self metadataForItem:item];
    if ([metadata[0] length] == 0)
        return nil;
    NSString *name = [NSString stringWithFormat:@"%@--%@--%d", [self normalizedName:metadata[1]], [self normalizedName:metadata[0]], (int)item.duration];
    if ([name lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 180)
        name = [TGStringUtils md5:name];
    return [[self cacheDirectory] stringByAppendingPathComponent:[name stringByAppendingPathExtension:@"lrc"]];
}

+ (NSString *)cachePathForItem:(TGMusicPlayerItem *)item duration:(int32_t)duration
{
    NSString *path = [self cachePathForItem:item];
    if (path == nil)
        return nil;
    NSString *identity = [NSString stringWithFormat:@"%@|%lld|%@|%d", path.lastPathComponent, (long long)item.conversationId, item.key, (int)duration];
    NSString *filename = [[TGStringUtils md5:identity] stringByAppendingPathExtension:@"lrc"];
    return [path.stringByDeletingLastPathComponent stringByAppendingPathComponent:filename];
}

+ (bool)parseTimeTag:(NSString *)tag time:(NSTimeInterval *)time
{
    NSArray *components = [tag componentsSeparatedByString:@":"];
    if (components.count < 2 || components.count > 3)
        return false;
    NSCharacterSet *invalid = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789.,"] invertedSet];
    double total = 0.0;
    for (NSString *component in components)
    {
        if (component.length == 0 || [component rangeOfCharacterFromSet:invalid].location != NSNotFound)
            return false;
        total = total * 60.0 + [[component stringByReplacingOccurrencesOfString:@"," withString:@"."] doubleValue];
    }
    if (time != NULL)
        *time = total;
    return true;
}

+ (TGOnegramLyricsResult *)resultWithText:(NSString *)text source:(NSString *)source
{
    NSString *normalized = [[text stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"] stringByReplacingOccurrencesOfString:@"\r" withString:@"\n"];
    if ([normalized stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length == 0)
        return nil;

    NSMutableArray *syncedLines = [[NSMutableArray alloc] init];
    NSMutableArray *plainLines = [[NSMutableArray alloc] init];
    NSTimeInterval offset = 0.0;
    NSCharacterSet *whitespace = [NSCharacterSet whitespaceCharacterSet];

    NSArray *previousTimes = nil;
    NSUInteger timedRows = 0;
    for (NSString *rawLine in [normalized componentsSeparatedByString:@"\n"])
    {
        NSString *remaining = [rawLine stringByTrimmingCharactersInSet:whitespace];
        NSMutableArray *times = [[NSMutableArray alloc] init];
        bool metadata = false;
        while (![source isEqualToString:@"Genius"] && [remaining hasPrefix:@"["])
        {
            NSRange closing = [remaining rangeOfString:@"]"];
            if (closing.location == NSNotFound)
                break;
            NSString *tag = [remaining substringWithRange:NSMakeRange(1, closing.location - 1)];
            NSTimeInterval time = 0.0;
            if ([self parseTimeTag:tag time:&time])
                [times addObject:@(time)];
            else
            {
                NSRange separator = [tag rangeOfString:@":"];
                if (separator.location == NSNotFound)
                    break;
                NSString *key = [[tag substringToIndex:separator.location] lowercaseString];
                if ([key isEqualToString:@"offset"])
                    offset = [[tag substringFromIndex:separator.location + 1] doubleValue] / 1000.0;
                metadata = true;
            }
            remaining = [[remaining substringFromIndex:closing.location + 1] stringByTrimmingCharactersInSet:whitespace];
        }
        if (metadata && times.count == 0)
            continue;

        NSMutableString *cleaned = [[NSMutableString alloc] initWithString:remaining];
        while (true)
        {
            NSRange opening = [cleaned rangeOfString:@"<"];
            if (opening.location == NSNotFound)
                break;
            NSRange closing = [cleaned rangeOfString:@">" options:0 range:NSMakeRange(opening.location, cleaned.length - opening.location)];
            if (closing.location == NSNotFound || ![self parseTimeTag:[cleaned substringWithRange:NSMakeRange(opening.location + 1, closing.location - opening.location - 1)] time:NULL])
                break;
            [cleaned deleteCharactersInRange:NSMakeRange(opening.location, closing.location - opening.location + 1)];
        }
        NSString *lineText = [cleaned stringByTrimmingCharactersInSet:whitespace];

        timedRows += times.count;
        if (times.count == 0 && lineText.length && previousTimes.count && ![lineText hasPrefix:@"["])
            [times addObjectsFromArray:previousTimes];
        previousTimes = times;
        for (NSNumber *time in times)
        {
            TGOnegramLyricsLine *line = [[TGOnegramLyricsLine alloc] init];
            line.time = [time doubleValue];
            line.text = lineText;
            [syncedLines addObject:line];
        }
        TGOnegramLyricsLine *plainLine = [[TGOnegramLyricsLine alloc] init];
        plainLine.time = -1.0;
        plainLine.text = lineText;
        [plainLines addObject:plainLine];
    }

    TGOnegramLyricsResult *result = [[TGOnegramLyricsResult alloc] init];
    result.source = source;
    if (timedRows >= 2)
    {
        if (offset != 0.0)
        {
            for (TGOnegramLyricsLine *line in syncedLines)
                line.time = MAX(0.0, line.time - offset);
        }
        result.lines = [TGOnegramLyricsResult cuesFromLines:syncedLines];
        result.synced = true;
    }
    else
    {
        while (plainLines.count != 0 && ((TGOnegramLyricsLine *)plainLines.lastObject).text.length == 0)
            [plainLines removeLastObject];
        while (plainLines.count != 0 && ((TGOnegramLyricsLine *)plainLines[0]).text.length == 0)
            [plainLines removeObjectAtIndex:0];
        result.lines = plainLines;
    }
    return result.lines.count == 0 ? nil : result;
}

+ (NSString *)stringWithContentsOfTextFile:(NSString *)path
{
    NSData *data = [[NSData alloc] initWithContentsOfFile:path];
    if (data.length == 0)
        return nil;
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (text == nil)
        text = [[NSString alloc] initWithData:data encoding:NSUTF16StringEncoding];
    if (text == nil)
        text = [[NSString alloc] initWithData:data encoding:NSWindowsCP1251StringEncoding];
    return text;
}

+ (TGOnegramLyricsResult *)sidecarLyricsForPath:(NSString *)path
{
    if (path.length == 0)
        return nil;
    NSString *base = [path stringByDeletingPathExtension];
    for (NSString *extension in @[@"lrc", @"LRC", @"txt"])
    {
        NSString *candidate = [base stringByAppendingPathExtension:extension];
        if ([candidate isEqualToString:path] || ![[NSFileManager defaultManager] fileExistsAtPath:candidate])
            continue;
        TGOnegramLyricsResult *result = [self resultWithText:[self stringWithContentsOfTextFile:candidate] source:TGLocalized(@"OnegramLyrics.SourceFile")];
        if (result != nil)
            return result;
    }
    return nil;
}

+ (TGOnegramLyricsResult *)embeddedLyricsForPath:(NSString *)path
{
    Class assetClass = NSClassFromString(@"AVURLAsset");
    if (path.length == 0 || assetClass == Nil || ![[NSFileManager defaultManager] fileExistsAtPath:path])
        return nil;
    id asset = [[assetClass alloc] initWithURL:[NSURL fileURLWithPath:path] options:nil];
    if (![asset respondsToSelector:NSSelectorFromString(@"lyrics")])
        return nil;
    id lyrics = [asset valueForKey:@"lyrics"];
    if (![lyrics isKindOfClass:[NSString class]])
        return nil;
    return [self resultWithText:lyrics source:TGLocalized(@"OnegramLyrics.SourceTags")];
}

+ (NSString *)queryValue:(NSString *)value
{
    return [TGStringUtils stringByEscapingForURL:value ?: @""];
}

+ (NSData *)dataForPath:(NSString *)path host:(const char *)host html:(bool)html lookup:(TGOnegramLyricsLookup *)lookup
{
    bool library = strcmp(host, "lrclib.net") == 0;
    if (lookup.cancelled || (library && lookup.libraryUnavailable))
        return nil;
    NSString *version = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    NSString *client = [NSString stringWithFormat:@"Onegram/%@ (https://github.com/Sneemok)", version ?: @"iOS"];
    NSString *agent = [@"User-Agent: " stringByAppendingString:client];
    const char *headers[] = {agent.UTF8String, html ? "Accept: text/html" : "Accept: application/json", NULL};
    lookup.body = [NSMutableData data];
    OGCoreFetchRequest request = {0};
    request.host = host;
    request.port = 443;
    request.path = path.UTF8String;
    request.headers = headers;
    request.idleTimeoutSeconds = 8;
    request.maximumBodyLength = 4 * 1024 * 1024;
    request.receiveBody = TGOnegramLyricsReceive;
    request.isCancelled = TGOnegramLyricsCancelled;
    request.context = (__bridge void *)lookup;
    OGCoreFetchHead head = {0};
    OGCoreFetchStatus status = OGCoreHTTPSFetch(&request, &head);
    if (lookup.cancelled)
        return nil;
    NSData *body = lookup.body;
    if (status == OGCoreFetchStatusTLS || status == OGCoreFetchStatusCertificate)
    {
        NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"https://%s%@", request.host, path]];
        if (url != nil)
        {
            NSMutableURLRequest *native = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:8];
            [native setValue:client forHTTPHeaderField:@"User-Agent"];
            [native setValue:(html ? @"text/html" : @"application/json") forHTTPHeaderField:@"Accept"];
            NSURLResponse *response = nil;
            body = [NSURLConnection sendSynchronousRequest:native returningResponse:&response error:NULL];
            if (lookup.cancelled)
                return nil;
            if ([response isKindOfClass:[NSHTTPURLResponse class]] && body.length <= request.maximumBodyLength)
            {
                status = OGCoreFetchStatusOK;
                head.statusCode = [(NSHTTPURLResponse *)response statusCode];
            }
        }
    }
    if (status == OGCoreFetchStatusOK && head.statusCode == 404)
        return nil;
    if (status == OGCoreFetchStatusOK && head.statusCode == 200)
        return body;
    lookup.failed = true;
    if (head.statusCode == 429)
        lookup.limited = true;
    if (library && head.statusCode != 400)
        lookup.libraryUnavailable = true;
    TGLog(@"Lyrics request failed host=%s status=%d http=%d", request.host, (int)status, head.statusCode);
    return nil;
}

+ (id)jsonForPath:(NSString *)path library:(bool)library lookup:(TGOnegramLyricsLookup *)lookup
{
    NSData *body = [self dataForPath:path host:library ? "lrclib.net" : "api.lyrics.ovh" html:false lookup:lookup];
    if (body == nil)
        return nil;
    id json = OGCoreJSONObjectWithData(body, NULL);
    if ([path hasPrefix:@"/api/search?"] ? [json isKindOfClass:[NSArray class]] : [json isKindOfClass:[NSDictionary class]])
        return json;
    lookup.failed = true;
    if (library)
        lookup.libraryUnavailable = true;
    return nil;
}

+ (TGOnegramLyricsResult *)resultWithLibraryRecord:(NSDictionary *)record
{
    if (![record isKindOfClass:[NSDictionary class]])
        return nil;
    NSString *synced = [record[@"syncedLyrics"] isKindOfClass:[NSString class]] ? record[@"syncedLyrics"] : nil;
    NSString *plain = [record[@"plainLyrics"] isKindOfClass:[NSString class]] ? record[@"plainLyrics"] : nil;
    TGOnegramLyricsResult *result = [self resultWithText:synced source:@"LRCLIB"];
    if (result == nil)
        result = [self resultWithText:plain source:@"LRCLIB"];
    if (result == nil && [record[@"instrumental"] respondsToSelector:@selector(boolValue)] && [record[@"instrumental"] boolValue])
    {
        result = [[TGOnegramLyricsResult alloc] init];
        result.instrumental = true;
        result.lines = @[];
        result.source = @"LRCLIB";
    }
    return result;
}

+ (NSString *)titleByRemovingDecorations:(NSString *)title
{
    NSMutableString *result = [[NSMutableString alloc] initWithString:title ?: @""];
    for (NSArray *pair in @[@[@"(", @")"], @[@"[", @"]"]])
    {
        while (true)
        {
            NSRange opening = [result rangeOfString:pair[0]];
            if (opening.location == NSNotFound)
                break;
            NSRange closing = [result rangeOfString:pair[1] options:0 range:NSMakeRange(opening.location, result.length - opening.location)];
            if (closing.location == NSNotFound)
                break;
            [result deleteCharactersInRange:NSMakeRange(opening.location, closing.location - opening.location + 1)];
        }
    }
    for (NSString *marker in @[@" feat.", @" feat ", @" ft.", @" ft ", @" featuring "])
    {
        NSRange featuring = [result rangeOfString:marker options:NSCaseInsensitiveSearch];
        if (featuring.location != NSNotFound)
            [result deleteCharactersInRange:NSMakeRange(featuring.location, result.length - featuring.location)];
    }
    NSMutableArray *words = [[NSMutableArray alloc] init];
    for (NSString *word in [result componentsSeparatedByString:@" "])
    {
        if (word.length != 0)
            [words addObject:word];
    }
    return [[words componentsJoinedByString:@" "] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

+ (TGOnegramLyricsResult *)searchTitle:(NSString *)title artist:(NSString *)artist duration:(int32_t)duration lookup:(TGOnegramLyricsLookup *)lookup
{
    NSMutableString *path = [NSMutableString stringWithFormat:@"/api/search?track_name=%@", [self queryValue:title]];
    if (artist.length != 0)
        [path appendFormat:@"&artist_name=%@", [self queryValue:artist]];
    NSArray *records = [self jsonForPath:path library:true lookup:lookup];
    NSString *wanted = [self normalizedName:title];
    NSString *performer = [self normalizedName:artist];
    NSDictionary *best = nil;
    double bestScore = -1;
    for (NSDictionary *record in records)
    {
        if (![record isKindOfClass:[NSDictionary class]] || ![record[@"trackName"] isKindOfClass:[NSString class]])
            continue;
        NSString *name = record[@"trackName"];
        bool exact = [[self normalizedName:name] isEqualToString:wanted];
        if (!exact && ![[self normalizedName:[self titleByRemovingDecorations:name]] isEqualToString:wanted])
            continue;
        NSString *candidate = [record[@"artistName"] isKindOfClass:[NSString class]] ? [self normalizedName:record[@"artistName"]] : @"";
        bool sameArtist = performer.length != 0 && [candidate isEqualToString:performer];
        if (performer.length != 0 && !sameArtist && ![[candidate stringByAppendingString:@"-"] hasPrefix:[performer stringByAppendingString:@"-"]])
            continue;
        bool synced = [record[@"syncedLyrics"] isKindOfClass:[NSString class]] && [record[@"syncedLyrics"] length] != 0;
        bool plain = [record[@"plainLyrics"] isKindOfClass:[NSString class]] && [record[@"plainLyrics"] length] != 0;
        if (!synced && !plain)
            continue;
        double seconds = [record[@"duration"] respondsToSelector:@selector(doubleValue)] ? [record[@"duration"] doubleValue] : 0;
        bool comparable = duration > 0 && isfinite(seconds) && seconds > 0;
        double delta = comparable ? fabs(seconds - duration) : 0;
        if (delta > 12 && (!exact || !sameArtist))
            continue;
        double score = (exact ? 6 : 0) + (sameArtist ? 5 : 0) + (synced ? 2 : 0);
        if (comparable)
        {
            score += 5.0 / (1.0 + delta);
            if (synced && delta <= 2.0)
                score += 5.0;
        }
        if (score > bestScore)
        {
            best = record;
            bestScore = score;
        }
    }
    return [self resultWithLibraryRecord:best];
}

+ (int)geniusMatch:(NSString *)name wanted:(NSString *)wanted
{
    if (![name isKindOfClass:[NSString class]] || wanted.length == 0)
        return 0;
    if ([[self normalizedName:name] isEqualToString:wanted])
        return 2;
    return [[self normalizedName:[self titleByRemovingDecorations:name]] isEqualToString:wanted] ? 1 : 0;
}

+ (TGOnegramLyricsResult *)geniusTitle:(NSString *)title artist:(NSString *)artist lookup:(TGOnegramLyricsLookup *)lookup
{
    NSString *track = [self titleByRemovingDecorations:title];
    NSString *performer = [self titleByRemovingDecorations:artist];
    if (!track.length)
        track = title;
    if (!performer.length)
        performer = artist;
    NSString *wanted = [self normalizedName:track];
    NSString *singer = [self normalizedName:performer];
    if (!wanted.length)
        return nil;
    NSString *query = performer.length ? [NSString stringWithFormat:@"%@ %@", performer, track] : track;
    NSString *path = [@"/api/search/song?q=" stringByAppendingString:[self queryValue:query]];
    NSData *body = [self dataForPath:path host:"genius.com" html:false lookup:lookup];
    if (body == nil)
        return nil;
    id json = OGCoreJSONObjectWithData(body, NULL);
    id response = [json isKindOfClass:[NSDictionary class]] ? json[@"response"] : nil;
    id sections = [response isKindOfClass:[NSDictionary class]] ? response[@"sections"] : nil;
    if (![sections isKindOfClass:[NSArray class]])
    {
        lookup.failed = true;
        return nil;
    }
    NSString *best = nil;
    int bestScore = 0;
    for (NSDictionary *section in sections)
    {
        if (![section isKindOfClass:[NSDictionary class]] || ![section[@"type"] isEqual:@"song"] || ![section[@"hits"] isKindOfClass:[NSArray class]])
            continue;
        for (NSDictionary *hit in section[@"hits"])
        {
            NSDictionary *song = [hit isKindOfClass:[NSDictionary class]] ? hit[@"result"] : nil;
            if (![song isKindOfClass:[NSDictionary class]])
                continue;
            NSString *slug = song[@"path"];
            if (![slug isKindOfClass:[NSString class]] || ![slug hasPrefix:@"/"] || ![slug hasSuffix:@"-lyrics"] ||
                [slug rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.%"] invertedSet] options:0 range:NSMakeRange(1, slug.length - 1)].location != NSNotFound)
                continue;
            NSDictionary *primary = song[@"primary_artist"];
            int artistScore = [primary isKindOfClass:[NSDictionary class]] ? [self geniusMatch:primary[@"name"] wanted:singer] : 0;
            int titleScore = [self geniusMatch:song[@"title"] wanted:wanted];
            if (!titleScore || (singer.length && !artistScore))
                continue;
            int score = titleScore + artistScore;
            if (score > bestScore)
            {
                bestScore = score;
                best = slug;
            }
        }
    }
    if (!best)
        return nil;
    NSData *page = [self dataForPath:best host:"genius.com" html:true lookup:lookup];
    if (!page.length || lookup.cancelled)
        return nil;
    htmlDocPtr document = htmlReadMemory(page.bytes, (int)page.length, NULL, "UTF-8", HTML_PARSE_NONET | HTML_PARSE_NOERROR | HTML_PARSE_NOWARNING | HTML_PARSE_RECOVER);
    NSMutableString *text = [NSMutableString string];
    if (document != NULL)
    {
        TGCollectGeniusText(xmlDocGetRootElement(document), false, text);
        xmlFreeDoc(document);
    }
    TGOnegramLyricsResult *result = [self resultWithText:text source:@"Genius"];
    if (result == nil)
        lookup.failed = true;
    return result;
}

+ (TGOnegramLyricsResult *)remoteTitle:(NSString *)title artist:(NSString *)artist duration:(int32_t)duration lookup:(TGOnegramLyricsLookup *)lookup
{
    TGOnegramLyricsResult *result = [self searchTitle:title artist:artist duration:duration lookup:lookup];
    if (result != nil)
        return result;
    NSString *shortTitle = [self titleByRemovingDecorations:title];
    NSString *shortArtist = [self titleByRemovingDecorations:artist];
    if (shortTitle.length == 0)
        shortTitle = title;
    if (shortArtist.length == 0)
        shortArtist = artist;
    if (![shortTitle isEqualToString:title] || ![shortArtist isEqualToString:artist])
        result = [self searchTitle:shortTitle artist:shortArtist duration:duration lookup:lookup];
    if (result == nil && shortArtist.length == 0)
        return [self geniusTitle:title artist:artist lookup:lookup];
    if (result != nil)
        return result;
    NSMutableString *path = [NSMutableString stringWithFormat:@"/api/get?artist_name=%@&track_name=%@", [self queryValue:shortArtist], [self queryValue:shortTitle]];
    if (duration > 0 && duration <= 3600)
        [path appendFormat:@"&duration=%d", (int)duration];
    result = [self resultWithLibraryRecord:[self jsonForPath:path library:true lookup:lookup]];
    if (result != nil)
        return result;
    NSString *fallback = [NSString stringWithFormat:@"/v1/%@/%@", [self queryValue:shortArtist], [self queryValue:shortTitle]];
    NSDictionary *record = [self jsonForPath:fallback library:false lookup:lookup];
    result = [record[@"lyrics"] isKindOfClass:[NSString class]] ? [self resultWithText:record[@"lyrics"] source:@"lyrics.ovh"] : nil;
    return result ?: [self geniusTitle:title artist:artist lookup:lookup];
}

+ (TGOnegramLyricsResult *)cachedLyricsAtPath:(NSString *)path
{
    NSString *cached = [self stringWithContentsOfTextFile:path];
    if (cached.length == 0)
        return nil;
    NSRange separator = [cached rangeOfString:@"\n"];
    if (separator.location == NSNotFound)
        return nil;
    return [self resultWithText:[cached substringFromIndex:NSMaxRange(separator)] source:[cached substringToIndex:separator.location]];
}

+ (TGOnegramLyricsResult *)loadLyricsForItem:(TGMusicPlayerItem *)item duration:(int32_t)duration lookup:(TGOnegramLyricsLookup *)lookup
{
    NSString *path = [TGMusicPlayerItemSignals pathForItem:item];
    TGOnegramLyricsResult *result = [self sidecarLyricsForPath:path];
    if (result != nil)
        return result;

    NSArray *metadata = [self metadataForItem:item];
    NSString *title = metadata[0];
    NSString *performer = metadata[1];
    NSString *cachePath = title.length != 0 ? [self cachePathForItem:item duration:duration] : nil;
    if (cachePath != nil)
    {
        result = [self cachedLyricsAtPath:cachePath];
        if (result != nil)
            return result;
    }

    result = [self embeddedLyricsForPath:path];
    if (result == nil && title.length != 0 && !lookup.cancelled)
        result = [self remoteTitle:title artist:performer duration:duration lookup:lookup];
    if (lookup.cancelled)
        return nil;

    if (result == nil && cachePath != nil && lookup.failed)
    {
        if (duration > 0)
            result = [self cachedLyricsAtPath:[self cachePathForItem:item duration:0]];
        return result ?: [self cachedLyricsAtPath:[self cachePathForItem:item]];
    }

    if (result != nil && !result.instrumental && cachePath != nil)
    {
        NSMutableString *stored = [[NSMutableString alloc] initWithFormat:@"%@\n", result.source ?: @""];
        for (TGOnegramLyricsLine *line in result.lines)
        {
            if (result.synced)
            {
                long long milliseconds = llround(line.time * 1000);
                for (NSString *part in [line.text componentsSeparatedByString:@"\n"])
                    [stored appendFormat:@"[%02lld:%02lld.%03lld]%@\n", milliseconds / 60000, milliseconds / 1000 % 60, milliseconds % 1000, part];
            }
            else
                [stored appendFormat:@"%@\n", line.text];
        }
        [stored writeToFile:cachePath atomically:true encoding:NSUTF8StringEncoding error:NULL];
    }
    return result;
}

+ (SSignal *)lyricsForItem:(TGMusicPlayerItem *)item
{
    return [self lyricsForItem:item geniusOnly:false];
}

+ (SSignal *)lyricsForItem:(TGMusicPlayerItem *)item geniusOnly:(bool)geniusOnly
{
    return [self lyricsForItem:item geniusOnly:geniusOnly duration:item.duration];
}

+ (SSignal *)lyricsForItem:(TGMusicPlayerItem *)item geniusOnly:(bool)geniusOnly duration:(int32_t)duration
{
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        TGOnegramLyricsLookup *lookup = [[TGOnegramLyricsLookup alloc] init];
        SBlockDisposable *disposable = [[SBlockDisposable alloc] initWithBlock:^{ lookup.cancelled = true; }];
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^
        {
            TGOnegramLyricsResult *result = nil;
            if (geniusOnly)
            {
                NSArray *metadata = [self metadataForItem:item];
                result = [self geniusTitle:metadata[0] artist:metadata[1] lookup:lookup];
            }
            else
                result = [self loadLyricsForItem:item duration:duration lookup:lookup];
            if (lookup.cancelled)
                return;
            if (result != nil)
            {
                [subscriber putNext:result];
                [subscriber putCompletion];
            }
            else
            {
                NSString *key = lookup.limited ? @"OnegramLyrics.Limited" : lookup.failed ? @"OnegramLyrics.Unavailable" : @"OnegramLyrics.NotFound";
                if (![[self metadataForItem:item][0] length])
                    key = @"OnegramLyrics.NoTitle";
                [subscriber putError:key];
            }
        });
        return disposable;
    }];
}

+ (void)forgetLyricsForItem:(TGMusicPlayerItem *)item
{
    [self forgetLyricsForItem:item duration:item.duration];
}

+ (void)forgetLyricsForItem:(TGMusicPlayerItem *)item duration:(int32_t)duration
{
    NSString *path = [self cachePathForItem:item];
    if (path == nil)
        return;
    NSFileManager *files = [NSFileManager defaultManager];
    [files removeItemAtPath:path error:NULL];
    [files removeItemAtPath:[self cachePathForItem:item duration:0] error:NULL];
    if (duration > 0)
        [files removeItemAtPath:[self cachePathForItem:item duration:duration] error:NULL];
}

@end
