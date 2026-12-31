#import "TGSuggestedPhoto.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGImageView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGCustomAlertView.h"
#import "TGDatabase.h"
#import "TGProfileSignals.h"
#import "TGSharedMediaUtils.h"
#import "TGSharedPhotoSignals.h"

static const CGFloat TGSuggestedPhotoPreviewSide = 240.0f;

@implementation TGSuggestedPhoto

+ (TGImageMediaAttachment *)photoInMessage:(TGMessage *)message
{
    id photo = message.actionInfo.actionData[@"photo"];
    return [photo isKindOfClass:[TGImageMediaAttachment class]] ? photo : nil;
}

+ (NSString *)textForMessage:(TGMessage *)message
{
    NSString *peerName = [TGDatabaseInstance() loadUser:message.cid].displayFirstName ?: @"";
    NSString *format = TGLocalized(message.outgoing ? @"Conversation.SuggestedPhotoTextYou" : @"Conversation.SuggestedPhotoText");
    return [[NSString alloc] initWithFormat:[format stringByReplacingOccurrencesOfString:@"**" withString:@""], peerName];
}

+ (SSignal *)squareImageForPhoto:(TGImageMediaAttachment *)photo side:(CGFloat)side
{
    return [TGSharedPhotoSignals squarePhotoThumbnail:photo ofSize:CGSizeMake(side, side) threadPool:[TGSharedMediaUtils sharedMediaImageProcessingThreadPool] memoryCache:[TGSharedMediaUtils sharedMediaMemoryImageCache] pixelProcessingBlock:nil downloadLargeImage:true placeholder:nil];
}

+ (SSignal *)roundImageForPhoto:(TGImageMediaAttachment *)photo side:(CGFloat)side
{
    return [[self squareImageForPhoto:photo side:side] map:^id(id image)
    {
        return [image isKindOfClass:[UIImage class]] ? [self roundImage:image side:side] : image;
    }];
}

+ (UIImage *)roundImage:(UIImage *)image side:(CGFloat)side
{
    CGRect bounds = CGRectMake(0.0f, 0.0f, side, side);
    UIGraphicsBeginImageContextWithOptions(bounds.size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextAddEllipseInRect(context, bounds);
    CGContextClip(context);
    [image drawInRect:bounds];
    UIImage *result = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return result;
}

+ (void)presentPhotoInMessage:(TGMessage *)message
{
    TGImageMediaAttachment *photo = [self photoInMessage:message];
    if (photo == nil)
        return;
    TGImageView *previewView = [[TGImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGSuggestedPhotoPreviewSide, TGSuggestedPhotoPreviewSide)];
    previewView.contentMode = UIViewContentModeScaleAspectFill;
    previewView.clipsToBounds = true;
    [previewView setSignal:[self squareImageForPhoto:photo side:TGSuggestedPhotoPreviewSide]];
    
    bool canAccept = !message.outgoing;
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"Conversation.SuggestedPhotoTitle") customView:previewView cancelButtonTitle:TGLocalized(canAccept ? @"Common.Cancel" : @"Common.OK") okButtonTitle:canAccept ? TGLocalized(@"UserInfo.SetCustomPhoto.AlertSet") : nil completionBlock:^(bool okButtonPressed)
    {
        if (okButtonPressed && canAccept)
            [self acceptPhoto:photo];
    } disableKeyboardWorkaround:true];
}

+ (void)acceptPhoto:(TGImageMediaAttachment *)photo
{
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow show:true];
    [[[TGProfileSignals acceptSuggestedPhoto:photo] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
    {
        [progressWindow dismiss:true];
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:^
    {
        [progressWindow dismiss:true];
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Conversation.SuggestedPhotoSuccess") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    }];
}

@end
