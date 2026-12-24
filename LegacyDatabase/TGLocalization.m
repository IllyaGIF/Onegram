#import "TGLocalization.h"

#import "TGPluralization.h"

#import <pthread.h>

static NSDictionary *fallbackDict(NSString *code) {
    if (code == nil) {
        code = @"en";
    }
    static NSMutableDictionary *dicts = nil;
    static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
    pthread_mutex_lock(&lock);
    if (dicts == nil) {
        dicts = [[NSMutableDictionary alloc] init];
    }
    NSDictionary *dict = dicts[code];
    if (dict == nil) {
        NSBundle *bundle = [NSBundle bundleWithPath:[[NSBundle mainBundle] pathForResource:code ofType:@"lproj"]];
        NSString *path = [bundle pathForResource:@"Localizable" ofType:@"strings"];
        dict = [NSDictionary dictionaryWithContentsOfFile:path];
        if (dict == nil) {
            dict = @{};
        }
        dicts[code] = dict;
    }
    pthread_mutex_unlock(&lock);
    return dict;
}

static NSString *fallbackString(NSString *key, NSString *code) {
    NSString *value = fallbackDict(code)[key];
    if (value == nil) {
        return key;
    } else {
        return value;
    }
}

@interface TGLocalization () {
    NSDictionary *_strings;
}

@end

@implementation TGLocalization
    
- (instancetype)initWithVersion:(int32_t)version code:(NSString *)languageCode dict:(NSDictionary *)strings isActive:(bool)active {
    self = [super init];
    if (self != nil) {
        _version = version;
        _code = languageCode;
        _strings = strings;
        _isActive = active;
        
        NSString *primarySubtag = languageCode;
        NSRange separator = [languageCode rangeOfString:@"_"];
        if (separator.location != NSNotFound) {
            primarySubtag = [languageCode substringToIndex:separator.location];
        }
        const char *chars = [[primarySubtag lowercaseString] UTF8String];
        unsigned int hash = 0;
        while (*chars != 0) {
            hash = (hash << 8) + *chars;
            chars++;
        }
        _languageCodeHash = hash;
    }
    return self;
}
    
- (instancetype)initWithCoder:(NSCoder *)aDecoder {
    return [self initWithVersion:[aDecoder decodeInt32ForKey:@"version"] code:[aDecoder decodeObjectForKey:@"code"] dict:[aDecoder decodeObjectForKey:@"dict"] isActive:[aDecoder decodeBoolForKey:@"isActive"]];
}
    
- (void)encodeWithCoder:(NSCoder *)aCoder {
    [aCoder encodeInt32:_version forKey:@"version"];
    [aCoder encodeObject:_code forKey:@"code"];
    [aCoder encodeObject:_strings forKey:@"dict"];
    [aCoder encodeBool:_isActive forKey:@"isActive"];
}
    
- (TGLocalization *)mergedWith:(NSDictionary *)overrides version:(int32_t)version {
    NSMutableDictionary *combined = [[NSMutableDictionary alloc] initWithDictionary:_strings];
    [combined addEntriesFromDictionary:overrides];
    
    return [[TGLocalization alloc] initWithVersion:version code:_code dict:combined isActive:_isActive];
}
    
- (TGLocalization *)withUpdatedIsActive:(bool)isActive {
    return [[TGLocalization alloc] initWithVersion:_version code:_code dict:_strings isActive:isActive];
}
    
- (NSString *)get:(NSString *)key {
    if (key == nil) {
        return nil;
    }
    NSString *value = _strings[key];

    if (value != nil && value.length != 0) {
        return value;
    } else {
        return fallbackString(key, _code);
    }
}

- (NSString *)getPluralized:(NSString *)key count:(int32_t)count {
    NSString *suffix = nil;
    switch (TGPluralForm(_languageCodeHash, count)) {
        case TGPluralFormZero:
            suffix = @"_0";
            break;
        case TGPluralFormOne:
            suffix = @"_1";
            break;
        case TGPluralFormTwo:
            suffix = @"_2";
            break;
        case TGPluralFormFew:
            suffix = @"_3_10";
            break;
        case TGPluralFormMany:
            suffix = @"_many";
            break;
        case TGPluralFormOther:
            suffix = @"_any";
            break;
    }
    NSString *finalKey = [key stringByAppendingString:suffix];
    if (_strings[finalKey] == nil) {
        finalKey = [key stringByAppendingString:@"_any"];
    }
    
    return [[NSString alloc] initWithFormat:[self get:finalKey], [NSString stringWithFormat:@"%d", count]];
}

- (bool)contains:(NSString *)key {
    return _strings[key] != nil;
}

@end
