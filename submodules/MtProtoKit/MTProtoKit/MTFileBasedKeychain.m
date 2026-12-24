#import "MTFileBasedKeychain.h"

#import "MTLogging.h"

#import <pthread.h>
#import <limits.h>
#import <sys/xattr.h>
#import <UIKit/UIKit.h>

#define TG_SYNCHRONIZED_DEFINE(lock) pthread_mutex_t _TG_SYNCHRONIZED_##lock
#define TG_SYNCHRONIZED_INIT(lock) pthread_mutex_init(&_TG_SYNCHRONIZED_##lock, NULL)
#define TG_SYNCHRONIZED_BEGIN(lock) pthread_mutex_lock(&_TG_SYNCHRONIZED_##lock);
#define TG_SYNCHRONIZED_END(lock) pthread_mutex_unlock(&_TG_SYNCHRONIZED_##lock);

#import <CommonCrypto/CommonCrypto.h>
#import "MTEncryption.h"

static TG_SYNCHRONIZED_DEFINE(_keychains) = PTHREAD_MUTEX_INITIALIZER;
static NSMutableDictionary *keychains()
{
    static NSMutableDictionary *dict = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        TG_SYNCHRONIZED_INIT(_keychains);
        dict = [[NSMutableDictionary alloc] init];
    });
    return dict;
}

static const NSUInteger OGKeychainBackupLength = 64;

static NSString *OGKeychainBackupFile(NSString *rootPath, NSString *keychainName)
{
    if (rootPath.length == 0 || keychainName.length == 0)
        return nil;
    
    NSString *folder = [rootPath stringByAppendingPathComponent:@"mtkeychain-aes"];
    NSArray *pieces = [keychainName componentsSeparatedByCharactersInSet:[[NSCharacterSet alphanumericCharacterSet] invertedSet]];
    return [folder stringByAppendingPathComponent:[[NSString alloc] initWithFormat:@"%@.bin", [pieces componentsJoinedByString:@"_"]]];
}

static NSMutableDictionary *OGKeychainItemQuery(NSString *keychainName)
{
    NSMutableDictionary *query = [[NSMutableDictionary alloc] initWithCapacity:6];
    [query setObject:(__bridge id)kSecClassGenericPassword forKey:(__bridge id)kSecClass];
    [query setObject:@"org.mtproto.MTKeychain" forKey:(__bridge id)kSecAttrService];
    [query setObject:[[NSString alloc] initWithFormat:@"MTKeychain:%@", keychainName] forKey:(__bridge id)kSecAttrAccount];
    return query;
}

static OSStatus OGKeychainRead(NSString *name, NSData **material)
{
    NSMutableDictionary *query = OGKeychainItemQuery(name);
    [query setObject:(__bridge id)kCFBooleanTrue forKey:(__bridge id)kSecReturnData];
    [query setObject:(__bridge id)kSecMatchLimitOne forKey:(__bridge id)kSecMatchLimit];
    CFTypeRef result = NULL;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &result);
    id value = (__bridge_transfer id)result;
    if (status != errSecSuccess)
        return status;
    if (![value isKindOfClass:[NSData class]] || [value length] != OGKeychainBackupLength)
        return errSecDecode;
    *material = value;
    return errSecSuccess;
}

