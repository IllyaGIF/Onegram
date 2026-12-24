#import "TGModernDateViewModel.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#if __has_include(<CoreText/CoreText.h>)
#import <CoreText/CoreText.h>
#else
#import "OGPlatformText.h"
#endif
#import "TGPresentation.h"
#import "TGMessageViewModel.h"
#import "../OnegramUI/Core/OGConversationAppearance.h"

@interface TGModernDateViewModel ()
{
}

@end

@implementation TGModernDateViewModel

static CTFontRef TGModernDateViewModelCreateFont(UIFont *font)
{
    if (iosMajorVersion() >= 7)
        return OGCompatCreateCTFont(font);
    return CTFontCreateWithName((__bridge CFStringRef)font.fontName, font.pointSize, nil);
}

+ (CTFontRef)dateFont
{
    if ([TGPresentation brandedIOS6Style])
    {
        static CTFontRef brandedDateFont = NULL;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^
        {
            brandedDateFont = TGModernDateViewModelCreateFont([TGPresentation brandedIOS6ConversationAppearance].timeFont);
        });
        return brandedDateFont;
    }

    if ([TGPresentation classicTelegramStyle])
    {
        static CTFontRef telegramDateFont = NULL;
        static dispatch_once_t telegramOnceToken;
        dispatch_once(&telegramOnceToken, ^
        {
            telegramDateFont = TGModernDateViewModelCreateFont([UIFont systemFontOfSize:11.0f]);
        });
        return telegramDateFont;
    }

    return [self dateFontWithBaseSize:12.0f];
}

+ (CTFontRef)telegramDaytimeFont
{
    static CTFontRef daytimeFont = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        daytimeFont = TGModernDateViewModelCreateFont([UIFont systemFontOfSize:9.0f]);
    });
    return daytimeFont;
}

- (NSAttributedString *)attributedStringWithText:(NSString *)text font:(CTFontRef)font
{
    NSAttributedString *string = [super attributedStringWithText:text font:font];
    if (![TGPresentation classicTelegramStyle] || !([text hasSuffix:@" AM"] || [text hasSuffix:@" PM"]))
        return string;
    
    NSMutableAttributedString *telegramString = [[NSMutableAttributedString alloc] initWithAttributedString:string];
    [telegramString addAttribute:(__bridge NSString *)kCTFontAttributeName value:(__bridge id)[TGModernDateViewModel telegramDaytimeFont] range:NSMakeRange(text.length - 2, 2)];
    return telegramString;
}

+ (CTFontRef)inlineDateFont
{
    return ([TGPresentation brandedIOS6Style] || [TGPresentation classicTelegramStyle]) ? [self dateFont] : [self dateFontWithBaseSize:11.0f];
}

+ (CTFontRef)dateFontWithBaseSize:(CGFloat)baseSize
{
    static NSMutableDictionary *fontsBySize = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        fontsBySize = [[NSMutableDictionary alloc] init];
    });

    CGFloat size = CGFloor(TGMessageFontPointSize(baseSize));
    NSNumber *key = @(size);
    @synchronized (fontsBySize)
    {
        id font = fontsBySize[key];
        if (font == nil)
        {
            CTFontRef createdFont = TGModernDateViewModelCreateFont(TGSystemFontOfSize(size));
            if (createdFont == NULL)
                return NULL;
            font = (__bridge_transfer id)createdFont;
            fontsBySize[key] = font;
        }
        return (__bridge CTFontRef)font;
    }
}

- (instancetype)initWithText:(NSString *)text textColor:(UIColor *)textColor daytimeVariant:(int)__unused daytimeVariant
{
    self = [super initWithText:text textColor:textColor font:[TGModernDateViewModel dateFont] maxWidth:CGFLOAT_MAX];
    if (self != nil)
    {
        self.hasNoView = true;
    }
    return self;
}

- (void)setText:(NSString *)text daytimeVariant:(int)__unused daytimeVariant
{
    [self setText:text maxWidth:CGFLOAT_MAX];
}

@end
