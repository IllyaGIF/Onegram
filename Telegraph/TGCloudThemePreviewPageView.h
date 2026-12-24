#import <UIKit/UIKit.h>

@class TGPresentationPallete;

typedef enum {
    TGCloudThemePreviewPageChatList = 0,
    TGCloudThemePreviewPageChat = 1
} TGCloudThemePreviewPage;

@interface TGCloudThemePreviewPageView : UIView

@property (nonatomic, strong, readonly) TGPresentationPallete *pallete;
@property (nonatomic, strong, readonly) UIImage *wallpaperImage;

- (instancetype)initWithPage:(TGCloudThemePreviewPage)page pallete:(TGPresentationPallete *)pallete wallpaperImage:(UIImage *)wallpaperImage;

@end
