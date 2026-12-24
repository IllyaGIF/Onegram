#import "TGColor.h"

#import <pthread.h>

typedef enum {
    TGColorThemeSlotAccent = 0,
    TGColorThemeSlotDestructive,
    TGColorThemeSlotSelection,
    TGColorThemeSlotSeparator,
    TGColorThemeSlotCount
} TGColorThemeSlot;

static pthread_mutex_t TGColorThemeLock = PTHREAD_MUTEX_INITIALIZER;
static UIColor *TGColorThemeColors[TGColorThemeSlotCount];

void TGColorSetTheme(UIColor *accent, UIColor *destructive, UIColor *selection, UIColor *separator)
{
    pthread_mutex_lock(&TGColorThemeLock);
    TGColorThemeColors[TGColorThemeSlotAccent] = accent;
    TGColorThemeColors[TGColorThemeSlotDestructive] = destructive;
    TGColorThemeColors[TGColorThemeSlotSelection] = selection;
    TGColorThemeColors[TGColorThemeSlotSeparator] = separator;
    pthread_mutex_unlock(&TGColorThemeLock);
}

static UIColor *TGColorThemeValue(TGColorThemeSlot slot)
{
    pthread_mutex_lock(&TGColorThemeLock);
    UIColor *value = TGColorThemeColors[slot];
    pthread_mutex_unlock(&TGColorThemeLock);
    return value;
}

UIColor *TGColorWithHex(int hex)
{
    return [[UIColor alloc] initWithRed:(((hex >> 16) & 0xff) / 255.0f) green:(((hex >> 8) & 0xff) / 255.0f) blue:(((hex) & 0xff) / 255.0f) alpha:1.0f];
}

UIColor *TGColorWithHexAndAlpha(int hex, CGFloat alpha)
{
    return [[UIColor alloc] initWithRed:(((hex >> 16) & 0xff) / 255.0f) green:(((hex >> 8) & 0xff) / 255.0f) blue:(((hex) & 0xff) / 255.0f) alpha:alpha];
}

UIColor *TGAccentColor()
{
    UIColor *themed = TGColorThemeValue(TGColorThemeSlotAccent);
    if (themed != nil)
        return themed;
    static UIColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        color = TGColorWithHex(0x007ee5);
    });
    return color;
}

UIColor *TGDestructiveAccentColor()
{
    UIColor *themed = TGColorThemeValue(TGColorThemeSlotDestructive);
    if (themed != nil)
        return themed;
    static UIColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        color = TGColorWithHex(0xff3b30);
    });
    return color;
}

UIColor *TGSelectionColor()
{
    UIColor *themed = TGColorThemeValue(TGColorThemeSlotSelection);
    if (themed != nil)
        return themed;
    static UIColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad)
            color = TGColorWithHex(0xe4e4e4);
        else
            color = TGColorWithHex(0xd9d9d9);
    });
    return color;
}

UIColor *TGSeparatorColor()
{
    UIColor *themed = TGColorThemeValue(TGColorThemeSlotSeparator);
    if (themed != nil)
        return themed;
    static UIColor *color = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        color = TGColorWithHex(0xc8c7cc);
    });
    return color;
}
