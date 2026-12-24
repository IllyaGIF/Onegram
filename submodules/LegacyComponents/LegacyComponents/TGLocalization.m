#import "TGLocalization.h"

#import "TGPluralization.h"

#import <pthread.h>

static pthread_mutex_t fallbackDictsMutex = PTHREAD_MUTEX_INITIALIZER;

typedef struct {
    char signature[4];
    uint32_t count;
} TGLocalizationTableHeader;

typedef struct {
    uint32_t keyOffset;
    uint32_t keyLength;
    uint32_t valueOffset;
    uint32_t valueLength;
} TGLocalizationTableEntry;

@interface TGLocalizationTable : NSObject {
    NSData *_data;
    const uint8_t *_bytes;
    const TGLocalizationTableEntry *_entries;
    uint32_t _count;
    NSMutableDictionary *_values;
    pthread_mutex_t _valuesLock;
}

- (instancetype)initWithPath:(NSString *)path;
- (NSString *)stringForKey:(NSString *)key;

@end

@implementation TGLocalizationTable

- (instancetype)initWithPath:(NSString *)path {
    self = [super init];
    if (self != nil) {
        pthread_mutex_init(&_valuesLock, NULL);
        _values = [[NSMutableDictionary alloc] init];
        _data = path == nil ? nil : [[NSData alloc] initWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:nil];
        if (![self readEntries]) {
            return nil;
        }
    }
    return self;
}

- (void)dealloc {
    pthread_mutex_destroy(&_valuesLock);
}

- (bool)readEntries {
    NSUInteger length = _data.length;
    if (length < sizeof(TGLocalizationTableHeader)) {
        return false;
    }
    _bytes = _data.bytes;
    const TGLocalizationTableHeader *header = (const TGLocalizationTableHeader *)_bytes;
    if (memcmp(header->signature, "OGLT", sizeof(header->signature)) != 0) {
        return false;
    }
    if (header->count > (length - sizeof(TGLocalizationTableHeader)) / sizeof(TGLocalizationTableEntry)) {
        return false;
    }
    _entries = (const TGLocalizationTableEntry *)(_bytes + sizeof(TGLocalizationTableHeader));
    _count = header->count;
    return true;
}

- (bool)containsRangeAtOffset:(uint32_t)offset length:(uint32_t)length {
    return offset <= _data.length && length <= _data.length - offset;
}

- (NSString *)findStringForKey:(NSString *)key {
    const char *keyBytes = key.UTF8String;
    if (keyBytes == NULL) {
        return nil;
    }
    size_t keyLength = strlen(keyBytes);
    uint32_t lower = 0;
    uint32_t upper = _count;
    while (lower < upper) {
        uint32_t middle = lower + (upper - lower) / 2;
        const TGLocalizationTableEntry *entry = &_entries[middle];
        if (![self containsRangeAtOffset:entry->keyOffset length:entry->keyLength]) {
            return nil;
        }
        int order = memcmp(keyBytes, _bytes + entry->keyOffset, MIN(keyLength, (size_t)entry->keyLength));
        if (order == 0 && keyLength != entry->keyLength) {
            order = keyLength < entry->keyLength ? -1 : 1;
        }
        if (order == 0) {
            if (![self containsRangeAtOffset:entry->valueOffset length:entry->valueLength]) {
                return nil;
            }
            return [[NSString alloc] initWithBytes:_bytes + entry->valueOffset length:entry->valueLength encoding:NSUTF8StringEncoding];
        }
        if (order < 0) {
            upper = middle;
        } else {
            lower = middle + 1;
        }
    }
    return nil;
}

- (NSString *)stringForKey:(NSString *)key {
    pthread_mutex_lock(&_valuesLock);
    NSString *value = _values[key];
    if (value == nil) {
        value = [self findStringForKey:key];
        if (value != nil) {
            _values[key] = value;
        }
    }
    pthread_mutex_unlock(&_valuesLock);
    return value;
}

@end

static TGLocalizationTable *fallbackTable(NSString *code) {
    if (code == nil) {
        code = @"en";
    }
    static NSMutableDictionary *tables = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        tables = [[NSMutableDictionary alloc] init];
    });
    pthread_mutex_lock(&fallbackDictsMutex);
    id table = tables[code];
    if (table == nil) {
        NSString *directory = [[[NSBundle mainBundle] bundlePath] stringByAppendingPathComponent:[code stringByAppendingPathExtension:@"lproj"]];
        table = [[TGLocalizationTable alloc] initWithPath:[directory stringByAppendingPathComponent:@"Localizable.table"]];
        tables[code] = table ?: [NSNull null];
    }
    pthread_mutex_unlock(&fallbackDictsMutex);
    return table == [NSNull null] ? nil : table;
}

