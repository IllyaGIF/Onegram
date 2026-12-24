#import "TGOnegramLastFM.h"

#import <CommonCrypto/CommonDigest.h>
#import <UIKit/UIKit.h>

#import "TGOnegramSettings.h"
#import "TGTelegraph.h"
#import "TGMusicPlayer.h"
#import "TGMusicPlayerItem.h"
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

static NSString *const TGOnegramLastFMApiKeyKey = @"Onegram.LastFM.ApiKey";
static NSString *const TGOnegramLastFMApiSecretKey = @"Onegram.LastFM.ApiSecret";
static NSString *const TGOnegramLastFMUsernameKey = @"Onegram.LastFM.Username";
static NSString *const TGOnegramLastFMPendingKey = @"Onegram.LastFM.Pending";
static const NSUInteger TGOnegramLastFMMaxPending = 500;

@interface TGOnegramLastFM ()
{
    id<SDisposable> _statusDisposable;
    id _currentItemKey;
    NSString *_currentArtist;
    NSString *_currentTitle;
    int32_t _currentDuration;
    int32_t _currentStartDate;
    NSTimeInterval _listenedTime;
    NSTimeInterval _playStartTime;
    bool _currentScrobbled;
    bool _flushing;
}

@end

@implementation TGOnegramLastFM

+ (instancetype)instance
{
    static TGOnegramLastFM *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        instance = [[TGOnegramLastFM alloc] init];
    });
    return instance;
}

+ (NSString *)apiKey
{
    NSString *value = [[NSUserDefaults standardUserDefaults] stringForKey:TGOnegramLastFMApiKeyKey];
    return value ?: @"";
}

+ (NSString *)apiSecret
{
    return [TGOnegramSettings secretForKey:TGOnegramSecretLastFMSecret];
}

