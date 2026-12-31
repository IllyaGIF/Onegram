#import "TGMessageViewCountContentProperty.h"

#import "PSKeyValueCoder.h"

@implementation TGMessageViewCountContentProperty

- (instancetype)initWithViewCount:(int32_t)viewCount {
    return [self initWithViewCount:viewCount forwardCount:0];
}

- (instancetype)initWithViewCount:(int32_t)viewCount forwardCount:(int32_t)forwardCount {
    if ((self = [super init]) != nil) {
        _viewCount = viewCount;
        _forwardCount = forwardCount;
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder {
    return [self initWithViewCount:[coder decodeInt32ForCKey:"vc"] forwardCount:[coder decodeInt32ForCKey:"fc"]];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder {
    [coder encodeInt32:_viewCount forCKey:"vc"];
    if (_forwardCount != 0)
        [coder encodeInt32:_forwardCount forCKey:"fc"];
}

@end


@implementation TGMessageEditDateContentProperty

- (instancetype)initWithEditDate:(NSTimeInterval)editDate {
    if ((self = [super init]) != nil) {
        _editDate = editDate;
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder {
    return [self initWithEditDate:[coder decodeDoubleForCKey:"ed"]];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder {
    [coder encodeDouble:_editDate forCKey:"ed"];
}

@end

@implementation TGMessageGroupedIdContentProperty

- (instancetype)initWithGroupedId:(int64_t)groupedId {
    if ((self = [super init]) != nil) {
        _groupedId = groupedId;
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder {
    return [self initWithGroupedId:[coder decodeInt64ForCKey:"gi"]];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder {
    [coder encodeInt64:_groupedId forCKey:"gi"];
}

@end

@implementation TGMessageReactionDigestContentProperty

- (instancetype)initWithSummaryText:(NSString *)summaryText selectedReaction:(NSString *)selectedReaction {
    self = [super init];
    if (self != nil) {
        _chosenReaction = [selectedReaction copy];
        _summary = [summaryText copy];
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder {
    return [self initWithSummaryText:[coder decodeStringForCKey:"rs"] selectedReaction:[coder decodeStringForCKey:"rc"]];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder {
    NSString *summaryValue = _summary ?: @"";
    NSString *reactionValue = _chosenReaction ?: @"";
    [coder encodeString:summaryValue forCKey:"rs"];
    [coder encodeString:reactionValue forCKey:"rc"];
}

@end

@implementation TGMessageForumTopicContentProperty

- (instancetype)initWithTopicId:(int32_t)topicId {
    if ((self = [super init]) != nil) {
        _topicId = topicId;
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder {
    int32_t topic = [coder decodeInt32ForCKey:"ft"];
    return [self initWithTopicId:topic];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder {
    [coder encodeInt32:_topicId forCKey:"ft"];
}

@end

@implementation TGMessageEffectContentProperty

- (instancetype)initWithEffectId:(int64_t)effectId {
    if ((self = [super init]) != nil) {
        _effectId = effectId;
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder {
    return [self initWithEffectId:[coder decodeInt64ForCKey:"fx"]];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder {
    [coder encodeInt64:_effectId forCKey:"fx"];
}

@end

NSString *const TGMessageFactCheckContentPropertyKey = @"onegramFactCheck";

@implementation TGMessageFactCheckContentProperty

- (instancetype)initWithCountry:(NSString *)country text:(NSString *)text {
    if ((self = [super init]) != nil) {
        _country = country ?: @"";
        _text = text ?: @"";
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder {
    return [self initWithCountry:[coder decodeStringForCKey:"fcc"] text:[coder decodeStringForCKey:"fct"]];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder {
    [coder encodeString:_country forCKey:"fcc"];
    [coder encodeString:_text forCKey:"fct"];
}

@end

NSString *const TGMessageMediaSpoilerContentPropertyKey = @"onegramMediaSpoiler";

@implementation TGMessageMediaSpoilerContentProperty

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)__unused coder {
    return [self init];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder {
    [coder encodeInt32:1 forCKey:"msp"];
}

@end

@implementation TGMessageStoryReplyContentProperty

- (instancetype)initWithPeerId:(int64_t)peerId storyId:(int32_t)storyId {
    if ((self = [super init]) != nil) {
        _peerId = peerId;
        _storyId = storyId;
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder {
    int64_t peer = [coder decodeInt64ForCKey:"srp"];
    int32_t story = [coder decodeInt32ForCKey:"srs"];
    return [self initWithPeerId:peer storyId:story];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder {
    [coder encodeInt64:_peerId forCKey:"srp"];
    [coder encodeInt32:_storyId forCKey:"srs"];
}

@end

@implementation TGMessageSavedPeerContentProperty

- (instancetype)initWithPeerId:(int64_t)peerId {
    if ((self = [super init]) != nil) {
        _peerId = peerId;
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder {
    int64_t peer = [coder decodeInt64ForCKey:"sp"];
    return [self initWithPeerId:peer];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder {
    [coder encodeInt64:_peerId forCKey:"sp"];
}

@end


@implementation TGMessageDiscussionContentProperty

- (instancetype)initWithComments:(bool)comments
                         replies:(int32_t)replies
                       channelId:(int64_t)channelId
                           maxId:(int32_t)maxId
                       readMaxId:(int32_t)readMaxId
                  recentRepliers:(NSArray *)recentRepliers
{
    if ((self = [super init]) != nil)
    {
        _comments = comments;
        _replies = replies;
        _channelId = channelId;
        _maxId = maxId;
        _readMaxId = readMaxId;
        _recentRepliers = [recentRepliers copy] ?: @[];
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder
{
    NSData *repliersData = [coder decodeDataCorCKey:"rr"];
    NSMutableArray *recentRepliers = [[NSMutableArray alloc] init];
    NSUInteger count = repliersData.length / sizeof(int64_t);
    int64_t const *peerIds = (int64_t const *)repliersData.bytes;
    for (NSUInteger i = 0; i < count; i++)
        [recentRepliers addObject:@(peerIds[i])];

    return [self initWithComments:[coder decodeInt32ForCKey:"dc"] != 0
                          replies:[coder decodeInt32ForCKey:"dr"]
                        channelId:[coder decodeInt64ForCKey:"di"]
                            maxId:[coder decodeInt32ForCKey:"dm"]
                        readMaxId:[coder decodeInt32ForCKey:"dd"]
                   recentRepliers:recentRepliers];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder
{
    [coder encodeInt32:_comments ? 1 : 0 forCKey:"dc"];
    [coder encodeInt32:_replies forCKey:"dr"];
    [coder encodeInt64:_channelId forCKey:"di"];
    [coder encodeInt32:_maxId forCKey:"dm"];
    [coder encodeInt32:_readMaxId forCKey:"dd"];
    NSMutableData *repliersData = [[NSMutableData alloc] initWithCapacity:_recentRepliers.count * sizeof(int64_t)];
    for (NSNumber *peerId in _recentRepliers)
    {
        int64_t value = [peerId longLongValue];
        [repliersData appendBytes:&value length:sizeof(value)];
    }
    [coder encodeData:repliersData forCKey:"rr"];
}

@end
