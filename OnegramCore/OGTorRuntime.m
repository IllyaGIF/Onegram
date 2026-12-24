#ifndef ONEGRAM_ARMV6
#import "OGTorRuntime.h"
#import "OGTorBridges.h"
#import "OGTorSettings.h"
#import "OGCoreSocket.h"
#import "OGCoreSupport.h"
#include <tor_api.h>
#include <errno.h>
#include <signal.h>
#include <pthread.h>
#include <unistd.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>

@implementation OGTorRuntime {
    NSThread *_thread;
    tor_main_configuration_t *_config;
    int _control;
    OGTorBridges *_bridges;
    NSArray *_appliedOptions;
    NSString *_logPath;
    unsigned long long _logOffset;
}

- (id)init
{
    self = [super init];
    if (self) _control = -1;
    return self;
}

- (void)closeControl
{
    @synchronized (self) {
        if (_control >= 0) {
            close(_control);
            _control = -1;
        }
    }
}

- (BOOL)controlOpen
{
    @synchronized (self) {
        return _control >= 0;
    }
}

- (void)freeConfiguration
{
    tor_main_configuration_free(_config);
    _config = NULL;
}

- (void)dealloc
{
    [self closeControl];
    [_thread release];
    [_bridges stop];
    [_bridges release];
    [_appliedOptions release];
    [_logPath release];
    [super dealloc];
}

static NSString *OGTorCountryDataPath(void)
{
    return [[NSBundle mainBundle] pathForResource:@"geoip" ofType:nil inDirectory:@"Tor"];
}

- (void)runTor:(NSString *)directory
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSString *logTarget = _logPath ? [@"notice file " stringByAppendingString:_logPath] : @"err stderr";
    char *arguments[] = {
        "tor", "--DataDirectory", (char *)[directory fileSystemRepresentation],
        "--ClientOnly", "1", "--SocksPort", "127.0.0.1:auto",
        "--DisableNetwork", "1", "--__DisableSignalHandlers", "1",
        "--SafeLogging", "1",
        "--Log", (char *)[logTarget UTF8String], "--DisableDebuggerAttachment", "0"
    };
    int count = sizeof(arguments) / sizeof(arguments[0]);
    sigset_t blocked;
    sigemptyset(&blocked);
    sigaddset(&blocked, SIGPIPE);
    if (pthread_sigmask(SIG_BLOCK, &blocked, NULL) == 0 &&
        tor_main_configuration_set_command_line(_config, count, arguments) == 0) {
        int result = tor_run_main(_config);
        DLog(@"[tor] engine stopped (%d)", result);
    }
    [self freeConfiguration];
    [pool drain];
}

- (BOOL)start
{
    if (_thread && ![_thread isFinished]) return [self controlOpen];
    [self closeControl];
    [_thread release];
    _thread = nil;
    NSString *root = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES) lastObject];
    NSString *directory = [root stringByAppendingPathComponent:@"OnegramTor"];
    NSError *error = nil;
    if ([OGTorSettings takeCacheClearing] && [[NSFileManager defaultManager] fileExistsAtPath:directory] &&
        ![[NSFileManager defaultManager] removeItemAtPath:directory error:&error])
        DLog(@"[tor] cache not cleared (%ld)", (long)error.code);
    NSDictionary *attributes = [NSDictionary dictionaryWithObject:[NSNumber numberWithInt:0700] forKey:NSFilePosixPermissions];
    if (!root || ![[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:YES
                                                             attributes:attributes error:&error]) {
        DLog(@"[tor] data directory unavailable (%ld)", (long)error.code);
        return NO;
    }
    [_logPath release];
    _logPath = nil;
    _logOffset = 0;
    if (OGDiagnosticsEnabled()) {
        _logPath = [[directory stringByAppendingPathComponent:@"notice.log"] copy];
        [[NSFileManager defaultManager] removeItemAtPath:_logPath error:NULL];
    }
    _config = tor_main_configuration_new();
    if (!_config) return NO;
    _control = tor_main_configuration_setup_control_socket(_config);
    struct timeval timeout = {15, 0};
    if (_control < 0 || OGCoreSocketPrepare(_control) < 0 ||
        setsockopt(_control, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout)) ||
        setsockopt(_control, SOL_SOCKET, SO_SNDTIMEO, &timeout, sizeof(timeout))) {
        [self closeControl];
        [self freeConfiguration];
        return NO;
    }
    _thread = [[NSThread alloc] initWithTarget:self selector:@selector(runTor:) object:directory];
    if (!_thread) {
        [self closeControl];
        [self freeConfiguration];
        return NO;
    }
    [_thread setStackSize:2 * 1024 * 1024];
    [_thread start];
    return YES;
}

