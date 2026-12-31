#import "TGBotSettingsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGMiniAppBiometry.h"
#import "TGTelegraph.h"

#import "TGSwitchCollectionItem.h"

static const CGFloat TGBotSettingsTopInset = 32.0f;

@implementation TGBotSettingsController

- (instancetype)initWithBot:(TGUser *)bot
{
    self = [super init];
    if (self != nil)
    {
        self.title = bot.displayName;
        int64_t accountId = TGTelegraphInstance.clientUserId;
        TGMiniAppBiometry *biometry = [TGMiniAppBiometry existingStateForBotId:bot.uid accountId:accountId];
        TGSwitchCollectionItem *biometryItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"Settings.BotSettings.Biometry") isOn:biometry.accessGranted];
        biometryItem.toggled = ^(bool value, __unused TGSwitchCollectionItem *item)
        {
            [[TGMiniAppBiometry stateForBotId:bot.uid accountId:accountId] setAccessGranted:value];
        };
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:@[biometryItem]];
        UIEdgeInsets insets = section.insets;
        insets.top = TGBotSettingsTopInset;
        section.insets = insets;
        [self.menuSections addSection:section];
    }
    return self;
}

@end