+ (void)setApiKey:(NSString *)apiKey secret:(NSString *)secret
{
    NSString *trimmedKey = [apiKey stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *trimmedSecret = [secret stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmedKey.length == 0)
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:TGOnegramLastFMApiKeyKey];
    else
        [[NSUserDefaults standardUserDefaults] setObject:trimmedKey forKey:TGOnegramLastFMApiKeyKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    [TGOnegramSettings setSecret:trimmedSecret forKey:TGOnegramSecretLastFMSecret];
    [self logout];
}

+ (NSString *)username
{
    return [[NSUserDefaults standardUserDefaults] stringForKey:TGOnegramLastFMUsernameKey] ?: @"";
}

+ (NSString *)sessionKey
{
    return [TGOnegramSettings secretForKey:TGOnegramSecretLastFMSession];
}

+ (bool)isLoggedIn
{
    return [self sessionKey].length != 0 && [self apiKey].length != 0 && [self apiSecret].length != 0;
}

+ (void)logout
{
    [TGOnegramSettings setSecret:@"" forKey:TGOnegramSecretLastFMSession];
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:TGOnegramLastFMUsernameKey];
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:TGOnegramLastFMPendingKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

+ (NSUInteger)pendingScrobbleCount
{
    return [[[NSUserDefaults standardUserDefaults] arrayForKey:TGOnegramLastFMPendingKey] count];
}

+ (NSString *)md5:(NSString *)string
{
    NSData *data = [string dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char digest[CC_MD5_DIGEST_LENGTH];
    CC_MD5(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *result = [[NSMutableString alloc] initWithCapacity:CC_MD5_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_MD5_DIGEST_LENGTH; i++)
        [result appendFormat:@"%02x", digest[i]];
    return result;
}

+ (NSString *)escape:(NSString *)string
{
    NSString *escaped = (__bridge_transfer NSString *)CFURLCreateStringByAddingPercentEscapes(kCFAllocatorDefault, (__bridge CFStringRef)string, NULL, CFSTR(":/?#[]@!$&'()*+,;="), kCFStringEncodingUTF8);
    return escaped ?: @"";
}

+ (NSDictionary *)performMethod:(NSString *)method parameters:(NSDictionary *)parameters error:(NSString **)errorMessage
{
    NSString *apiKey = [self apiKey];
    NSString *secret = [self apiSecret];
    if (apiKey.length == 0 || secret.length == 0 || NSClassFromString(@"NSJSONSerialization") == nil)
    {
        if (errorMessage != NULL)
            *errorMessage = TGLocalized(@"OnegramLastFM.NoKeys");
        return nil;
    }
    NSMutableDictionary *allParameters = [[NSMutableDictionary alloc] initWithDictionary:parameters];
    allParameters[@"method"] = method;
    allParameters[@"api_key"] = apiKey;
    NSArray *sortedKeys = [[allParameters allKeys] sortedArrayUsingSelector:@selector(compare:)];
    NSMutableString *signatureBase = [[NSMutableString alloc] init];
    for (NSString *key in sortedKeys)
        [signatureBase appendFormat:@"%@%@", key, allParameters[key]];
    [signatureBase appendString:secret];
    allParameters[@"api_sig"] = [self md5:signatureBase];
    allParameters[@"format"] = @"json";
    NSMutableArray *pairs = [[NSMutableArray alloc] init];
    for (NSString *key in allParameters)
        [pairs addObject:[[NSString alloc] initWithFormat:@"%@=%@", [self escape:key], [self escape:[allParameters[key] description]]]];
    NSMutableURLRequest *request = [[NSMutableURLRequest alloc] initWithURL:[NSURL URLWithString:@"https://ws.audioscrobbler.com/2.0/"]];
    request.HTTPMethod = @"POST";
    request.timeoutInterval = 20.0;
    [request setValue:@"application/x-www-form-urlencoded" forHTTPHeaderField:@"Content-Type"];
    request.HTTPBody = [[pairs componentsJoinedByString:@"&"] dataUsingEncoding:NSUTF8StringEncoding];
    NSURLResponse *response = nil;
    NSError *error = nil;
    NSData *data = [NSURLConnection sendSynchronousRequest:request returningResponse:&response error:&error];
    id json = data.length != 0 ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    if (![json isKindOfClass:[NSDictionary class]])
    {
        if (errorMessage != NULL)
            *errorMessage = error.localizedDescription ?: TGLocalized(@"OnegramLastFM.Failed");
        return nil;
    }
    if (json[@"error"] != nil)
    {
        if (errorMessage != NULL)
            *errorMessage = [json[@"message"] isKindOfClass:[NSString class]] ? json[@"message"] : TGLocalized(@"OnegramLastFM.Failed");
        return nil;
    }
    return json;
}

+ (SSignal *)loginWithUsername:(NSString *)username password:(NSString *)password
{
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^
        {
            NSString *errorMessage = nil;
            NSDictionary *result = [self performMethod:@"auth.getMobileSession" parameters:@{@"username": username ?: @"", @"password": password ?: @""} error:&errorMessage];
            NSDictionary *session = [result[@"session"] isKindOfClass:[NSDictionary class]] ? result[@"session"] : nil;
            NSString *key = [session[@"key"] isKindOfClass:[NSString class]] ? session[@"key"] : nil;
            if (key.length == 0)
            {
                [subscriber putError:errorMessage ?: TGLocalized(@"OnegramLastFM.Failed")];
                return;
            }
            [TGOnegramSettings setSecret:key forKey:TGOnegramSecretLastFMSession];
            NSString *name = [session[@"name"] isKindOfClass:[NSString class]] ? session[@"name"] : username;
            [[NSUserDefaults standardUserDefaults] setObject:name forKey:TGOnegramLastFMUsernameKey];
            [[NSUserDefaults standardUserDefaults] synchronize];
            [subscriber putNext:name];
            [subscriber putCompletion];
        });
        return nil;
    }];
}

- (void)start
{
    if (_statusDisposable != nil)
        return;
    __weak TGOnegramLastFM *weakSelf = self;
    _statusDisposable = [[TGTelegraphInstance.musicPlayer playingStatus] startWithNext:^(TGMusicPlayerStatus *status)
    {
        [weakSelf processStatus:status];
    }];
    [self flushPending];
}

- (bool)enabled
{
    return [TGOnegramSettings boolForKey:TGOnegramSettingPlayerLastFMScrobble] && [TGOnegramLastFM isLoggedIn];
}

- (void)accumulateListening
{
    if (_playStartTime > 0.0)
    {
        _listenedTime += MAX(0.0, CFAbsoluteTimeGetCurrent() - _playStartTime);
        _playStartTime = 0.0;
    }
}

