#import "OGExtensionPeer.h"

#import "../OnegramRuntime/OGPeerSnapshot.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"
#import "../submodules/MtProtoKit/MTProtoKit/MTBuffer.h"

static const int32_t OGExtensionInputPeerSelf = (int32_t)0x7da07ec9;
static const int32_t OGExtensionInputPeerChat = (int32_t)0x35a95cb9;
static const int32_t OGExtensionInputPeerUser = (int32_t)0xdde8a54c;
static const int32_t OGExtensionInputPeerChannel = (int32_t)0x27bcbbfc;
static const NSUInteger OGExtensionPeerColorCount = 7;
static const NSUInteger OGExtensionPhoneSignificantDigits = 10;
static const NSUInteger OGExtensionPhoneMinimumDigits = 5;

static NSString *OGExtensionPhoneDigits(NSString *phoneNumber)
{
    NSCharacterSet *separators = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet];
    NSString *digits = [[phoneNumber componentsSeparatedByCharactersInSet:separators] componentsJoinedByString:@""];
    return digits.length > OGExtensionPhoneSignificantDigits ? [digits substringFromIndex:digits.length - OGExtensionPhoneSignificantDigits] : digits;
}

static NSString *OGExtensionFirstCharacter(NSString *string)
{
    return string.length == 0 ? @"" : [[string substringWithRange:[string rangeOfComposedCharacterSequenceAtIndex:0]] uppercaseString];
}

@implementation OGExtensionPeer

- (instancetype)initWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash title:(NSString *)title phoneNumber:(NSString *)phoneNumber avatarData:(NSData *)avatarData isSelf:(bool)isSelf
{
    self = [super init];
    if (self != nil)
    {
        _peerId = peerId;
        _accessHash = accessHash;
        _title = title;
        _phoneNumber = phoneNumber;
        _avatarData = avatarData;
        _isSelf = isSelf;
    }
    return self;
}

+ (instancetype)selfPeerWithUserId:(int64_t)userId title:(NSString *)title
{
    return [[self alloc] initWithPeerId:userId accessHash:0 title:title phoneNumber:nil avatarData:nil isSelf:true];
}

+ (NSArray *)peersFromSnapshotEntries:(NSArray *)entries
{
    NSMutableArray *peers = [[NSMutableArray alloc] init];
    for (NSDictionary *entry in entries)
        [peers addObject:[[self alloc] initWithPeerId:[entry[OGPeerSnapshotPeerIdKey] longLongValue] accessHash:[entry[OGPeerSnapshotAccessHashKey] longLongValue] title:entry[OGPeerSnapshotTitleKey] phoneNumber:entry[OGPeerSnapshotPhoneKey] avatarData:entry[OGPeerSnapshotAvatarKey] isSelf:false]];
    return peers;
}

- (bool)isUser
{
    return TGPeerIdIsUser(_peerId);
}

- (bool)matchesQuery:(NSString *)query
{
    NSStringCompareOptions options = NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch;
    for (NSString *part in [query componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]])
    {
        if (part.length == 0)
            continue;
        bool found = [_title rangeOfString:part options:options | NSAnchoredSearch].location != NSNotFound || [_title rangeOfString:[@" " stringByAppendingString:part] options:options].location != NSNotFound;
        if (!found)
            return false;
    }
    return true;
}

- (bool)matchesPhoneNumber:(NSString *)phoneNumber
{
    NSString *digits = OGExtensionPhoneDigits(phoneNumber);
    return digits.length >= OGExtensionPhoneMinimumDigits && [digits isEqualToString:OGExtensionPhoneDigits(_phoneNumber)];
}

- (NSUInteger)colorIndex
{
    int64_t identifier = _peerId;
    if (TGPeerIdIsChannel(_peerId))
        identifier = TGChannelIdFromPeerId(_peerId);
    else if (TGPeerIdIsGroup(_peerId))
        identifier = TGGroupIdFromPeerId(_peerId);
    return (NSUInteger)(identifier % (int64_t)OGExtensionPeerColorCount);
}

- (NSString *)initials
{
    NSMutableArray *words = [[_title componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] mutableCopy];
    [words removeObject:@""];
    if (words.count == 0)
        return @"";
    if (words.count == 1 || !self.isUser)
        return OGExtensionFirstCharacter(words[0]);
    return [OGExtensionFirstCharacter(words[0]) stringByAppendingString:OGExtensionFirstCharacter(words.lastObject)];
}

- (void)appendInputPeerToBuffer:(MTBuffer *)buffer
{
    if (_isSelf)
        [buffer appendInt32:OGExtensionInputPeerSelf];
    else if (TGPeerIdIsGroup(_peerId))
    {
        [buffer appendInt32:OGExtensionInputPeerChat];
        [buffer appendInt64:TGGroupIdFromPeerId(_peerId)];
    }
    else
    {
        bool isChannel = TGPeerIdIsChannel(_peerId);
        [buffer appendInt32:isChannel ? OGExtensionInputPeerChannel : OGExtensionInputPeerUser];
        [buffer appendInt64:isChannel ? TGChannelIdFromPeerId(_peerId) : _peerId];
        [buffer appendInt64:_accessHash];
    }
}

@end
