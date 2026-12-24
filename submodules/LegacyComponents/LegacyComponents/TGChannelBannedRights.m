#import "TGChannelBannedRights.h"

#import "PSKeyValueCoder.h"

@interface TGChannelBannedRights () {
    int32_t _flags;
}

@end

@implementation TGChannelBannedRights

- (instancetype)initWithBanReadMessages:(bool)banReadMessages banSendMessages:(bool)banSendMessages banSendMedia:(bool)banSendMedia banSendStickers:(bool)banSendStickers banSendGifs:(bool)banSendGifs banSendGames:(bool)banSendGames banSendInline:(bool)banSendInline banEmbedLinks:(bool)banEmbedLinks timeout:(int32_t)timeout {
    int32_t flags = 0;
    if (banReadMessages) {
        flags |= TGChannelBannedRightsViewMessages;
    }
    if (banSendMessages) {
        flags |= TGChannelBannedRightsSendMessages;
    }
    if (banSendMedia) {
        flags |= TGChannelBannedRightsSendMedia;
    }
    if (banSendStickers) {
        flags |= TGChannelBannedRightsSendStickers;
    }
    if (banSendGifs) {
        flags |= TGChannelBannedRightsSendGifs;
    }
    if (banSendGames) {
        flags |= TGChannelBannedRightsSendGames;
    }
    if (banSendInline) {
        flags |= TGChannelBannedRightsSendInline;
    }
    if (banEmbedLinks) {
        flags |= TGChannelBannedRightsEmbedLinks;
    }
    return [self initWithFlags:flags timeout:timeout];
}

- (instancetype)initWithFlags:(int32_t)flags timeout:(int32_t)timeout {
    self = [super init];
    if (self != nil) {
        _flags = flags;
        _timeout = timeout;
    }
    return self;
}

- (bool)banReadMessages {
    return (_flags & TGChannelBannedRightsViewMessages) != 0;
}

- (bool)banSendMessages {
    return (_flags & TGChannelBannedRightsSendMessages) != 0;
}

- (bool)banSendMedia {
    return (_flags & TGChannelBannedRightsSendMedia) != 0;
}

- (bool)banSendStickers {
    return (_flags & TGChannelBannedRightsSendStickers) != 0;
}

- (bool)banSendGifs {
    return (_flags & TGChannelBannedRightsSendGifs) != 0;
}

- (bool)banSendGames {
    return (_flags & TGChannelBannedRightsSendGames) != 0;
}

- (bool)banSendInline {
    return (_flags & TGChannelBannedRightsSendInline) != 0;
}

- (bool)banEmbedLinks {
    return (_flags & TGChannelBannedRightsEmbedLinks) != 0;
}

- (int32_t)tlFlags {
    return _flags;
}

- (bool)hasFlag:(TGChannelBannedRightsFlags)flag {
    return (_flags & flag) != 0;
}

- (TGChannelBannedRights *)withFlag:(TGChannelBannedRightsFlags)flag enabled:(bool)enabled {
    return [[TGChannelBannedRights alloc] initWithFlags:enabled ? (_flags | flag) : (_flags & ~flag) timeout:_timeout];
}

- (TGChannelBannedRights *)withTimeout:(int32_t)timeout {
    return [[TGChannelBannedRights alloc] initWithFlags:_flags timeout:timeout];
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder {
    return [self initWithFlags:[coder decodeInt32ForCKey:"f"] timeout:[coder decodeInt32ForCKey:"t"]];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder {
    [coder encodeInt32:_flags forCKey:"f"];
    [coder encodeInt32:_timeout forCKey:"t"];
}

- (BOOL)isEqual:(id)object {
    if ([object isKindOfClass:[TGChannelBannedRights class]] && [((TGChannelBannedRights *)object) tlFlags] == _flags && ((TGChannelBannedRights *)object)->_timeout == _timeout) {
        return true;
    } else {
        return false;
    }
}

- (NSUInteger)hash {
    return (NSUInteger)_flags;
}

- (int32_t)numberOfRestrictions {
    uint32_t flags = (uint32_t)_flags;
    int32_t count = 0;
    while (flags != 0) {
        if ((flags & 1) != 0) {
            count++;
        }
        flags = flags >> 1;
    }
    return count;
}

@end
