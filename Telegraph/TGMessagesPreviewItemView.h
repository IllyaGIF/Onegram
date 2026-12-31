#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetItemView.h"

@class TGMessagesPreviewView;

@interface TGMessagesPreviewItemView : TGMenuSheetItemView

@property (nonatomic, strong, readonly) TGMessagesPreviewView *previewView;

- (instancetype)initWithPreviewView:(TGMessagesPreviewView *)previewView buttonCount:(NSUInteger)buttonCount;

- (void)setTitle:(NSString *)title subtitle:(NSString *)subtitle;

@end