static void OGKeychainEnforceAccessibility(NSString *name)
{
#if TARGET_OS_IPHONE && !defined(ONEGRAM_ARMV6)
    NSMutableDictionary *query = OGKeychainItemQuery(name);
    [query setObject:(__bridge id)kCFBooleanTrue forKey:(__bridge id)kSecReturnAttributes];
    [query setObject:(__bridge id)kSecMatchLimitOne forKey:(__bridge id)kSecMatchLimit];
    CFTypeRef result = NULL;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &result);
    NSDictionary *attributes = (__bridge_transfer NSDictionary *)result;
    if (status != errSecSuccess || ![attributes isKindOfClass:[NSDictionary class]])
        return;
    if ([[attributes objectForKey:(__bridge id)kSecAttrAccessible] isEqual:(__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly])
        return;
    NSDictionary *update = [[NSDictionary alloc] initWithObjectsAndKeys:(__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, (__bridge id)kSecAttrAccessible, nil];
    status = SecItemUpdate((__bridge CFDictionaryRef)OGKeychainItemQuery(name), (__bridge CFDictionaryRef)update);
    if (status != errSecSuccess && MTLogEnabled())
        MTLog(@"AUTH keychain.aes.accessibility.failed name=%@ status=%d", name, (int)status);
#else
    (void)name;
#endif
}

static bool OGKeychainStoreVerified(NSString *name, NSData *material)
{
    NSMutableDictionary *item = OGKeychainItemQuery(name);
    [item setObject:material forKey:(__bridge id)kSecValueData];
#if TARGET_OS_IPHONE && !defined(ONEGRAM_ARMV6)
    [item setObject:(__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly forKey:(__bridge id)kSecAttrAccessible];
#endif
    OSStatus status = SecItemAdd((__bridge CFDictionaryRef)item, NULL);
    if (status == errSecDuplicateItem)
        OGKeychainEnforceAccessibility(name);
    if (status == errSecSuccess || status == errSecDuplicateItem)
    {
        NSData *stored = nil;
        status = OGKeychainRead(name, &stored);
        if (status == errSecSuccess && [stored isEqualToData:material])
            return true;
    }

    if (MTLogEnabled())
        MTLog(@"AUTH keychain.aes.verify.failed name=%@ status=%d", name, (int)status);
    return false;
}

static NSMutableDictionary *OGKeychainDecodeGroup(NSData *data, NSData *key, NSData *iv)
{
    uint32_t length = 0;
    if (data.length < sizeof(length))
        return nil;
    [data getBytes:&length range:NSMakeRange(0, sizeof(length))];
    if (length == 0 || length > INT_MAX - 15)
        return nil;

    NSUInteger paddedLength = ((NSUInteger)length + 15) & ~(NSUInteger)15;
    NSUInteger end = sizeof(length) + paddedLength;
    if (data.length != end && data.length != end + sizeof(int32_t))
        return nil;

    NSData *payload = [data subdataWithRange:NSMakeRange(sizeof(length), paddedLength)];
    NSData *decoded = MTAesDecrypt(payload, key, iv);
    if (decoded == nil)
        return nil;

    if (data.length == end + sizeof(int32_t))
    {
        int32_t hash = 0;
        [data getBytes:&hash range:NSMakeRange(end, sizeof(hash))];
        if (hash != MTMurMurHash32(decoded.bytes, (int)length))
            return nil;
    }

    @try
    {
        id group = [NSKeyedUnarchiver unarchiveObjectWithData:[decoded subdataWithRange:NSMakeRange(0, length)]];
        return [group isKindOfClass:[NSDictionary class]] ? [group mutableCopy] : nil;
    }
    @catch (__unused NSException *exception)
    {
        return nil;
    }
}

static NSDictionary *OGKeychainDecodeGroups(NSDictionary *files, NSData *material)
{
    if (material.length != OGKeychainBackupLength)
        return nil;

    NSData *key = [material subdataWithRange:NSMakeRange(0, 32)];
    NSData *iv = [material subdataWithRange:NSMakeRange(32, 32)];
    NSMutableDictionary *groups = [[NSMutableDictionary alloc] initWithCapacity:files.count];
    for (NSString *group in files)
    {
        NSMutableDictionary *decoded = OGKeychainDecodeGroup([files objectForKey:group], key, iv);
        if (decoded == nil)
            return nil;
        [groups setObject:decoded forKey:group];
    }
    return groups;
}

@interface MTFileBasedKeychain ()
{
    NSString *_name;
    NSData *_aesKey;
    NSData *_aesIv;
    NSString *_documentsPath;
    bool _invalidated;
    
    TG_SYNCHRONIZED_DEFINE(_dictByGroup);
    NSMutableDictionary *_dictByGroup;
}

- (void)invalidate;

@end

@implementation MTFileBasedKeychain

+ (void)invalidateAllKeychains
{
    TG_SYNCHRONIZED_BEGIN(_keychains);
    NSArray *currentKeychains = [keychains() allValues];
    [keychains() removeAllObjects];
    TG_SYNCHRONIZED_END(_keychains);
    
    for (MTFileBasedKeychain *keychain in currentKeychains)
    {
        [keychain invalidate];
    }
}

- (void)invalidate
{
    TG_SYNCHRONIZED_BEGIN(_dictByGroup);
    _invalidated = true;
    TG_SYNCHRONIZED_END(_dictByGroup);
}

+ (instancetype)keychainWithName:(NSString *)name documentsPath:(NSString *)documentsPath
{
    if (name == nil)
        return nil;
    
    TG_SYNCHRONIZED_BEGIN(_keychains);
    MTFileBasedKeychain *keychain = [keychains() objectForKey:name];
    if (keychain == nil)
    {
        keychain = [[MTFileBasedKeychain alloc] initWithName:name documentsPath:documentsPath];
        if (keychain.isAvailable)
            [keychains() setObject:keychain forKey:name];
    }
    TG_SYNCHRONIZED_END(_keychains);

    return keychain;
}

- (instancetype)initWithName:(NSString *)name documentsPath:(NSString *)documentsPath
{
    self = [super init];
    if (self != nil)
    {
        TG_SYNCHRONIZED_INIT(_dictByGroup);
        _dictByGroup = [[NSMutableDictionary alloc] init];
        
        _name = name;
        _documentsPath = documentsPath;
        if (name != nil)
            [self _openEncryptedStore];
    }
    return self;
}

- (bool)isAvailable
{
    return _aesKey != nil;
}

- (NSDictionary *)_readExistingGroups
{
    NSString *directory = [self dataDirectory];
    if (directory.length == 0)
        return nil;

    NSError *error = nil;
    NSArray *entries = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:directory error:&error];
    if (entries == nil && !([error.domain isEqualToString:NSCocoaErrorDomain] &&
                            (error.code == NSFileNoSuchFileError || error.code == NSFileReadNoSuchFileError)))
        return nil;

    NSString *prefix = [_name stringByAppendingString:@"_"];
    NSString *extension = @".bin";
    NSMutableDictionary *files = [[NSMutableDictionary alloc] init];
    for (NSString *entry in entries)
    {
        if (![entry hasPrefix:prefix] || ![entry hasSuffix:extension] || entry.length <= prefix.length + extension.length)
            continue;
        NSString *group = [entry substringWithRange:NSMakeRange(prefix.length, entry.length - prefix.length - extension.length)];
        NSData *data = [[NSData alloc] initWithContentsOfFile:[directory stringByAppendingPathComponent:entry]];
        if (data == nil)
            return nil;
        [files setObject:data forKey:group];
    }
    return files;
}

- (void)_openEncryptedStore
{
    NSData *primary = nil;
    OSStatus status = OGKeychainRead(_name, &primary);
    if (status != errSecSuccess && status != errSecItemNotFound)
    {
        if (MTLogEnabled())
            MTLog(@"AUTH keychain.aes.read.failed name=%@ status=%d", _name, (int)status);
        return;
    }

    NSDictionary *files = [self _readExistingGroups];
    if (files == nil)
        return;

    NSString *backupPath = OGKeychainBackupFile(_documentsPath, _name);
    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSError *backupError = nil;
    NSDictionary *backupAttributes = backupPath == nil ? nil : [fileManager attributesOfItemAtPath:backupPath error:&backupError];
    if (backupAttributes == nil && backupPath != nil &&
        !([backupError.domain isEqualToString:NSCocoaErrorDomain] &&
          (backupError.code == NSFileNoSuchFileError || backupError.code == NSFileReadNoSuchFileError)))
        return;

    NSData *backup = nil;
    if ([[backupAttributes objectForKey:NSFileType] isEqualToString:NSFileTypeRegular] &&
        [[backupAttributes objectForKey:NSFileSize] unsignedLongLongValue] == OGKeychainBackupLength)
    {
        backup = [[NSData alloc] initWithContentsOfFile:backupPath];
        if (backup.length != OGKeychainBackupLength)
            return;
    }

    NSString *secondaryName = [_name stringByAppendingString:@":LegacyFileKey:v1"];
    NSData *secondary = nil;
    NSData *material = primary;
    NSDictionary *groups = OGKeychainDecodeGroups(files, primary);
    if (groups == nil)
    {
        OSStatus secondaryStatus = OGKeychainRead(secondaryName, &secondary);
        if (secondaryStatus != errSecSuccess && secondaryStatus != errSecItemNotFound)
            return;

        material = secondary;
        groups = OGKeychainDecodeGroups(files, secondary);
        if (groups == nil)
        {
            material = backup;
            groups = OGKeychainDecodeGroups(files, backup);
            if (groups == nil && files.count == 0 && primary == nil && secondary == nil &&
                backupAttributes == nil)
            {
                NSMutableData *generated = [[NSMutableData alloc] initWithLength:OGKeychainBackupLength];
                if (SecRandomCopyBytes(kSecRandomDefault, generated.length, generated.mutableBytes) != errSecSuccess)
                    return;
                material = generated;
                groups = @{};
            }

            if (groups == nil)
            {
                if (MTLogEnabled())
                    MTLog(@"AUTH keychain.aes.groups.unreadable name=%@", _name);
                return;
            }

            NSString *destination = primary == nil ? _name : secondaryName;
            if (!OGKeychainStoreVerified(destination, material))
                return;
        }
    }

    if (backupAttributes != nil)
    {
        if (backup != nil && ![backup isEqualToData:material] && ![backup isEqualToData:primary] &&
            ![backup isEqualToData:secondary] && !OGKeychainStoreVerified(secondaryName, backup))
            return;

        NSError *error = nil;
        if (![fileManager removeItemAtPath:backupPath error:&error] &&
            !([error.domain isEqualToString:NSCocoaErrorDomain] &&
              (error.code == NSFileNoSuchFileError || error.code == NSFileReadNoSuchFileError)))
        {
            if (MTLogEnabled())
                MTLog(@"AUTH keychain.aes.cleanup.failed name=%@ code=%ld", _name, (long)error.code);
            return;
        }
        if (MTLogEnabled())
            MTLog(@"AUTH keychain.aes.migrated name=%@", _name);
    }

    if (primary != nil)
        OGKeychainEnforceAccessibility(_name);
    if (secondary != nil)
        OGKeychainEnforceAccessibility(secondaryName);
    _aesKey = [material subdataWithRange:NSMakeRange(0, 32)];
    _aesIv = [material subdataWithRange:NSMakeRange(32, 32)];
    [_dictByGroup addEntriesFromDictionary:groups];
}

- (NSString *)dataDirectory
{
#if TARGET_OS_IPHONE
    return [_documentsPath stringByAppendingPathComponent:@"mtkeychain"];
#elif TARGET_OS_MAC
    NSString *applicationSupportPath = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES)[0];
    NSString *applicationName = [[[NSBundle mainBundle] infoDictionary] objectForKey:@"CFBundleName"];
    return [[applicationSupportPath stringByAppendingPathComponent:applicationName] stringByAppendingPathComponent:@"mtkeychain"];
#else
#   error "Unsupported OS"
#endif
}

