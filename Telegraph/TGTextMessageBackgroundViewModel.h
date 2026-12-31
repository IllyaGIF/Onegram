/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import "TGModernImageViewModel.h"

typedef enum {
    TGTextMessageBackgroundIncoming = 0,
    TGTextMessageBackgroundOutgoing = 1
} TGTextMessageBackgroundType;

@class TGModernViewContext;

@interface TGTextMessageBackgroundViewModel : TGModernImageViewModel
{
    @public
    bool _partialMode;
}

@property (nonatomic) bool voiceMessage;
@property (nonatomic) bool drawsBubble;
@property (nonatomic) bool outlined;

+ (bool)usesTallCornersForHeight:(CGFloat)height;

- (instancetype)initWithType:(TGTextMessageBackgroundType)type context:(TGModernViewContext *)context;
- (void)setPartialMode:(bool)partialMode;
- (void)setMergedTop:(bool)mergedTop;

- (void)setHighlightedIfBound;
- (void)clearHighlight;
- (void)setPluginBubbleStyle:(NSDictionary *)style;

@end