static NSDictionary *fallbackDict(NSString *code) {
    if (code == nil) {
        code = @"en";
    }
    static NSMutableDictionary *dicts = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dicts = [[NSMutableDictionary alloc] init];
    });
    pthread_mutex_lock(&fallbackDictsMutex);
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
    pthread_mutex_unlock(&fallbackDictsMutex);
    return dict;
}

static NSString *fallbackValue(NSString *key, NSString *code) {
    TGLocalizationTable *table = fallbackTable(code);
    return table != nil ? [table stringForKey:key] : fallbackDict(code)[key];
}

static NSString *fallbackString(NSString *key, NSString *code) {
    return fallbackValue(key, code) ?: fallbackValue(key, @"en") ?: key;
}

static void prepareFallback(NSString *code) {
    if (fallbackTable(code) == nil) {
        fallbackDict(code);
    }
}

static NSString *TGLocalizationBrandTitle(void) {
    static NSString *title = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *appTitle = [[[NSBundle mainBundle] localizedInfoDictionary] objectForKey:@"CFBundleDisplayName"];
        if (appTitle == nil) {
            appTitle = [[[NSBundle mainBundle] infoDictionary] objectForKey:@"CFBundleDisplayName"];
        }
        if (appTitle != nil && ![appTitle isEqualToString:@"Telegram"]) {
            title = appTitle;
        }
    });
    return title;
}

static NSString *TGLocalizationBrandedValue(NSString *value, NSString *brandTitle) {
    if (brandTitle == nil || ![value isKindOfClass:[NSString class]] || [value rangeOfString:@"Telegram" options:NSLiteralSearch].location == NSNotFound) {
        return value;
    }
    return [value stringByReplacingOccurrencesOfString:@"Telegram" withString:brandTitle options:NSLiteralSearch range:NSMakeRange(0, value.length)];
}

static NSDictionary *TGLocalizationBrandedDictionary(NSDictionary *dict, NSString *brandTitle) {
    if (brandTitle == nil || dict.count == 0) {
        return dict;
    }
    NSMutableDictionary *result = nil;
    for (NSString *key in dict.keyEnumerator) {
        NSString *value = dict[key];
        NSString *branded = TGLocalizationBrandedValue(value, brandTitle);
        if (branded != value) {
            if (result == nil) {
                result = [[NSMutableDictionary alloc] initWithDictionary:dict];
            }
            result[key] = branded;
        }
    }
    return result != nil ? result : dict;
}

@interface TGLocalization () {
    NSDictionary *_strings;
    NSString *_storedLanguageCode;
    NSString *_brandTitle;
    NSMutableDictionary *_brandedValues;
    pthread_mutex_t _brandedValuesLock;
}

@end

@implementation TGLocalization

- (instancetype)initWithVersion:(int32_t)version code:(NSString *)code languageCode:(NSString *)languageCode sourceDict:(NSDictionary *)dict brandTitle:(NSString *)brandTitle isActive:(bool)isActive {
    self = [super init];
    if (self != nil) {
        _version = version;
        _code = code;
        _storedLanguageCode = languageCode.length != 0 && ![languageCode isEqualToString:code] ? languageCode : nil;
        _strings = dict ?: @{};
        _brandTitle = brandTitle;
        _isActive = isActive;
        pthread_mutex_init(&_brandedValuesLock, NULL);
        
        NSString *rawCode = self.languageCode;
        NSRange range = [rawCode rangeOfString:@"_"];
        if (range.location != NSNotFound) {
            rawCode = [rawCode substringToIndex:range.location];
        }
        range = [rawCode rangeOfString:@"-"];
        if (range.location != NSNotFound) {
            rawCode = [rawCode substringToIndex:range.location];
        }
        rawCode = [rawCode lowercaseString];
        unsigned int lc = 0;
        const char *s = rawCode.UTF8String;
        for (; s != NULL && *s; s++) { lc = (lc << 8) + *s; }
        _languageCodeHash = lc;
    }
    return self;
}

- (void)dealloc {
    pthread_mutex_destroy(&_brandedValuesLock);
}
    
- (instancetype)initWithVersion:(int32_t)version code:(NSString *)code dict:(NSDictionary *)sourceStrings isActive:(bool)isActive {
    return [self initWithVersion:version code:code languageCode:nil sourceDict:sourceStrings brandTitle:TGLocalizationBrandTitle() isActive:isActive];
}
    
- (instancetype)initWithVersion:(int32_t)version code:(NSString *)code preparedDict:(NSDictionary *)dict isActive:(bool)isActive {
    return [self initWithVersion:version code:code languageCode:nil sourceDict:dict brandTitle:nil isActive:isActive];
}

