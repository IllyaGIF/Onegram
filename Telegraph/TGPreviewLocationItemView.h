#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetItemView.h"

@class TGLocationMediaAttachment;
@class TGBotContextExternalResult;

@interface TGPreviewLocationItemView : TGMenuSheetItemView

- (instancetype)initWithLocationAttachment:(TGLocationMediaAttachment *)attachment peerId:(int64_t)peerId;

@end
