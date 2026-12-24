#import "TGCachedPeerSettings.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

@implementation TGCachedPeerSettings

- (instancetype)initWithReportSpamState:(TGCachedPeerReportSpamState)reportSpamState {
    self = [super init];
    if (self != nil) {
        _reportSpamState = reportSpamState;
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder {
    self = [self initWithReportSpamState:(TGCachedPeerReportSpamState)[coder decodeInt32ForCKey:"reportSpamState"]];
    if (self != nil) {
        _phoneCountry = [coder decodeStringForCKey:"phoneCountry"];
        _registrationMonth = [coder decodeStringForCKey:"registrationMonth"];
    }
    return self;
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder {
    [coder encodeInt32:_reportSpamState forCKey:"reportSpamState"];
    [coder encodeString:_phoneCountry forCKey:"phoneCountry"];
    [coder encodeString:_registrationMonth forCKey:"registrationMonth"];
}

- (TGCachedPeerSettings *)updateReportSpamState:(TGCachedPeerReportSpamState)reportSpamState {
    TGCachedPeerSettings *settings = [[TGCachedPeerSettings alloc] initWithReportSpamState:reportSpamState];
    settings->_phoneCountry = _phoneCountry;
    settings->_registrationMonth = _registrationMonth;
    return settings;
}

- (TGCachedPeerSettings *)updatePhoneCountry:(NSString *)phoneCountry registrationMonth:(NSString *)registrationMonth {
    TGCachedPeerSettings *settings = [[TGCachedPeerSettings alloc] initWithReportSpamState:_reportSpamState];
    settings->_phoneCountry = phoneCountry;
    settings->_registrationMonth = registrationMonth;
    return settings;
}

@end
