#import <UIKit/UIKit.h>

typedef enum {
    TGFaceScanFrameStateViewFinder,
    TGFaceScanFrameStateSegments,
    TGFaceScanFrameStateSuccess
} TGFaceScanFrameState;

@interface TGFaceScanFrameView : UIView

- (void)setState:(TGFaceScanFrameState)state completedSegments:(NSSet *)completedSegments;

@end