- (NSString *)filePathForName:(NSString *)name group:(NSString *)group
{
    return [[self dataDirectory] stringByAppendingPathComponent:[[NSString alloc] initWithFormat:@"%@_%@.bin", name, group]];
}

- (void)_loadKeychainIfNeeded:(NSString *)group
{
    if (_dictByGroup[group] != nil || !self.isAvailable)
        return;

    NSData *data = _name == nil ? nil : [[NSData alloc] initWithContentsOfFile:[self filePathForName:_name group:group]];
    NSMutableDictionary *decoded = OGKeychainDecodeGroup(data, _aesKey, _aesIv);
    _dictByGroup[group] = decoded ?: [[NSMutableDictionary alloc] init];
}

- (void)_storeKeychain:(NSString *)group
{
    if (self.isAvailable && _dictByGroup[group] != nil && _name != nil)
    {
        NSData *data = [NSKeyedArchiver archivedDataWithRootObject:_dictByGroup[group]];
        if (data != nil)
        {
            NSMutableData *encryptedData = [[NSMutableData alloc] initWithData:data];
            int32_t hash = MTMurMurHash32(encryptedData.bytes, (int)encryptedData.length);
            
            while (encryptedData.length % 16 != 0)
            {
                uint8_t random = 0;
                arc4random_buf(&random, 1);
                [encryptedData appendBytes:&random length:1];
            }
            
            MTAesEncryptInplace(encryptedData, _aesKey, _aesIv);
            
            uint32_t length = (uint32_t)data.length;
            [encryptedData replaceBytesInRange:NSMakeRange(0, 0) withBytes:&length length:4];
            [encryptedData appendBytes:&hash length:4];
            
            __autoreleasing NSError *directoryError = nil;
            if (![[NSFileManager defaultManager] createDirectoryAtPath:[self dataDirectory] withIntermediateDirectories:true attributes:nil error:&directoryError] && MTLogEnabled())
                MTLog(@"[MTKeychain error creating keychain directory: %@]", directoryError);

            NSString *filePath = [self filePathForName:_name group:group];
            if (![encryptedData writeToFile:filePath atomically:true]) {
                if (MTLogEnabled()) {
                    MTLog(@"[MTKeychain error writing keychain to file]");
                }
            }
            else
            {
#if TARGET_OS_IPHONE && !defined(ONEGRAM_ARMV6)
                if (&NSURLIsExcludedFromBackupKey != NULL)
                {
                    __autoreleasing NSError *error = nil;
                    [[NSURL fileURLWithPath:filePath] setResourceValue:[NSNumber numberWithBool:true] forKey:NSURLIsExcludedFromBackupKey error:&error];
                    if (error != nil) {
                        if (MTLogEnabled()) {
                            MTLog(@"[MTKeychain error setting \"exclude from backup\" flag]");
                        }
                    }
                }
                else if ([[[UIDevice currentDevice] systemVersion] intValue] == 5)
                {
                    const char *path = [filePath fileSystemRepresentation];
                    if (path != NULL)
                    {
                        uint8_t attributeValue = 1;
                        setxattr(path, "com.apple.MobileBackup", &attributeValue, sizeof(attributeValue), 0, 0);
                    }
                }
#endif
            }
        }
        else {
            if (MTLogEnabled()) {
                MTLog(@"[MTKeychain error serializing keychain]");
            }
        }
    }
}

