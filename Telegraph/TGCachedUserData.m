#import "TGCachedUserData.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGBusinessInfo.h"
#import "TGBotVerification.h"

@implementation TGCachedUserGroupsInCommon

- (instancetype)initWithGroups:(NSArray *)groupList {
    self = [super init];
    if (self != nil) {
        _groups = groupList;
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder {
    return [self initWithGroups:[coder decodeArrayForCKey:"g"]];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder {
    [coder encodeArray:_groups forCKey:"g"];
}

@end

@implementation TGCachedUserData

- (instancetype)initWithAbout:(NSString *)about groupsInCommonCount:(int32_t)groupsInCommonCount groupsInCommon:(TGCachedUserGroupsInCommon *)groupsInCommon supportsCalls:(bool)supportsCalls callsPrivate:(bool)callsPrivate {
    self = [super init];
    if (self != nil) {
        _about = about;
        _groupsInCommonCount = groupsInCommonCount;
        _groupsInCommon = groupsInCommon;
        _supportsCalls = supportsCalls;
        _callsPrivate = callsPrivate;
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder {
    self = [self initWithAbout:[coder decodeStringForCKey:"about"] groupsInCommonCount:[coder decodeInt32ForCKey:"gcnt"] groupsInCommon:[coder decodeObjectForCKey:"gc"] supportsCalls:[coder decodeInt32ForCKey:"sc"] != 0 callsPrivate:[coder decodeInt32ForCKey:"cp"] != 0];
    if (self != nil) {
        _businessInfo = [coder decodeObjectForCKey:"biz"];
        _botVerification = [coder decodeObjectForCKey:"bv"];
    }
    return self;
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder {
    [coder encodeString:_about forCKey:"about"];
    [coder encodeInt32:_groupsInCommonCount forCKey:"gcnt"];
    [coder encodeObject:_groupsInCommon forCKey:"gc"];
    [coder encodeInt32:_supportsCalls ? 1 : 0 forCKey:"sc"];
    [coder encodeInt32:_callsPrivate ? 1 : 0 forCKey:"cp"];
    if (_businessInfo != nil) {
        [coder encodeObject:_businessInfo forCKey:"biz"];
    }
    if (_botVerification != nil) {
        [coder encodeObject:_botVerification forCKey:"bv"];
    }
}

- (TGCachedUserData *)updateAbout:(NSString *)about {
    TGCachedUserData *data = [[TGCachedUserData alloc] initWithAbout:about groupsInCommonCount:_groupsInCommonCount groupsInCommon:_groupsInCommon supportsCalls:_supportsCalls callsPrivate:_callsPrivate];
    data->_businessInfo = _businessInfo;
    data->_botVerification = _botVerification;
    return data;
}

- (TGCachedUserData *)updateGroupsInCommon:(TGCachedUserGroupsInCommon *)groupsInCommon {
    TGCachedUserData *data = [[TGCachedUserData alloc] initWithAbout:_about groupsInCommonCount:_groupsInCommonCount groupsInCommon:groupsInCommon supportsCalls:_supportsCalls callsPrivate:_callsPrivate];
    data->_businessInfo = _businessInfo;
    data->_botVerification = _botVerification;
    return data;
}

- (TGCachedUserData *)updateGroupsInCommonCount:(int32_t)groupsInCommonCount {
    TGCachedUserData *data = [[TGCachedUserData alloc] initWithAbout:_about groupsInCommonCount:groupsInCommonCount groupsInCommon:_groupsInCommon supportsCalls:_supportsCalls callsPrivate:_callsPrivate];
    data->_businessInfo = _businessInfo;
    data->_botVerification = _botVerification;
    return data;
}

- (TGCachedUserData *)updateSupportsCalls:(bool)supportsCalls {
    TGCachedUserData *data = [[TGCachedUserData alloc] initWithAbout:_about groupsInCommonCount:_groupsInCommonCount groupsInCommon:_groupsInCommon supportsCalls:supportsCalls callsPrivate:_callsPrivate];
    data->_businessInfo = _businessInfo;
    data->_botVerification = _botVerification;
    return data;
}

- (TGCachedUserData *)updateCallsPrivate:(bool)callsPrivate {
    TGCachedUserData *data = [[TGCachedUserData alloc] initWithAbout:_about groupsInCommonCount:_groupsInCommonCount groupsInCommon:_groupsInCommon supportsCalls:_supportsCalls callsPrivate:callsPrivate];
    data->_businessInfo = _businessInfo;
    data->_botVerification = _botVerification;
    return data;
}

- (TGCachedUserData *)updateBusinessInfo:(TGBusinessInfo *)businessInfo {
    TGCachedUserData *data = [[TGCachedUserData alloc] initWithAbout:_about groupsInCommonCount:_groupsInCommonCount groupsInCommon:_groupsInCommon supportsCalls:_supportsCalls callsPrivate:_callsPrivate];
    data->_businessInfo = businessInfo;
    data->_botVerification = _botVerification;
    return data;
}

- (TGCachedUserData *)updateBotVerification:(TGBotVerification *)botVerification {
    TGCachedUserData *data = [[TGCachedUserData alloc] initWithAbout:_about groupsInCommonCount:_groupsInCommonCount groupsInCommon:_groupsInCommon supportsCalls:_supportsCalls callsPrivate:_callsPrivate];
    data->_businessInfo = _businessInfo;
    data->_botVerification = botVerification;
    return data;
}

@end
