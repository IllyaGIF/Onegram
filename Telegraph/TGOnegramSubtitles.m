#import "TGOnegramSubtitles.h"

@interface TGOnegramSubtitleCue ()

- (instancetype)initWithStart:(NSTimeInterval)start end:(NSTimeInterval)end text:(NSString *)text;

@end

@implementation TGOnegramSubtitleCue

- (instancetype)initWithStart:(NSTimeInterval)start end:(NSTimeInterval)end text:(NSString *)text
{
    self = [super init];
    if (self != nil)
    {
        _start = start;
        _end = end;
        _text = text;
    }
    return self;
}

@end

static bool TGOnegramSubtitleParseTimestamp(NSString *string, NSTimeInterval *result)
{
    NSString *value = [[string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] stringByReplacingOccurrencesOfString:@"," withString:@"."];
    NSRange space = [value rangeOfString:@" "];
    if (space.location != NSNotFound)
        value = [value substringToIndex:space.location];
    NSArray *parts = [value componentsSeparatedByString:@":"];
    if (parts.count < 2 || parts.count > 3)
        return false;
    double total = 0.0;
    NSCharacterSet *notNumeric = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789."] invertedSet];
    for (NSString *part in parts)
    {
        bool numeric = part.length != 0 && [part rangeOfCharacterFromSet:notNumeric].location == NSNotFound;
        if (!numeric)
            return false;
        total = total * 60.0 + [part doubleValue];
    }
    *result = total;
    return true;
}

static NSString *TGOnegramSubtitleCleanText(NSString *text)
{
    NSMutableString *result = [[NSMutableString alloc] initWithCapacity:text.length];
    bool inTag = false;
    bool inBrace = false;
    for (NSUInteger index = 0; index < text.length; index++)
    {
        unichar c = [text characterAtIndex:index];
        if (c == '<')
            inTag = true;
        else if (c == '>' && inTag)
            inTag = false;
        else if (c == '{' && index + 1 < text.length && [text characterAtIndex:index + 1] == '\\')
            inBrace = true;
        else if (c == '}' && inBrace)
            inBrace = false;
        else if (!inTag && !inBrace)
            [result appendFormat:@"%C", c];
    }
    NSString *cleaned = [result stringByReplacingOccurrencesOfString:@"&amp;" withString:@"&"];
    cleaned = [cleaned stringByReplacingOccurrencesOfString:@"&lt;" withString:@"<"];
    cleaned = [cleaned stringByReplacingOccurrencesOfString:@"&gt;" withString:@">"];
    cleaned = [cleaned stringByReplacingOccurrencesOfString:@"&nbsp;" withString:@" "];
    return [cleaned stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

@implementation TGOnegramSubtitles

+ (bool)isSubtitleFileName:(NSString *)fileName
{
    NSString *extension = fileName.pathExtension.lowercaseString;
    return [extension isEqualToString:@"srt"] || [extension isEqualToString:@"vtt"];
}

+ (NSString *)stringFromData:(NSData *)data
{
    if (data.length == 0)
        return nil;
    NSString *string = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (string == nil)
        string = [[NSString alloc] initWithData:data encoding:NSUTF16StringEncoding];
    if (string == nil)
        string = [[NSString alloc] initWithData:data encoding:NSWindowsCP1251StringEncoding];
    if (string == nil)
        string = [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
    if ([string hasPrefix:@"﻿"])
        string = [string substringFromIndex:1];
    return string;
}

+ (instancetype)subtitlesWithData:(NSData *)data
{
    NSString *string = [self stringFromData:data];
    if (string.length == 0)
        return nil;
    string = [[string stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"] stringByReplacingOccurrencesOfString:@"\r" withString:@"\n"];
    NSArray *lines = [string componentsSeparatedByString:@"\n"];
    NSMutableArray *cues = [[NSMutableArray alloc] init];
    NSUInteger index = 0;
    while (index < lines.count)
    {
        NSString *line = lines[index];
        NSRange arrow = [line rangeOfString:@"-->"];
        if (arrow.location == NSNotFound)
        {
            index++;
            continue;
        }
        NSTimeInterval start = 0.0;
        NSTimeInterval end = 0.0;
        if (!TGOnegramSubtitleParseTimestamp([line substringToIndex:arrow.location], &start) || !TGOnegramSubtitleParseTimestamp([line substringFromIndex:NSMaxRange(arrow)], &end) || end <= start)
        {
            index++;
            continue;
        }
        index++;
        NSMutableArray *textLines = [[NSMutableArray alloc] init];
        while (index < lines.count && [lines[index] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]].length != 0)
        {
            if ([lines[index] rangeOfString:@"-->"].location != NSNotFound)
                break;
            [textLines addObject:lines[index]];
            index++;
        }
        NSString *text = TGOnegramSubtitleCleanText([textLines componentsJoinedByString:@"\n"]);
        if (text.length != 0)
            [cues addObject:[[TGOnegramSubtitleCue alloc] initWithStart:start end:end text:text]];
    }
    if (cues.count == 0)
        return nil;
    [cues sortUsingComparator:^NSComparisonResult(TGOnegramSubtitleCue *lhs, TGOnegramSubtitleCue *rhs)
    {
        if (lhs.start < rhs.start)
            return NSOrderedAscending;
        if (lhs.start > rhs.start)
            return NSOrderedDescending;
        return NSOrderedSame;
    }];
    TGOnegramSubtitles *subtitles = [[TGOnegramSubtitles alloc] init];
    subtitles->_cues = cues;
    return subtitles;
}

- (NSString *)textAtTime:(NSTimeInterval)time
{
    NSInteger low = 0;
    NSInteger high = (NSInteger)_cues.count - 1;
    NSInteger found = -1;
    while (low <= high)
    {
        NSInteger middle = (low + high) / 2;
        if (((TGOnegramSubtitleCue *)_cues[middle]).start <= time)
        {
            found = middle;
            low = middle + 1;
        }
        else
            high = middle - 1;
    }
    NSMutableArray *texts = [[NSMutableArray alloc] init];
    for (NSInteger index = found; index >= 0 && index > found - 8; index--)
    {
        TGOnegramSubtitleCue *cue = _cues[index];
        if (time >= cue.start && time < cue.end)
            [texts insertObject:cue.text atIndex:0];
    }
    return texts.count == 0 ? nil : [texts componentsJoinedByString:@"\n"];
}

@end
