#import "TGAuthSession.h"

static const int32_t TGAuthSessionFlagCurrent = 1 << 0;
static const int32_t TGAuthSessionFlagPasswordPending = 1 << 2;
static const int32_t TGAuthSessionFlagSecretChatsDisabled = 1 << 3;
static const int32_t TGAuthSessionFlagCallsDisabled = 1 << 4;

@implementation TGAuthSession

- (instancetype)initWithSessionHash:(int64_t)sessionHash flags:(int32_t)flags deviceModel:(NSString *)deviceModel platform:(NSString *)platform systemVersion:(NSString *)systemVersion apiId:(int32_t)apiId appName:(NSString *)appName appVersion:(NSString *)appVersion dateCreated:(int32_t)dateCreated dateActive:(int32_t)dateActive ip:(NSString *)ip country:(NSString *)country region:(NSString *)region
{
    self = [super init];
    if (self != nil)
    {
        _sessionHash = sessionHash;
        _flags = flags;
        _deviceModel = deviceModel;
        _platform = platform;
        _systemVersion = systemVersion;
        _apiId = apiId;
        _appName = appName;
        _appVersion = appVersion;
        _dateCreated = dateCreated;
        _dateActive = dateActive;
        _ip = ip;
        _country = country;
        _region = region;
    }
    return self;
}

- (bool)isCurrent
{
    return _sessionHash == 0 || (_flags & TGAuthSessionFlagCurrent) != 0;
}

- (bool)isPasswordPending
{
    return (_flags & TGAuthSessionFlagPasswordPending) != 0;
}

- (bool)acceptsSecretChats
{
    return (_flags & TGAuthSessionFlagSecretChatsDisabled) == 0;
}

- (bool)acceptsCalls
{
    return (_flags & TGAuthSessionFlagCallsDisabled) == 0;
}

@end