static BOOL OGTorReplyComplete(NSData *data, BOOL *accepted)
{
    NSString *text = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
    if (![text hasSuffix:@"\r\n"]) return NO;
    BOOL inData = NO;
    for (NSString *line in [text componentsSeparatedByString:@"\r\n"]) {
        if (inData) {
            if ([line isEqualToString:@"."]) inData = NO;
            continue;
        }
        if (line.length < 4) continue;
        unichar separator = [line characterAtIndex:3];
        if (separator == '+') inData = YES;
        else if (separator == ' ') {
            *accepted = [line hasPrefix:@"250 "];
            if (!*accepted) DLog(@"[tor] control request rejected (%@)", [line substringToIndex:3]);
            return YES;
        }
    }
    return NO;
}

- (NSString *)command:(NSString *)command
{
    @synchronized (self) {
        if (_control < 0 || !command) return nil;
        NSData *request = [command dataUsingEncoding:NSUTF8StringEncoding];
        const uint8_t *bytes = request.bytes;
        size_t left = request.length;
        while (left) {
            ssize_t n = OGCoreSocketSend(_control, bytes, left);
            if (n < 0 && errno == EINTR) continue;
            if (n <= 0) break;
            bytes += n;
            left -= n;
        }
        NSMutableData *reply = [NSMutableData data];
        char buffer[8192];
        while (!left && reply.length < 512 * 1024) {
            ssize_t n = recv(_control, buffer, sizeof(buffer), 0);
            if (n < 0 && errno == EINTR) continue;
            if (n <= 0) break;
            [reply appendBytes:buffer length:(NSUInteger)n];
            BOOL accepted = NO;
            if (!OGTorReplyComplete(reply, &accepted)) continue;
            return accepted ? [[[NSString alloc] initWithData:reply encoding:NSUTF8StringEncoding] autorelease] : nil;
        }
        DLog(@"[tor] control connection lost");
        [self closeControl];
        return nil;
    }
}

- (NSString *)optionsConfigurationUsingBridges:(OGTorBridges *)bridges
{
    NSMutableString *settings = [NSMutableString stringWithString:[OGTorSettings configurationUsingBridges:bridges.count != 0]];
    NSArray *pairs = [OGTorSettings advancedOptionPairs];
    NSMutableArray *keys = [NSMutableArray array];
    for (NSArray *pair in pairs) {
        [settings appendFormat:@" %@=%@", [pair objectAtIndex:0], [OGTorSettings quoted:[pair objectAtIndex:1]]];
        [keys addObject:[[pair objectAtIndex:0] lowercaseString]];
    }
    static NSString * const defaults[][2] = {
        {@"ReducedCircuitPadding", @"1"},
        {@"ReducedConnectionPadding", @"0"},
        {@"ConfluxEnabled", @"auto"},
        {@"LongLivedPorts", @"21,22,80,443,706,1863,5050,5190,5222,5223,6523,6667,6697,8300"}
    };
    NSMutableArray *standard = [NSMutableArray array];
    for (NSUInteger i = 0; i < sizeof(defaults) / sizeof(defaults[0]); ++i) {
        NSString *key = [defaults[i][0] lowercaseString];
        [standard addObject:key];
        if ([keys containsObject:key]) continue;
        NSString *value = defaults[i][1];
        if ([key isEqualToString:@"reducedconnectionpadding"]) value = self.mobileNetwork ? @"1" : @"0";
        else if ([key isEqualToString:@"confluxenabled"] && bridges.count == 1 && ![bridges.transports containsObject:@"Snowflake"])
            value = @"0";
        [settings appendFormat:@" %@=%@", defaults[i][0], value];
    }
    for (NSString *key in _appliedOptions)
        if (![keys containsObject:key] && ![standard containsObject:key]) [settings appendFormat:@" %@", key];
    NSString *countryData = OGTorCountryDataPath();
    if (countryData && [settings rangeOfString:@"{"].location != NSNotFound)
        [settings appendFormat:@" GeoIPFile=%@", [OGTorSettings quoted:countryData]];
    [_appliedOptions release];
    _appliedOptions = [keys copy];
    return settings;
}

