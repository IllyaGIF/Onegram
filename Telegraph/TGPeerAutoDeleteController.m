#import "TGPeerAutoDeleteController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGDatabase.h"
#import "TGPeerSettingsSignals.h"
#import "TGConversationExtendedSettings.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGCheckCollectionItem.h"

#import "TGCustomAlertView.h"

static const int32_t TGAutoDeleteDay = 60 * 60 * 24;

static NSArray *TGPeerAutoDeleteValues(void) {
    return @[@0, @(TGAutoDeleteDay), @(TGAutoDeleteDay * 2), @(TGAutoDeleteDay * 7), @(TGAutoDeleteDay * 14), @(TGAutoDeleteDay * 31), @(TGAutoDeleteDay * 31 * 3), @(TGAutoDeleteDay * 31 * 6), @(TGAutoDeleteDay * 365)];
}

@interface TGPeerAutoDeleteController () {
    TGConversation *_conversation;
    int64_t _peerId;
    int64_t _accessHash;
    bool _isBroadcast;
    int32_t _period;
    NSArray *_items;
    
    SMetaDisposable *_loadDisposable;
    SMetaDisposable *_actionDisposable;
}

@end

@implementation TGPeerAutoDeleteController

+ (NSString *)stringForPeriod:(int32_t)period {
    if (period <= 0)
        return TGLocalized(@"AutoDelete.Never");
    if (period % (TGAutoDeleteDay * 365) == 0)
        return [effectiveLocalization() getPluralized:@"AutoDelete.Years" count:period / (TGAutoDeleteDay * 365)];
    if (period % (TGAutoDeleteDay * 31) == 0)
        return [effectiveLocalization() getPluralized:@"AutoDelete.Months" count:period / (TGAutoDeleteDay * 31)];
    if (period % (TGAutoDeleteDay * 7) == 0)
        return [effectiveLocalization() getPluralized:@"AutoDelete.Weeks" count:period / (TGAutoDeleteDay * 7)];
    if (period % TGAutoDeleteDay == 0)
        return [effectiveLocalization() getPluralized:@"AutoDelete.Days" count:period / TGAutoDeleteDay];
    if (period % (60 * 60) == 0)
        return [effectiveLocalization() getPluralized:@"InviteLink.Hours" count:period / (60 * 60)];
    return [effectiveLocalization() getPluralized:@"InviteLink.Minutes" count:MAX(1, period / 60)];
}

- (instancetype)initWithConversation:(TGConversation *)conversation {
    self = [super init];
    if (self != nil) {
        _conversation = conversation;
        _peerId = conversation.conversationId;
        _accessHash = conversation.accessHash;
        _isBroadcast = TGPeerIdIsChannel(_peerId) && !conversation.isChannelGroup;
        
        self.title = TGLocalized(@"AutoDelete.Title");
        
        NSMutableArray *items = [[NSMutableArray alloc] init];
        for (NSNumber *value in TGPeerAutoDeleteValues()) {
            [items addObject:[[TGCheckCollectionItem alloc] initWithTitle:[TGPeerAutoDeleteController stringForPeriod:[value intValue]] action:@selector(periodPressed:)]];
        }
        _items = items;
        
        NSMutableArray *sectionItems = [[NSMutableArray alloc] init];
        [sectionItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"AutoDelete.Header")]];
        [sectionItems addObjectsFromArray:_items];
        [sectionItems addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(_isBroadcast ? @"AutoDelete.InfoChannel" : @"AutoDelete.InfoGroup")]];
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:sectionItems];
        section.insets = UIEdgeInsetsMake(32.0f, 0.0f, 32.0f, 0.0f);
        [self.menuSections addSection:section];
        
        _loadDisposable = [[SMetaDisposable alloc] init];
        _actionDisposable = [[SMetaDisposable alloc] init];
        __weak TGPeerAutoDeleteController *weakSelf = self;
        [_loadDisposable setDisposable:[[[TGDatabaseInstance() channelCachedData:_peerId] deliverOn:[SQueue mainQueue]] startWithNext:^(TGCachedConversationData *cachedData) {
            __strong TGPeerAutoDeleteController *strongSelf = weakSelf;
            if (strongSelf != nil) {
                strongSelf->_period = cachedData.extendedSettings.ttlPeriod;
                [strongSelf _updateChecks];
            }
        }]];
    }
    return self;
}

- (void)dealloc {
    [_loadDisposable dispose];
}

- (void)_updateChecks {
    NSArray *values = TGPeerAutoDeleteValues();
    for (NSUInteger i = 0; i < _items.count; i++) {
        ((TGCheckCollectionItem *)_items[i]).isChecked = [values[i] intValue] == _period;
    }
}

- (void)periodPressed:(TGCheckCollectionItem *)item {
    NSUInteger index = [_items indexOfObject:item];
    if (index == NSNotFound)
        return;
    int32_t period = [TGPeerAutoDeleteValues()[index] intValue];
    int32_t previousPeriod = _period;
    _period = period;
    [self _updateChecks];
    __weak TGPeerAutoDeleteController *weakSelf = self;
    [_actionDisposable setDisposable:[[[TGPeerSettingsSignals updateHistoryTtl:period peerId:_peerId accessHash:_accessHash] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error) {
        __strong TGPeerAutoDeleteController *strongSelf = weakSelf;
        if (strongSelf != nil) {
            strongSelf->_period = previousPeriod;
            [strongSelf _updateChecks];
        }
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil]];
}

@end