- (instancetype)initWithVersion:(int32_t)version code:(NSString *)code languageCode:(NSString *)languageCode dict:(NSDictionary *)sourceStrings isActive:(bool)isActive {
    return [self initWithVersion:version code:code languageCode:languageCode sourceDict:sourceStrings brandTitle:TGLocalizationBrandTitle() isActive:isActive];
}

- (instancetype)initWithVersion:(int32_t)version code:(NSString *)code languageCode:(NSString *)languageCode preparedDict:(NSDictionary *)dict isActive:(bool)isActive {
    return [self initWithVersion:version code:code languageCode:languageCode sourceDict:dict brandTitle:nil isActive:isActive];
}

- (NSString *)languageCode {
    return _storedLanguageCode != nil ? _storedLanguageCode : _code;
}

- (NSDictionary *)dictionaryRepresentation {
    return TGLocalizationBrandedDictionary(_strings, _brandTitle) ?: @{};
}

- (instancetype)initWithCoder:(NSCoder *)aDecoder {
    NSString *languageCode = [aDecoder decodeObjectForKey:@"languageCode"];
    return [self initWithVersion:[aDecoder decodeInt32ForKey:@"version"] code:[aDecoder decodeObjectForKey:@"code"] languageCode:[languageCode isKindOfClass:[NSString class]] ? languageCode : nil dict:[aDecoder decodeObjectForKey:@"dict"] isActive:[aDecoder decodeBoolForKey:@"isActive"]];
}
    
- (void)encodeWithCoder:(NSCoder *)aCoder {
    [aCoder encodeInt32:_version forKey:@"version"];
    [aCoder encodeObject:_code forKey:@"code"];
    if (_storedLanguageCode != nil)
        [aCoder encodeObject:_storedLanguageCode forKey:@"languageCode"];
    [aCoder encodeObject:_strings forKey:@"dict"];
    [aCoder encodeBool:_isActive forKey:@"isActive"];
}
    
- (TGLocalization *)mergedWith:(NSDictionary *)overrides version:(int32_t)version {
    NSMutableDictionary *combined = [[NSMutableDictionary alloc] initWithDictionary:[self dictionaryRepresentation]];
    [combined addEntriesFromDictionary:TGLocalizationBrandedDictionary(overrides, TGLocalizationBrandTitle())];
    
    return [[TGLocalization alloc] initWithVersion:version code:_code languageCode:_storedLanguageCode preparedDict:combined isActive:_isActive];
}
    
- (TGLocalization *)withUpdatedIsActive:(bool)isActive {
    return [[TGLocalization alloc] initWithVersion:_version code:_code languageCode:_storedLanguageCode sourceDict:_strings brandTitle:_brandTitle isActive:isActive];
}

- (TGLocalization *)withUpdatedVersion:(int32_t)version {
    return [[TGLocalization alloc] initWithVersion:version code:_code languageCode:_storedLanguageCode sourceDict:_strings brandTitle:_brandTitle isActive:_isActive];
}

- (NSLocale *)locale
{
    NSString *suffix = @"";
    NSString *identifier = [[NSLocale currentLocale] localeIdentifier];
    NSRange range = [identifier rangeOfString:@"_"];
    if (range.location != NSNotFound)
        suffix = [identifier substringFromIndex:range.location];
    
    identifier = [self.languageCode stringByAppendingString:suffix];
    return [[NSLocale alloc] initWithLocaleIdentifier:identifier];
}
    
- (void)preloadFallback {
    prepareFallback(self.languageCode);
    if (![self.languageCode isEqualToString:@"en"]) {
        prepareFallback(@"en");
    }
}

- (NSString *)get:(NSString *)key {
    if (key == nil) {
        return nil;
    }
    NSString *value = _strings[key];

    if (value != nil && value.length != 0) {
        if (_brandTitle == nil || [value rangeOfString:@"Telegram" options:NSLiteralSearch].location == NSNotFound) {
            return value;
        }
        pthread_mutex_lock(&_brandedValuesLock);
        NSString *branded = _brandedValues[key];
        pthread_mutex_unlock(&_brandedValuesLock);
        if (branded != nil) {
            return branded;
        }
        branded = TGLocalizationBrandedValue(value, _brandTitle);
        pthread_mutex_lock(&_brandedValuesLock);
        if (_brandedValues == nil) {
            _brandedValues = [[NSMutableDictionary alloc] init];
        }
        _brandedValues[key] = branded;
        pthread_mutex_unlock(&_brandedValuesLock);
        return branded;
    } else {
        return fallbackString(key, self.languageCode);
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