- (BOOL)resumeWithBridges:(OGTorBridges *)bridges preference:(NSInteger)preference
{
    _bridgeSetupFailed = NO;
    _optionsRejected = NO;
    if (!bridges || ![self start]) return NO;
    [_bridges stop];
    [_bridges release];
    _bridges = [bridges retain];
    NSString *settings = [_bridges start];
    if (!settings) {
        _bridgeSetupFailed = YES;
        return NO;
    }
    NSString *family = preference == 6 ? @"1" : preference == 4 ? @"0" : @"auto";
    NSString *network = [NSString stringWithFormat:@"ClientPreferIPv6ORPort=%@ %@", family, settings];
    if (![self command:[NSString stringWithFormat:@"SETCONF %@\r\n", network]]) {
        _bridgeSetupFailed = [self controlOpen] && bridges.count;
        return NO;
    }
    NSString *options = [self optionsConfigurationUsingBridges:bridges];
    if (![self command:[NSString stringWithFormat:@"SETCONF%@\r\n", options]]) {
        _optionsRejected = [self controlOpen];
        if (_optionsRejected) {
            [_appliedOptions release];
            _appliedOptions = nil;
        }
        return NO;
    }
    return [self command:@"SETCONF DisableNetwork=0\r\n"] != nil;
}

- (BOOL)pause
{
    BOOL paused = ![self controlOpen] || [self command:@"SETCONF DisableNetwork=1\r\n"] != nil;
    if (!paused) [self closeControl];
    [_bridges stop];
    [_bridges release];
    _bridges = nil;
    return paused;
}

- (void)drainEngineLog
{
    if (!_logPath) return;
    NSFileHandle *file = [NSFileHandle fileHandleForReadingAtPath:_logPath];
    if (!file) return;
    [file seekToFileOffset:_logOffset];
    NSData *data = [file readDataToEndOfFile];
    [file closeFile];
    const char *bytes = (const char *)[data bytes];
    NSUInteger end = [data length];
    while (end > 0 && bytes[end - 1] != '\n') --end;
    if (!end) return;
    _logOffset += end;
    NSString *text = [[[NSString alloc] initWithBytes:bytes length:end encoding:NSUTF8StringEncoding] autorelease];
    for (NSString *line in [text componentsSeparatedByString:@"\n"])
        if (line.length) DLog(@"[tor] engine: %@", line);
}

