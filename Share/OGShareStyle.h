#import <UIKit/UIKit.h>

@class OGExtensionPeer;

extern const CGFloat OGShareAvatarDiameter;

extern UIColor *OGShareColor(uint32_t rgb);
extern UIColor *OGShareAccentColor(void);
extern UIColor *OGShareSecondaryTextColor(void);
extern UIColor *OGShareFieldColor(void);
extern UIFont *OGShareMediumFont(CGFloat size);
extern UIImage *OGShareRoundedImage(CGFloat diameter, UIColor *color);
extern UIImage *OGShareSelectionImage(void);
extern UIImage *OGShareCheckImage(void);
extern UIImage *OGShareAvatarImage(OGExtensionPeer *peer);
