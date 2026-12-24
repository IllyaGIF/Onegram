#import "TGMiniAppTheme.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGMiniAppLaunch.h"
#import "TGPresentation.h"

@implementation TGMiniAppTheme

- (instancetype)initWithPresentation:(TGPresentation *)presentation
{
    self = [super init];
    if (self != nil)
    {
        TGPresentationPallete *palette = presentation.pallete;
        UIColor *sectionBackgroundColor = palette.isDark ? palette.barBackgroundColor : palette.backgroundColor;
        UIColor *secondaryBackgroundColor = palette.isDark ? palette.backgroundColor : palette.collectionMenuBackgroundColor;
        NSDictionary *colors = @{
            @"bg_color": palette.backgroundColor,
            @"secondary_bg_color": secondaryBackgroundColor,
            @"text_color": palette.textColor,
            @"hint_color": palette.secondaryTextColor,
            @"link_color": palette.accentColor,
            @"button_color": palette.accentColor,
            @"button_text_color": palette.chatInputSendButtonIconColor,
            @"header_bg_color": palette.barBackgroundColor,
            @"bottom_bar_bg_color": palette.barBackgroundColor,
            @"accent_text_color": palette.accentColor,
            @"section_bg_color": sectionBackgroundColor,
            @"section_header_text_color": palette.collectionMenuCommentColor,
            @"section_separator_color": palette.collectionMenuSeparatorColor,
            @"subtitle_text_color": palette.secondaryTextColor,
            @"destructive_text_color": palette.destructiveColor
        };
        NSMutableDictionary *serverColors = [[NSMutableDictionary alloc] init];
        NSMutableDictionary *pageColors = [[NSMutableDictionary alloc] init];
        for (NSString *key in colors)
        {
            uint32_t rgb = TGColorHexCode(colors[key]);
            serverColors[key] = @(rgb);
            pageColors[key] = [NSString stringWithFormat:@"#%06x", (unsigned int)rgb];
        }
        NSData *serverData = [NSJSONSerialization dataWithJSONObject:serverColors options:0 error:NULL];
        _serverJSON = [[NSString alloc] initWithData:serverData encoding:NSUTF8StringEncoding];
        _pageTheme = @{
            @"params": pageColors,
            @"backgroundColor": palette.navigationPanelBackgroundColor,
            @"titleColor": palette.navigationTitleColor,
            @"isDark": @(palette.isDark),
            @"backTitle": TGLocalized(@"Common.Back"),
            @"closeTitle": TGLocalized(@"Common.Close"),
            @"cancelTitle": TGLocalized(@"Common.Cancel"),
            @"pasteTitle": TGLocalized(@"WebApp.Paste"),
            @"pasteText": TGLocalized(@"WebApp.PasteConfirmation"),
            @"menuTitle": TGLocalized(@"WebApp.Menu")
        };
    }
    return self;
}

- (NSString *)retentionKeyForLaunch:(TGMiniAppLaunch *)launch accountId:(int64_t)accountId
{
    if (!launch.reusable)
        return nil;
    return [NSString stringWithFormat:@"%@\n%@\n%@", [TGMiniAppTheme storageKeyForLaunch:launch accountId:accountId], launch.url ?: @"", _serverJSON];
}

+ (NSString *)storageKeyForLaunch:(TGMiniAppLaunch *)launch accountId:(int64_t)accountId
{
    return [NSString stringWithFormat:@"%lld/%lld", (long long)accountId, (long long)launch.bot.uid];
}

@end
