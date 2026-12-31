#import <UIKit/UIKit.h>

#import "../OnegramPlatform/OGPlatformText.h"

#ifdef __cplusplus
extern "C" {
#endif

void TGEmojiTextInstall(void);
bool TGEmojiTextNeedsReplacement(NSString *text);
NSAttributedString *TGEmojiTextCoreTextString(NSAttributedString *string);
void TGEmojiTextDrawLine(CTLineRef line, CGContextRef context);
bool TGEmojiTextDrawAttributedString(NSAttributedString *string, CGRect rect);

#ifdef __cplusplus
}
#endif
