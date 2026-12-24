#import "OGCoreSupport.h"
#import <Security/Security.h>
#include <stdarg.h>
#include <sys/types.h>
#include <sys/socket.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <string.h>

static OGCoreLogSink OGCoreCurrentLogSink = NULL;

void OGCoreSetLogSink(OGCoreLogSink sink)
{
    OGCoreCurrentLogSink = sink;
}

void OGCoreLog(NSString *format, ...)
{
    if (!OGDiagnosticsEnabled())
        return;
    va_list arguments;
    va_start(arguments, format);
    OGCoreLogSink sink = OGCoreCurrentLogSink;
    if (sink != NULL)
    {
        NSString *message = [[NSString alloc] initWithFormat:format arguments:arguments];
        sink(message);
        [message release];
    }
    else
        NSLogv(format, arguments);
    va_end(arguments);
}

OSStatus OGCoreMoveKeychainItem(NSString *legacyService, NSString *service, NSString *account)
{
    NSDictionary *legacyQuery = [NSDictionary dictionaryWithObjectsAndKeys:
        (id)kSecClassGenericPassword, (id)kSecClass,
        legacyService, (id)kSecAttrService,
        account, (id)kSecAttrAccount, nil];
    NSDictionary *attributes = [NSDictionary dictionaryWithObject:service forKey:(id)kSecAttrService];
    OSStatus status = SecItemUpdate((CFDictionaryRef)legacyQuery, (CFDictionaryRef)attributes);
    if (status == errSecDuplicateItem) status = SecItemDelete((CFDictionaryRef)legacyQuery);
    return status == errSecItemNotFound ? errSecSuccess : status;
}

void OGCoreMoveUserDefaultsValue(NSString *legacyKey, NSString *key)
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    id value = [defaults objectForKey:legacyKey];
    if (value == nil) return;
    if ([defaults objectForKey:key] == nil) [defaults setObject:value forKey:key];
    [defaults removeObjectForKey:legacyKey];
    [defaults synchronize];
}

static NSString *OGCoreCarrierKey(void)
{
    Class networkInfoClass = NSClassFromString(@"CTTelephonyNetworkInfo");
    if (networkInfoClass == Nil) return nil;
    NSString *key = nil;
    id networkInfo = [[networkInfoClass alloc] init];
    @try {
        id carrier = [networkInfo valueForKey:@"subscriberCellularProvider"];
        id country = [carrier valueForKey:@"mobileCountryCode"];
        id network = [carrier valueForKey:@"mobileNetworkCode"];
        if ([country isKindOfClass:[NSString class]] && [network isKindOfClass:[NSString class]] && [country length] && [network length])
            key = [NSString stringWithFormat:@"%@-%@", country, network];
    } @catch (NSException *exception) {
        key = nil;
    }
    [networkInfo release];
    return key;
}

NSString *OGCoreNetworkKey(BOOL mobile)
{
    if (mobile) {
        NSString *carrier = OGCoreCarrierKey();
        return carrier ? [@"mobile:" stringByAppendingString:carrier] : @"mobile";
    }
    struct ifaddrs *list = NULL;
    NSString *key = @"wifi";
    if (getifaddrs(&list)) return key;
    for (struct ifaddrs *item = list; item; item = item->ifa_next) {
        if (!item->ifa_addr || item->ifa_addr->sa_family != AF_INET || !item->ifa_netmask) continue;
        if (!(item->ifa_flags & IFF_UP) || (item->ifa_flags & IFF_LOOPBACK) || strncmp(item->ifa_name, "en", 2)) continue;
        struct in_addr address = ((struct sockaddr_in *)item->ifa_addr)->sin_addr;
        struct in_addr mask = ((struct sockaddr_in *)item->ifa_netmask)->sin_addr;
        struct in_addr network;
        network.s_addr = address.s_addr & mask.s_addr;
        char text[INET_ADDRSTRLEN];
        if (!inet_ntop(AF_INET, &network, text, sizeof(text))) continue;
        int bits = 0;
        for (uint32_t value = ntohl(mask.s_addr); value & 0x80000000U; value <<= 1) ++bits;
        key = [NSString stringWithFormat:@"wifi:%s/%d", text, bits];
        break;
    }
    freeifaddrs(list);
    return key;
}
