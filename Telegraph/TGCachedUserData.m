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
        _copyProtectedBySelf = [coder decodeInt32ForCKey:"cps"] != 0;
        _copyProtectedByPeer = [coder decodeInt32ForCKey:"cpp"] != 0;
        _copyProtectionEnableDate = [coder decodeInt32ForCKey:"cpd"];
        _contactNote = [coder decodeStringForCKey:"note"];
        _hasPersonalPhoto = [coder decodeInt32ForCKey:"pp"] != 0;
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
    [coder encodeInt32:_copyProtectedBySelf ? 1 : 0 forCKey:"cps"];
    [coder encodeInt32:_copyProtectedByPeer ? 1 : 0 forCKey:"cpp"];
    [coder encodeInt32:_copyProtectionEnableDate forCKey:"cpd"];
    if (_contactNote.length != 0) {
        [coder encodeString:_contactNote forCKey:"note"];
    }
    [coder encodeInt32:_hasPersonalPhoto ? 1 : 0 forCKey:"pp"];
}

- (TGCachedUserData *)_mutableCopyOfData {
    TGCachedUserData *data = [[TGCachedUserData alloc] initWithAbout:_about groupsInCommonCount:_groupsInCommonCount groupsInCommon:_groupsInCommon supportsCalls:_supportsCalls callsPrivate:_callsPrivate];
    data->_businessInfo = _businessInfo;
    data->_botVerification = _botVerification;
    data->_copyProtectedBySelf = _copyProtectedBySelf;
    data->_copyProtectedByPeer = _copyProtectedByPeer;
    data->_copyProtectionEnableDate = _copyProtectionEnableDate;
    data->_contactNote = _contactNote;
    data->_hasPersonalPhoto = _hasPersonalPhoto;
    return data;
}

- (TGCachedUserData *)updateAbout:(NSString *)about {
    TGCachedUserData *data = [self _mutableCopyOfData];
    data->_about = about;
    return data;
}

- (TGCachedUserData *)updateGroupsInCommon:(TGCachedUserGroupsInCommon *)groupsInCommon {
    TGCachedUserData *data = [self _mutableCopyOfData];
    data->_groupsInCommon = groupsInCommon;
    return data;
}

- (TGCachedUserData *)updateGroupsInCommonCount:(int32_t)groupsInCommonCount {
    TGCachedUserData *data = [self _mutableCopyOfData];
    data->_groupsInCommonCount = groupsInCommonCount;
    return data;
}

- (TGCachedUserData *)updateSupportsCalls:(bool)supportsCalls {
    TGCachedUserData *data = [self _mutableCopyOfData];
    data->_supportsCalls = supportsCalls;
    return data;
}

- (TGCachedUserData *)updateCallsPrivate:(bool)callsPrivate {
    TGCachedUserData *data = [self _mutableCopyOfData];
    data->_callsPrivate = callsPrivate;
    return data;
}

- (TGCachedUserData *)updateBusinessInfo:(TGBusinessInfo *)businessInfo {
    TGCachedUserData *data = [self _mutableCopyOfData];
    data->_businessInfo = businessInfo;
    return data;
}

- (TGCachedUserData *)updateBotVerification:(TGBotVerification *)botVerification {
    TGCachedUserData *data = [self _mutableCopyOfData];
    data->_botVerification = botVerification;
    return data;
}

- (TGCachedUserData *)updateCopyProtectedBySelf:(bool)copyProtectedBySelf byPeer:(bool)copyProtectedByPeer {
    TGCachedUserData *data = [self _mutableCopyOfData];
    data->_copyProtectedBySelf = copyProtectedBySelf;
    data->_copyProtectedByPeer = copyProtectedByPeer;
    if (!copyProtectedBySelf) {
        data->_copyProtectionEnableDate = 0;
    }
    return data;
}

- (TGCachedUserData *)updateCopyProtectionEnableDate:(int32_t)copyProtectionEnableDate {
    TGCachedUserData *data = [self _mutableCopyOfData];
    data->_copyProtectionEnableDate = copyProtectionEnableDate;
    return data;
}

- (TGCachedUserData *)updateContactNote:(NSString *)contactNote {
    TGCachedUserData *data = [self _mutableCopyOfData];
    data->_contactNote = contactNote;
    return data;
}

- (TGCachedUserData *)updateHasPersonalPhoto:(bool)hasPersonalPhoto {
    TGCachedUserData *data = [self _mutableCopyOfData];
    data->_hasPersonalPhoto = hasPersonalPhoto;
    return data;
}

@end
