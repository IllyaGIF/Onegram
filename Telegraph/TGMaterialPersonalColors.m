#import "TGMaterialPersonalColors.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGImageUtils.h"

#import "TGInterfaceAssets.h"
#import "TGMaterialColors.h"
#import "TGMaterialImageSource.h"
#import "TGOnegramChatThemes.h"
#import "TGPresentation.h"
#import "TGPresentationPallete.h"

static const CGFloat TGMaterialPersonalSampleSide = 112.0f;
static const NSUInteger TGMaterialPersonalSeedLimit = 200;
static const NSUInteger TGMaterialPersonalPresentationLimit = 4;

@implementation TGMaterialPersonalColors

+ (NSCache *)seedCache
{
    static NSCache *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSCache alloc] init];
        cache.countLimit = TGMaterialPersonalSeedLimit;
    });
    return cache;
}

+ (NSCache *)presentationCache
{
    static NSCache *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSCache alloc] init];
        cache.countLimit = TGMaterialPersonalPresentationLimit;
    });
    return cache;
}

+ (UIColor *)defaultSeedColorForPeerId:(int64_t)peerId
{
    static const uint32_t colors[] = {0xff516a, 0xffa85c, 0x665fff, 0x54cb68, 0x28c9b7, 0x2a9ef1, 0xd669ed};
    static const int count = sizeof(colors) / sizeof(colors[0]);
    int index = peerId < 0 ? [[TGInterfaceAssets instance] groupColorIndex:peerId] : [[TGInterfaceAssets instance] userColorIndex:peerId];
    return UIColorRGB(colors[MAX(0, MIN(count - 1, index))]);
}

+ (UIColor *)storedSeedColorForPeerId:(int64_t)peerId avatarUrl:(NSString *)avatarUrl
{
    UIColor *chosenColor = [TGOnegramChatThemes accentColorForPeerId:peerId];
    if (chosenColor != nil)
        return chosenColor;
    return avatarUrl.length != 0 ? [[self seedCache] objectForKey:avatarUrl] : nil;
}

+ (void)loadSeedColorForAvatarUrl:(NSString *)avatarUrl completion:(void (^)(UIColor *))completion
{
    if (avatarUrl.length == 0)
        return;
    [[TGMaterialImageSource sharedSource] materialImageForUri:avatarUrl size:CGSizeMake(TGMaterialPersonalSampleSide, TGMaterialPersonalSampleSide) completion:^(UIImage *image)
    {
        if (image == nil)
            return;
        [TGMaterialColors loadSeedsForImage:image completion:^(NSArray *seeds)
        {
            UIColor *seedColor = seeds.count != 0 ? seeds[0] : nil;
            if (seedColor == nil)
                return;
            [[self seedCache] setObject:seedColor forKey:avatarUrl];
            completion(seedColor);
        }];
    }];
}

+ (TGPresentation *)presentationForSeedColor:(UIColor *)seedColor basePresentation:(TGPresentation *)basePresentation
{
    TGPresentationPallete *pallete = [TGMaterialColors personalPalleteWithSeedColor:seedColor basePallete:basePresentation.pallete];
    if (pallete == basePresentation.pallete)
        return basePresentation;
    NSString *key = [[NSString alloc] initWithFormat:@"%p:%d", pallete, basePresentation.currentId];
    TGPresentation *presentation = [[self presentationCache] objectForKey:key];
    if (presentation == nil)
    {
        presentation = [TGPresentation presentationWithPallete:pallete];
        [[self presentationCache] setObject:presentation forKey:key];
    }
    return presentation;
}

@end
