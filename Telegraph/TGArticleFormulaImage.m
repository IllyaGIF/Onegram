#import "TGArticleFormulaImage.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGRichMessageMath.h"

static const CGFloat TGArticleFormulaMinimumFontSize = 8.0f;

@implementation TGArticleFormulaImage

- (instancetype)initWithSource:(NSString *)source fontSize:(CGFloat)fontSize maximumWidth:(CGFloat)maximumWidth display:(bool)display color:(UIColor *)color
{
    self = [super init];
    if (self != nil)
    {
        TGRichMessageMathLayout *layout = [TGRichMessageMathLayout layoutWithSource:source fontSize:fontSize display:display];
        if (layout.width > maximumWidth && maximumWidth > 0.0f)
            layout = [TGRichMessageMathLayout layoutWithSource:source fontSize:MAX(TGArticleFormulaMinimumFontSize, CGFloor(fontSize * maximumWidth / layout.width)) display:display];
        CGSize size = CGSizeMake(MAX(1.0f, layout.width + 2.0f), MAX(1.0f, layout.ascent + layout.descent));
        _descent = layout.descent;
        UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
        [layout drawInContext:UIGraphicsGetCurrentContext() baselineOrigin:CGPointMake(1.0f, layout.ascent) color:color];
        _image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    }
    return self;
}

@end
