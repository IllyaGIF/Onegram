/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import <UIKit/UIKit.h>

@class TGStaticBackdropAreaData;
@class TGPresentation;

CGSize TGMessageImageTimestampTextSize(NSString *text);

@interface TGMessageImageViewTimestampView : UIView

+ (void)prepareTimestampString:(NSString *)timestampString signatureString:(NSString *)signatureString displayCheckmarks:(bool)displayCheckmarks checkmarkValue:(int)checkmarkValue displayViews:(bool)displayViews viewsValue:(int)viewsValue isBroadcast:(bool)isBroadcast serviceStyle:(bool)serviceStyle transparent:(bool)transparent timestampColor:(UIColor *)timestampColor timestampTextColor:(UIColor *)timestampTextColor maxWidth:(CGFloat)maxWidth presentation:(TGPresentation *)presentation;
- (instancetype)initWithFrame:(CGRect)frame;

- (void)setPresentation:(TGPresentation *)presentation;
- (void)setBackdropArea:(TGStaticBackdropAreaData *)backdropArea transitionDuration:(NSTimeInterval)transitionDuration;
- (void)setServiceStyle:(bool)serviceStyle;
- (void)setTimestampColor:(UIColor *)timestampColor;
- (void)setTimestampTextColor:(UIColor *)timestampTextColor;
- (void)setTimestampString:(NSString *)timestampString signatureString:(NSString *)signatureString displayCheckmarks:(bool)displayCheckmarks checkmarkValue:(int)checkmarkValue displayViews:(bool)displayViews viewsValue:(int)viewsValue animated:(bool)animated;
- (void)setDisplayProgress:(bool)displayProgress;
- (void)setIsBroadcast:(bool)setIsBroadcast;
- (void)setTransparent:(bool)transparent;
- (CGSize)sizeForMaxWidth:(CGFloat)maxWidth;
- (void)updateProgressPosition;

@end