- (void)processStatus:(TGMusicPlayerStatus *)status
{
    TGMusicPlayerItem *item = status.item;
    bool eligible = item != nil && !status.isVoice && !status.isRoundMessage && item.title.length != 0 && item.performer.length != 0;
    id key = eligible ? item.key : nil;
    if (key == nil || ![key isEqual:_currentItemKey])
    {
        [self scrobbleCurrentItemIfEligible];
        _currentItemKey = key;
        _currentArtist = eligible ? item.performer : nil;
        _currentTitle = eligible ? item.title : nil;
        _currentDuration = eligible ? (item.duration > 0 ? item.duration : (int32_t)status.duration) : 0;
        _currentStartDate = (int32_t)[[NSDate date] timeIntervalSince1970];
        _listenedTime = 0.0;
        _playStartTime = 0.0;
        _currentScrobbled = false;
        if (eligible && !status.paused && [self enabled])
            [self updateNowPlaying];
    }
    if (_currentItemKey == nil)
        return;
    if (status.paused)
        [self scrobbleCurrentItemIfEligible];
    else if (_playStartTime <= 0.0)
        _playStartTime = CFAbsoluteTimeGetCurrent();
}

- (void)scrobbleCurrentItemIfEligible
{
    [self accumulateListening];
    if (!_currentScrobbled && _currentDuration > 30 && _listenedTime >= MIN(240.0, _currentDuration / 2.0) && [self enabled])
    {
        _currentScrobbled = true;
        [self enqueueScrobble:@{@"artist": _currentArtist, @"track": _currentTitle, @"timestamp": [[NSString alloc] initWithFormat:@"%d", _currentStartDate], @"duration": [[NSString alloc] initWithFormat:@"%d", _currentDuration]}];
    }
}

- (void)updateNowPlaying
{
    NSDictionary *parameters = @{@"artist": _currentArtist ?: @"", @"track": _currentTitle ?: @"", @"duration": [[NSString alloc] initWithFormat:@"%d", _currentDuration], @"sk": [TGOnegramLastFM sessionKey] ?: @""};
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^
    {
        NSString *errorMessage = nil;
        if ([TGOnegramLastFM performMethod:@"track.updateNowPlaying" parameters:parameters error:&errorMessage] == nil)
            TGLog(@"[Onegram] Last.fm now playing failed: %@", errorMessage);
    });
}

- (void)enqueueScrobble:(NSDictionary *)scrobble
{
    NSMutableArray *pending = [[NSMutableArray alloc] initWithArray:[[NSUserDefaults standardUserDefaults] arrayForKey:TGOnegramLastFMPendingKey] ?: @[]];
    [pending addObject:scrobble];
    if (pending.count > TGOnegramLastFMMaxPending)
        [pending removeObjectsInRange:NSMakeRange(0, pending.count - TGOnegramLastFMMaxPending)];
    [[NSUserDefaults standardUserDefaults] setObject:pending forKey:TGOnegramLastFMPendingKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    [self flushPending];
}

- (void)flushPending
{
    if (_flushing || ![self enabled])
        return;
    NSArray *pending = [[NSUserDefaults standardUserDefaults] arrayForKey:TGOnegramLastFMPendingKey];
    if (pending.count == 0)
        return;
    _flushing = true;
    NSArray *batch = [pending subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)50, pending.count))];
    NSString *sessionKey = [TGOnegramLastFM sessionKey] ?: @"";
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^
    {
        NSMutableDictionary *parameters = [[NSMutableDictionary alloc] init];
        parameters[@"sk"] = sessionKey;
        NSUInteger index = 0;
        for (NSDictionary *scrobble in batch)
        {
            for (NSString *field in @[@"artist", @"track", @"timestamp", @"duration"])
            {
                if ([scrobble[field] isKindOfClass:[NSString class]])
                    parameters[[[NSString alloc] initWithFormat:@"%@[%d]", field, (int)index]] = scrobble[field];
            }
            index++;
        }
        NSString *errorMessage = nil;
        bool success = [TGOnegramLastFM performMethod:@"track.scrobble" parameters:parameters error:&errorMessage] != nil;
        dispatch_async(dispatch_get_main_queue(), ^
        {
            _flushing = false;
            if (!success)
            {
                TGLog(@"[Onegram] Last.fm scrobble failed: %@", errorMessage);
                return;
            }
            NSMutableArray *remaining = [[NSMutableArray alloc] initWithArray:[[NSUserDefaults standardUserDefaults] arrayForKey:TGOnegramLastFMPendingKey] ?: @[]];
            [remaining removeObjectsInRange:NSMakeRange(0, MIN(batch.count, remaining.count))];
            [[NSUserDefaults standardUserDefaults] setObject:remaining forKey:TGOnegramLastFMPendingKey];
            [[NSUserDefaults standardUserDefaults] synchronize];
            if (remaining.count != 0)
                [self flushPending];
        });
    });
}

@end
