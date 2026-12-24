#ifndef OGKeychainTransfer_h
#define OGKeychainTransfer_h

#import <Foundation/Foundation.h>
#import <Security/Security.h>

static inline NSDictionary *OGKeychainTransferQuery(NSString *service, NSString *accessGroup)
{
    return @{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
             (__bridge id)kSecAttrService: service,
             (__bridge id)kSecAttrAccount: @"current",
             (__bridge id)kSecAttrAccessGroup: accessGroup};
}

static inline NSData *OGKeychainTransferRead(NSDictionary *query)
{
    NSMutableDictionary *request = [query mutableCopy];
    [request setObject:(__bridge id)kCFBooleanTrue forKey:(__bridge id)kSecReturnData];
    [request setObject:(__bridge id)kSecMatchLimitOne forKey:(__bridge id)kSecMatchLimit];
    CFTypeRef result = NULL;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)request, &result);
    id value = (__bridge_transfer id)result;
    return status == errSecSuccess && [value isKindOfClass:[NSData class]] ? value : nil;
}

static inline OSStatus OGKeychainTransferWrite(NSDictionary *query, NSData *data, bool background)
{
    if (data.length == 0)
        return errSecParam;

    NSMutableDictionary *values = [@{(__bridge id)kSecValueData: data} mutableCopy];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    CFTypeRef accessibility = background ? kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly : kSecAttrAccessibleWhenUnlockedThisDeviceOnly;
    [values setObject:(__bridge id)accessibility forKey:(__bridge id)kSecAttrAccessible];
#else
    (void)background;
#endif

    OSStatus status = SecItemUpdate((__bridge CFDictionaryRef)query, (__bridge CFDictionaryRef)values);
    if (status == errSecItemNotFound)
    {
        NSMutableDictionary *item = [query mutableCopy];
        [item addEntriesFromDictionary:values];
        status = SecItemAdd((__bridge CFDictionaryRef)item, NULL);
        if (status == errSecDuplicateItem)
            status = SecItemUpdate((__bridge CFDictionaryRef)query, (__bridge CFDictionaryRef)values);
    }
    return status;
}

static inline OSStatus OGKeychainTransferRemove(NSDictionary *query)
{
    OSStatus status = SecItemDelete((__bridge CFDictionaryRef)query);
    return status == errSecItemNotFound ? errSecSuccess : status;
}

#define OGExtensionKeychainService @"Onegram.ExtensionAuthorization.v1"
#define OGExtensionTransportProxyKey @"proxy"
#define OGExtensionTransportWebSocketDomainsKey @"webSocketDomains"
#define OGExtensionTransportTunnelKey @"tunnel"

#endif
