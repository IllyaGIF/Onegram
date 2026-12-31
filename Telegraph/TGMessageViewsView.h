#import <UIKit/UIKit.h>
#import "TGModernView.h"

#import "TGMessageViewsViewModel.h"

#import "TGPresentation.h"

@interface TGMessageViewsView : UIView <TGModernView>

@property (nonatomic) int32_t count;
@property (nonatomic) int32_t forwardCount;
@property (nonatomic, strong) TGPresentation *presentation;

- (void)setType:(TGMessageViewsViewType)type;

+ (NSString *)stringForCount:(int32_t)count;
+ (CGSize)sizeForCount:(int32_t)count forwardCount:(int32_t)forwardCount type:(TGMessageViewsViewType)type presentation:(TGPresentation *)presentation;
+ (CGFloat)baselineOffsetForType:(TGMessageViewsViewType)type presentation:(TGPresentation *)presentation;
+ (void)drawInContext:(CGContextRef)context frame:(CGRect)frame type:(TGMessageViewsViewType)type count:(int32_t)count forwardCount:(int32_t)forwardCount presentation:(TGPresentation *)presentation;
+ (void)recordDrawing:(TGModernDrawingRecording *)recording frame:(CGRect)frame type:(TGMessageViewsViewType)type count:(int32_t)count forwardCount:(int32_t)forwardCount presentation:(TGPresentation *)presentation;

@end
