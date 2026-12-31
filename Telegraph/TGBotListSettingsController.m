#import "TGBotListSettingsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGBotSettingsController.h"
#import "TGDatabase.h"
#import "TGMiniAppBiometry.h"
#import "TGTelegraph.h"

#import "TGGroupInfoUserCollectionItem.h"

static const CGFloat TGBotListTopInset = 32.0f;

@implementation TGBotListSettingsController

+ (NSArray *)configurableBots
{
    NSMutableArray *bots = [[NSMutableArray alloc] init];
    for (NSNumber *botId in [TGMiniAppBiometry botIdsForAccountId:TGTelegraphInstance.clientUserId])
    {
        TGUser *bot = [TGDatabaseInstance() loadUser:[botId longLongValue]];
        if (bot != nil)
            [bots addObject:bot];
    }
    return [bots sortedArrayUsingComparator:^NSComparisonResult(TGUser *first, TGUser *second)
    {
        NSComparisonResult result = [first.displayName ?: @"" compare:second.displayName ?: @""];
        return result != NSOrderedSame ? result : [@(first.uid) compare:@(second.uid)];
    }];
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.title = TGLocalized(@"Settings.BotListSettings");
        self.navigationItem.backBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Back") style:UIBarButtonItemStylePlain target:nil action:nil];

        NSMutableArray *items = [[NSMutableArray alloc] init];
        for (TGUser *bot in [TGBotListSettingsController configurableBots])
            [items addObject:[self itemForBot:bot]];
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
        UIEdgeInsets insets = section.insets;
        insets.top = TGBotListTopInset;
        section.insets = insets;
        [self.menuSections addSection:section];
    }
    return self;
}

- (TGGroupInfoUserCollectionItem *)itemForBot:(TGUser *)bot
{
    TGGroupInfoUserCollectionItem *item = [[TGGroupInfoUserCollectionItem alloc] init];
    item.user = bot;
    item.customStatus = bot.userName.length == 0 ? @"" : [@"@" stringByAppendingString:bot.userName];
    item.deselectAutomatically = true;
    __weak TGBotListSettingsController *weakSelf = self;
    item.pressed = ^
    {
        [weakSelf.navigationController pushViewController:[[TGBotSettingsController alloc] initWithBot:bot] animated:true];
    };
    return item;
}

@end
