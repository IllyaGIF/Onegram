#import <UIKit/UIKit.h>

#if __has_include(<CoreText/CoreText.h>)
#import <CoreText/CoreText.h>
#else
#import "OGPlatformText.h"
#endif

@class TGMessage;

NSArray *TGCustomEmojiEntities(NSArray *entities);
NSArray *TGCustomEmojiCaptionEntities(TGMessage *message, NSString *caption);
NSArray *TGCustomEmojiAdditionalAttributes(NSString *text, NSArray *entities, CTFontRef font, NSMutableSet *imageKeys);
