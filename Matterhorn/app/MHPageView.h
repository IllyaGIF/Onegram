#import <UIKit/UIKit.h>

@class MHPageView;

typedef enum {
    MHPageTouchStart,
    MHPageTouchMove,
    MHPageTouchEnd,
    MHPageTouchCancel
} MHPageTouchPhase;

typedef struct {
    unsigned identifier;
    CGPoint page;
    CGPoint screen;
    NSTimeInterval timestamp;
} MHPageTouch;

@protocol MHPageViewDelegate
- (void)pageView:(MHPageView*)pageView touches:(const MHPageTouch*)contacts count:(NSUInteger)count phase:(MHPageTouchPhase)phase;
- (void)pageView:(MHPageView*)pageView selectionKey:(NSString*)key;
@end

@interface MHPageView : UIView {
    id<MHPageViewDelegate> _delegate;
    NSMutableDictionary* _touchIdentifiers;
    unsigned _nextTouchIdentifier;
    CGPoint _lastTouchPoint;
    NSString* _offeredText;
}

@property (nonatomic, assign) id<MHPageViewDelegate> delegate;

- (void)offerCopyingText:(NSString*)text;
- (UIView*)screenView;

@end