- (BOOL)readStatus:(OGTorStatus *)status
{
    [self drainEngineLog];
    NSString *response = [self command:@"GETINFO status/bootstrap-phase status/circuit-established net/listeners/socks traffic/read traffic/written\r\n"];
    if (!response) return NO;
    memset(status, 0, sizeof(*status));
    for (NSString *line in [response componentsSeparatedByString:@"\r\n"]) {
        if (![line hasPrefix:@"250-"]) continue;
        NSRange split = [line rangeOfString:@"="];
        if (split.location == NSNotFound || split.location < 4) return NO;
        NSString *key = [line substringWithRange:NSMakeRange(4, split.location - 4)];
        NSString *value = [line substringFromIndex:NSMaxRange(split)];
        if ([key isEqualToString:@"status/bootstrap-phase"]) {
            NSRange marker = [value rangeOfString:@"PROGRESS="];
            if (marker.location != NSNotFound) {
                NSInteger percent = [[value substringFromIndex:NSMaxRange(marker)] integerValue];
                if (percent >= 0 && percent <= 100) status->progress = percent;
            }
            NSRange tag = [value rangeOfString:@"TAG="];
            if (tag.location != NSNotFound) {
                NSString *name = [[[value substringFromIndex:NSMaxRange(tag)] componentsSeparatedByString:@" "] objectAtIndex:0];
                strlcpy(status->phase, [name UTF8String] ?: "", sizeof(status->phase));
            }
        } else if ([key isEqualToString:@"status/circuit-established"]) {
            status->established = [value isEqualToString:@"1"];
        } else if ([key isEqualToString:@"net/listeners/socks"]) {
            NSString *address = [value stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"\""]];
            if ([address hasPrefix:@"127.0.0.1:"]) {
                NSString *suffix = [address substringFromIndex:[@"127.0.0.1:" length]];
                NSInteger port = [suffix integerValue];
                if (port > 0 && port <= 65535 && [suffix isEqualToString:[NSString stringWithFormat:@"%ld", (long)port]])
                    status->port = (uint16_t)port;
            }
        } else if ([key isEqualToString:@"traffic/read"]) {
            status->received = strtoull([value UTF8String], NULL, 10);
        } else if ([key isEqualToString:@"traffic/written"]) {
            status->sent = strtoull([value UTF8String], NULL, 10);
        }
    }
    return YES;
}

static NSArray *OGTorReplyValues(NSString *reply, NSString *key)
{
    NSMutableArray *values = [NSMutableArray array];
    NSArray *lines = [reply componentsSeparatedByString:@"\r\n"];
    NSString *single = [NSString stringWithFormat:@"250-%@=", key];
    NSString *block = [NSString stringWithFormat:@"250+%@=", key];
    for (NSUInteger i = 0; i < lines.count; ++i) {
        NSString *line = [lines objectAtIndex:i];
        if ([line hasPrefix:single]) {
            [values addObject:[line substringFromIndex:single.length]];
        } else if ([line hasPrefix:block]) {
            NSString *first = [line substringFromIndex:block.length];
            if (first.length) [values addObject:first];
            for (++i; i < lines.count && ![[lines objectAtIndex:i] isEqualToString:@"."]; ++i)
                [values addObject:[lines objectAtIndex:i]];
        }
    }
    return values;
}

static NSArray *OGTorCircuitPath(NSString *line, NSString **identifier)
{
    NSArray *fields = [line componentsSeparatedByString:@" "];
    if (fields.count < 3 || ![[fields objectAtIndex:1] isEqualToString:@"BUILT"]) return nil;
    for (NSString *field in fields)
        if ([field hasPrefix:@"PURPOSE="] && ![field isEqualToString:@"PURPOSE=GENERAL"] &&
            ![field isEqualToString:@"PURPOSE=CONFLUX_LINKED"]) return nil;
    if (identifier) *identifier = [fields objectAtIndex:0];
    NSMutableArray *nodes = [NSMutableArray array];
    for (NSString *hop in [[fields objectAtIndex:2] componentsSeparatedByString:@","]) {
        if (![hop hasPrefix:@"$"] || hop.length < 41) return nil;
        NSString *fingerprint = [[hop substringWithRange:NSMakeRange(1, 40)] uppercaseString];
        NSString *name = hop.length > 42 ? [hop substringFromIndex:42] : @"";
        [nodes addObject:[NSDictionary dictionaryWithObjectsAndKeys:fingerprint, @"fingerprint", name, @"name", nil]];
    }
    return nodes;
}

- (NSArray *)circuitLines
{
    return OGTorReplyValues([self command:@"GETINFO circuit-status\r\n"], @"circuit-status");
}

- (NSArray *)firstHopFingerprints
{
    NSMutableArray *fingerprints = [NSMutableArray array];
    for (NSString *line in [self circuitLines]) {
        NSArray *path = OGTorCircuitPath(line, NULL);
        NSString *fingerprint = path.count ? [[path objectAtIndex:0] objectForKey:@"fingerprint"] : nil;
        if (fingerprint && ![fingerprints containsObject:fingerprint]) [fingerprints addObject:fingerprint];
    }
    return fingerprints;
}

