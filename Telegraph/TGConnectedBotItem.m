#import "TGConnectedBotItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGDateUtils.h"

#import "TGConnectedBot.h"
#import "TGAppSessionItemView.h"
#import "TGDatabase.h"

@implementation TGConnectedBotItem

- (instancetype)initWithConnectedBot:(TGConnectedBot *)connectedBot
{
    self = [super init];
    if (self != nil)
    {
        _connectedBot = connectedBot;
        self.deselectAutomatically = true;
    }
    return self;
}

- (TGUser *)user
{
    return [TGDatabaseInstance() loadUser:_connectedBot.botId];
}

- (NSString *)subtitle
{
    NSMutableArray *parts = [[NSMutableArray alloc] init];
    if (_connectedBot.device.length != 0)
        [parts addObject:_connectedBot.device];
    if (_connectedBot.location.length != 0)
        [parts addObject:_connectedBot.location];
    return parts.count == 0 ? TGLocalized(@"RecentSession.ConnectedBot.Subtitle") : [parts componentsJoinedByString:@" • "];
}

- (NSString *)connectionText
{
    if (_connectedBot.date == 0)
        return @"";
    return [[NSString alloc] initWithFormat:TGLocalized(@"RecentSessions.ConnectedBot.ConnectedTime"), [TGDateUtils stringForMessageListDate:_connectedBot.date]];
}

- (Class)itemViewClass
{
    return [TGAppSessionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, 75.0f);
}

- (void)bindView:(TGAppSessionItemView *)view
{
    [super bindView:view];
    [view setBot:[self user] info:[self subtitle] subtitle:[self connectionText] status:nil];
    view.removeRequested = nil;
    view.enableEditing = false;
}

- (void)itemSelected:(id)__unused actionTarget
{
    if (_pressed != nil)
        _pressed();
}

@end
