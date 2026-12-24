#import "TGRemoteImageView.h"

@interface TGLetteredAvatarView : TGRemoteImageView

+ (void)prewarmImage:(UIImage *)image cornerRadius:(CGFloat)cornerRadius boundsSize:(CGSize)boundsSize;
+ (void)setCornerRoundness:(CGFloat)roundness;
+ (CGFloat)cornerRoundness;
+ (NSString *)userPlaceholderUriWithSize:(CGSize)size uid:(int64_t)uid;
+ (NSString *)groupPlaceholderUriWithSize:(CGSize)size conversationId:(int64_t)conversationId;
+ (void)prepareLettersForFirstName:(NSString *)firstName lastName:(NSString *)lastName fontSize:(CGFloat)fontSize height:(CGFloat)height;
+ (void)prepareLettersForTitle:(NSString *)title fontSize:(CGFloat)fontSize height:(CGFloat)height;

- (void)setSingleFontSize:(CGFloat)singleFontSize doubleFontSize:(CGFloat)doubleFontSize useBoldFont:(bool)useBoldFont;

- (void)setFirstName:(NSString *)firstName lastName:(NSString *)lastName;
- (void)setTitle:(NSString *)title;

- (void)setTitleNeedsDisplay;

- (void)loadUserPlaceholderWithSize:(CGSize)size uid:(int64_t)uid firstName:(NSString *)firstName lastName:(NSString *)lastName placeholder:(UIImage *)placeholder;
- (void)loadGroupPlaceholderWithSize:(CGSize)size conversationId:(int64_t)conversationId title:(NSString *)title placeholder:(UIImage *)placeholder;
- (void)loadSavedMessagesWithSize:(CGSize)size placeholder:(UIImage *)placeholder;

@end