- (NSString *)addressForFingerprint:(NSString *)fingerprint
{
    for (NSString *key in [NSArray arrayWithObjects:@"ns/id/", @"desc/id/", nil]) {
        NSString *name = [key stringByAppendingString:fingerprint];
        for (NSString *entry in OGTorReplyValues([self command:[NSString stringWithFormat:@"GETINFO %@\r\n", name]], name)) {
            NSArray *fields = [entry componentsSeparatedByString:@" "];
            if ([entry hasPrefix:@"r "] && fields.count >= 8) return [fields objectAtIndex:6];
            if ([entry hasPrefix:@"router "] && fields.count >= 4) return [fields objectAtIndex:2];
        }
    }
    return nil;
}

- (void)loadCountryData
{
    NSString *path = OGTorCountryDataPath();
    if (!path) return;
    NSString *key = @"ip-to-country/ipv4-available";
    NSArray *available = OGTorReplyValues([self command:[NSString stringWithFormat:@"GETINFO %@\r\n", key]], key);
    if (available.count && [[available objectAtIndex:0] isEqualToString:@"1"]) return;
    [self command:[NSString stringWithFormat:@"SETCONF GeoIPFile=%@\r\n", [OGTorSettings quoted:path]]];
}

- (NSArray *)circuits
{
    [self loadCountryData];
    NSMutableArray *circuits = [NSMutableArray array];
    NSMutableDictionary *details = [NSMutableDictionary dictionary];
    for (NSString *line in [self circuitLines]) {
        NSString *identifier = nil;
        NSArray *path = OGTorCircuitPath(line, &identifier);
        if (!path.count) continue;
        NSMutableArray *nodes = [NSMutableArray array];
        for (NSDictionary *hop in path) {
            NSString *fingerprint = [hop objectForKey:@"fingerprint"];
            NSMutableDictionary *node = [details objectForKey:fingerprint];
            if (!node) {
                node = [NSMutableDictionary dictionaryWithDictionary:hop];
                NSString *address = [self addressForFingerprint:fingerprint];
                if (address) {
                    [node setObject:address forKey:@"address"];
                    NSString *key = [@"ip-to-country/" stringByAppendingString:address];
                    NSArray *countries = OGTorReplyValues([self command:[NSString stringWithFormat:@"GETINFO %@\r\n", key]], key);
                    NSString *country = countries.count ? [countries objectAtIndex:0] : nil;
                    if (country.length == 2 && ![country isEqualToString:@"??"]) [node setObject:country forKey:@"country"];
                }
                [details setObject:node forKey:fingerprint];
            }
            [nodes addObject:node];
        }
        [circuits addObject:[NSDictionary dictionaryWithObjectsAndKeys:identifier, @"id", nodes, @"nodes", nil]];
    }
    return circuits;
}

- (BOOL)newIdentity
{
    return [self command:@"SIGNAL NEWNYM\r\n"] != nil;
}

- (NSUInteger)closeUnbuiltCircuits
{
    NSUInteger closed = 0;
    for (NSString *line in [self circuitLines]) {
        NSArray *fields = [line componentsSeparatedByString:@" "];
        if (fields.count < 2) continue;
        NSString *status = [fields objectAtIndex:1];
        if (![status isEqualToString:@"LAUNCHED"] && ![status isEqualToString:@"EXTENDED"]) continue;
        BOOL general = NO;
        for (NSString *field in fields)
            if ([field isEqualToString:@"PURPOSE=GENERAL"] || [field isEqualToString:@"PURPOSE=CONFLUX_UNLINKED"]) general = YES;
        if (!general) continue;
        NSString *identifier = [fields objectAtIndex:0];
        if ([identifier rangeOfCharacterFromSet:[[NSCharacterSet decimalDigitCharacterSet] invertedSet]].location != NSNotFound) continue;
        if ([self command:[NSString stringWithFormat:@"CLOSECIRCUIT %@\r\n", identifier]]) ++closed;
    }
    return closed;
}
@end
#endif