- (void)setObject:(id)object forKey:(id<NSCopying>)aKey group:(NSString *)group
{
    if (object == nil || aKey == nil)
        return;
    
    TG_SYNCHRONIZED_BEGIN(_dictByGroup);
    if (!_invalidated && self.isAvailable)
    {
        [self _loadKeychainIfNeeded:group];
        
        _dictByGroup[group][aKey] = object;
        [self _storeKeychain:group];
    }
    TG_SYNCHRONIZED_END(_dictByGroup);
}

- (void)preloadGroups:(NSArray *)groups
{
    for (NSString *group in groups)
    {
        TG_SYNCHRONIZED_BEGIN(_dictByGroup);
        [self _loadKeychainIfNeeded:group];
        TG_SYNCHRONIZED_END(_dictByGroup);
    }
}

- (id)objectForKey:(id<NSCopying>)aKey group:(NSString *)group
{
    if (aKey == nil)
        return nil;
    
    TG_SYNCHRONIZED_BEGIN(_dictByGroup);
    [self _loadKeychainIfNeeded:group];
    
    id result = _dictByGroup[group][aKey];
    TG_SYNCHRONIZED_END(_dictByGroup);
    
    return result;
}

- (void)removeObjectForKey:(id<NSCopying>)aKey group:(NSString *)group
{
    if (aKey == nil)
        return;
    
    TG_SYNCHRONIZED_BEGIN(_dictByGroup);
    if (!_invalidated && self.isAvailable)
    {
        [self _loadKeychainIfNeeded:group];
        
        [_dictByGroup[group] removeObjectForKey:aKey];
        [self _storeKeychain:group];
    }
    TG_SYNCHRONIZED_END(_dictByGroup);
}

- (void)dropGroup:(NSString *)group
{
    if (group == nil)
        return;
    
    TG_SYNCHRONIZED_BEGIN(_dictByGroup);
    if (!_invalidated && self.isAvailable)
    {
        _dictByGroup[group] = [[NSMutableDictionary alloc] init];
        [self _storeKeychain:group];
    }
    TG_SYNCHRONIZED_END(_dictByGroup);
}

- (NSDictionary *)contentsForGroup:(NSString *)group {
    NSMutableDictionary *result = [[NSMutableDictionary alloc] init];
    TG_SYNCHRONIZED_BEGIN(_dictByGroup);
    [self _loadKeychainIfNeeded:group];
    NSDictionary *groupContents = _dictByGroup[group];
    if (groupContents != nil) {
        [result addEntriesFromDictionary:groupContents];
    }
    TG_SYNCHRONIZED_END(_dictByGroup);
    
    return result;
}

@end
