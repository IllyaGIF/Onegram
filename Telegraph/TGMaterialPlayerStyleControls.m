#import "TGMaterialPlayerStyleControls.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../OnegramMaterial/Public/OGMaterial.h"
#import "TGMaterialPlayerGlyphs.h"
#import "TGMaterialPlayerIconButton.h"
#import "TGOnegramSettings.h"

NSString *const TGMaterialStylePaletteOuterRadius = @"outerRadius";
NSString *const TGMaterialStylePaletteInnerRadius = @"innerRadius";
NSString *const TGMaterialStylePalettePanelRadius = @"panelRadius";
NSString *const TGMaterialStylePaletteGloss = @"gloss";

static const CGFloat TGMaterialStyleContentMargin = 16.0f;
static const CGFloat TGMaterialStyleTextMargin = 24.0f;
static const CGFloat TGMaterialStyleSegmentHeight = 44.0f;
static const CGFloat TGMaterialStyleSegmentGap = 2.0f;
static const CGFloat TGMaterialStyleSegmentOuterRadius = 22.0f;
static const CGFloat TGMaterialStyleInnerRadius = 6.0f;
static const CGFloat TGMaterialStyleSliderLabelHeight = 24.0f;
static const CGFloat TGMaterialStyleSliderTrackHeight = 40.0f;
static const CGFloat TGMaterialStyleSliderLineHeight = 4.0f;
static const CGFloat TGMaterialStyleSliderThumbHeight = 28.0f;
static const CGFloat TGMaterialStyleSliderGap = 6.0f;
static const CGFloat TGMaterialStyleChipHeight = 32.0f;
static const CGFloat TGMaterialStyleChipGap = 8.0f;
static const CGFloat TGMaterialStyleChipIcon = 18.0f;
static const CGFloat TGMaterialStyleCardHeaderHeight = 56.0f;
static const CGFloat TGMaterialStyleCardOuterRadius = 20.0f;
static const CGFloat TGMaterialStyleCardButtonSide = 40.0f;
static const CGFloat TGMaterialStyleCardBottomPadding = 14.0f;
static const CGFloat TGMaterialStyleDisabledAlpha = 0.38f;
static const NSTimeInterval TGMaterialStyleCornerDuration = 0.22;

static CGFloat TGMaterialStyleRadius(NSDictionary *palette, NSString *key, CGFloat radius)
{
    NSNumber *value = palette[key];
    return value != nil ? (CGFloat)[value doubleValue] : radius;
}

static CGPathRef TGMaterialStyleCreateRoundedPath(CGRect rect, CGFloat topLeft, CGFloat topRight, CGFloat bottomRight, CGFloat bottomLeft)
{
    CGFloat limit = MIN(rect.size.width, rect.size.height) / 2.0f;
    CGFloat left = CGRectGetMinX(rect);
    CGFloat right = CGRectGetMaxX(rect);
    CGFloat top = CGRectGetMinY(rect);
    CGFloat bottom = CGRectGetMaxY(rect);
    topLeft = MIN(topLeft, limit);
    topRight = MIN(topRight, limit);
    bottomRight = MIN(bottomRight, limit);
    bottomLeft = MIN(bottomLeft, limit);
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathMoveToPoint(path, NULL, left + topLeft, top);
    CGPathAddArcToPoint(path, NULL, right, top, right, bottom, topRight);
    CGPathAddArcToPoint(path, NULL, right, bottom, left, bottom, bottomRight);
    CGPathAddArcToPoint(path, NULL, left, bottom, left, top, bottomLeft);
    CGPathAddArcToPoint(path, NULL, left, top, right, top, topLeft);
    CGPathCloseSubpath(path);
    return path;
}

static UILabel *TGMaterialStyleCreateLabel(UIFont *font)
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.font = font;
    label.userInteractionEnabled = false;
    return label;
}

@implementation TGMaterialStyleElementView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
        _sideMargin = TGMaterialStyleContentMargin;
    return self;
}

- (CGFloat)heightForWidth:(CGFloat)__unused width
{
    return self.bounds.size.height;
}

- (void)setPalette:(NSDictionary *)__unused palette
{
}

- (void)refresh
{
}

@end

@interface TGMaterialStyleLabel ()
{
    UILabel *_label;
    NSString *_colorKey;
}

@end

@implementation TGMaterialStyleLabel

- (instancetype)initWithText:(NSString *)text font:(UIFont *)font colorKey:(NSString *)colorKey
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        self.sideMargin = TGMaterialStyleTextMargin;
        _colorKey = colorKey;
        _label = TGMaterialStyleCreateLabel(font);
        _label.numberOfLines = 0;
        _label.text = text;
        [self addSubview:_label];
    }
    return self;
}

- (instancetype)initHeaderWithText:(NSString *)text
{
    self = [self initWithText:text font:TGBoldSystemFontOfSize(14.0f) colorKey:OGMaterialPalettePrimary];
    if (self != nil)
        self.topMargin = 20.0f;
    return self;
}

- (instancetype)initInfoWithText:(NSString *)text
{
    self = [self initWithText:text font:TGSystemFontOfSize(13.0f) colorKey:OGMaterialPaletteOnSurfaceVariant];
    if (self != nil)
        self.topMargin = 12.0f;
    return self;
}

- (CGFloat)heightForWidth:(CGFloat)width
{
    return (CGFloat)ceil([_label sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height);
}

- (void)setPalette:(NSDictionary *)palette
{
    _label.textColor = palette[_colorKey];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    _label.frame = self.bounds;
}

@end

@interface TGMaterialStyleSegment : UIControl
{
    CAShapeLayer *_shapeLayer;
    CAShapeLayer *_glossLayer;
    UILabel *_titleLabel;
}

@property (nonatomic, assign) NSInteger value;
@property (nonatomic, assign) bool gloss;
@property (nonatomic, assign) CGFloat leadingRadius;
@property (nonatomic, assign) CGFloat trailingRadius;

@end

@implementation TGMaterialStyleSegment

- (instancetype)initWithTitle:(NSString *)title value:(NSInteger)value
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _value = value;
        _shapeLayer = [CAShapeLayer layer];
        [self.layer addSublayer:_shapeLayer];
        _glossLayer = [CAShapeLayer layer];
        _glossLayer.fillColor = [UIColor colorWithWhite:1.0f alpha:0.16f].CGColor;
        _glossLayer.hidden = true;
        [self.layer addSublayer:_glossLayer];
        _titleLabel = TGMaterialStyleCreateLabel(TGBoldSystemFontOfSize(13.0f));
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.adjustsFontSizeToFitWidth = true;
        _titleLabel.text = title;
        [self addSubview:_titleLabel];
        self.isAccessibilityElement = true;
        self.accessibilityLabel = title;
    }
    return self;
}

- (void)setGloss:(bool)gloss
{
    _gloss = gloss;
    _glossLayer.hidden = !gloss;
}

- (void)setSelected:(BOOL)selected
{
    [super setSelected:selected];
    self.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
}

- (void)setFillColor:(UIColor *)fillColor textColor:(UIColor *)textColor
{
    _shapeLayer.fillColor = fillColor.CGColor;
    _titleLabel.textColor = textColor;
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    _titleLabel.alpha = highlighted ? 0.6f : 1.0f;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    _titleLabel.frame = CGRectInset(self.bounds, 4.0f, 0.0f);
    CGPathRef path = TGMaterialStyleCreateRoundedPath(self.bounds, _leadingRadius, _trailingRadius, _trailingRadius, _leadingRadius);
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _shapeLayer.path = path;
    CGPathRef glossPath = TGMaterialStyleCreateRoundedPath(CGRectMake(0.0f, 0.0f, self.bounds.size.width, self.bounds.size.height / 2.0f), _leadingRadius, _trailingRadius, 0.0f, 0.0f);
    _glossLayer.path = glossPath;
    [CATransaction commit];
    CGPathRelease(glossPath);
    CGPathRelease(path);
}

@end

@interface TGMaterialStyleSegments ()
{
    NSString *_setting;
    NSMutableArray *_segments;
    NSDictionary *_palette;
}

@end

@implementation TGMaterialStyleSegments

- (instancetype)initWithTitles:(NSArray *)titles values:(NSArray *)values
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        self.topMargin = 4.0f;
        _segments = [[NSMutableArray alloc] init];
        for (NSUInteger index = 0; index < titles.count; index++)
        {
            TGMaterialStyleSegment *segment = [[TGMaterialStyleSegment alloc] initWithTitle:titles[index] value:[values[index] integerValue]];
            segment.leadingRadius = index == 0 ? TGMaterialStyleSegmentOuterRadius : TGMaterialStyleInnerRadius;
            segment.trailingRadius = index + 1 == titles.count ? TGMaterialStyleSegmentOuterRadius : TGMaterialStyleInnerRadius;
            [segment addTarget:self action:@selector(segmentPressed:) forControlEvents:UIControlEventTouchUpInside];
            [self addSubview:segment];
            [_segments addObject:segment];
        }
    }
    return self;
}

- (instancetype)initWithSetting:(NSString *)setting titles:(NSArray *)titles values:(NSArray *)values
{
    self = [self initWithTitles:titles values:values];
    if (self != nil)
    {
        _setting = setting;
        [self refresh];
    }
    return self;
}

- (CGFloat)heightForWidth:(CGFloat)__unused width
{
    return TGMaterialStyleSegmentHeight;
}

- (void)refresh
{
    if (_setting != nil)
        self.selectedValue = [TGOnegramSettings integerForKey:_setting];
}

- (void)setSelectedValue:(NSInteger)selectedValue
{
    _selectedValue = selectedValue;
    for (TGMaterialStyleSegment *segment in _segments)
        segment.selected = segment.value == selectedValue;
    [self applyColors];
}

- (void)setPalette:(NSDictionary *)palette
{
    _palette = palette;
    CGFloat outerRadius = TGMaterialStyleRadius(palette, TGMaterialStylePaletteOuterRadius, TGMaterialStyleSegmentOuterRadius);
    CGFloat innerRadius = TGMaterialStyleRadius(palette, TGMaterialStylePaletteInnerRadius, TGMaterialStyleInnerRadius);
    for (TGMaterialStyleSegment *segment in _segments)
    {
        segment.leadingRadius = segment == _segments.firstObject ? outerRadius : innerRadius;
        segment.trailingRadius = segment == _segments.lastObject ? outerRadius : innerRadius;
        segment.gloss = [palette[TGMaterialStylePaletteGloss] boolValue];
        [segment setNeedsLayout];
    }
    [self applyColors];
}

- (void)applyColors
{
    UIColor *plainColor = _palette[_insideCard ? OGMaterialPaletteSurfaceContainer : OGMaterialPaletteSurfaceHigh];
    for (TGMaterialStyleSegment *segment in _segments)
        [segment setFillColor:segment.selected ? _palette[OGMaterialPaletteSecondaryContainer] : plainColor textColor:_palette[segment.selected ? OGMaterialPaletteOnSecondaryContainer : OGMaterialPaletteOnSurfaceVariant]];
}

- (void)segmentPressed:(TGMaterialStyleSegment *)segment
{
    if (segment.selected)
        return;
    self.selectedValue = segment.value;
    if (_setting != nil)
        [TGOnegramSettings setInteger:segment.value forKey:_setting];
    if (_valueSelected != nil)
        _valueSelected(segment.value);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    CGFloat width = (size.width - TGMaterialStyleSegmentGap * (_segments.count - 1)) / _segments.count;
    CGFloat x = 0.0f;
    for (TGMaterialStyleSegment *segment in _segments)
    {
        segment.frame = CGRectMake(x, 0.0f, width, size.height);
        x += width + TGMaterialStyleSegmentGap;
    }
}

@end

@interface TGMaterialStyleSliderTrack : UIControl
{
    CALayer *_activeLayer;
    CALayer *_restLayer;
    CALayer *_stopLayer;
    CALayer *_thumbLayer;
}

@property (nonatomic, assign) CGFloat progress;

@end

@implementation TGMaterialStyleSliderTrack

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _activeLayer = [self createLineLayer];
        _restLayer = [self createLineLayer];
        _stopLayer = [self createLineLayer];
        _thumbLayer = [self createLineLayer];
    }
    return self;
}

- (CALayer *)createLineLayer
{
    CALayer *layer = [CALayer layer];
    layer.cornerRadius = TGMaterialStyleSliderLineHeight / 2.0f;
    [self.layer addSublayer:layer];
    return layer;
}

- (void)setActiveColor:(UIColor *)activeColor restColor:(UIColor *)restColor
{
    _activeLayer.backgroundColor = activeColor.CGColor;
    _stopLayer.backgroundColor = activeColor.CGColor;
    _thumbLayer.backgroundColor = activeColor.CGColor;
    _restLayer.backgroundColor = restColor.CGColor;
}

- (void)setProgress:(CGFloat)progress
{
    _progress = progress;
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    CGFloat thumbWidth = self.tracking ? 3.0f : 5.0f;
    CGFloat edge = 3.0f;
    CGFloat span = MAX(0.0f, size.width - edge * 2.0f);
    CGFloat thumbX = edge + span * _progress;
    CGFloat lineY = (size.height - TGMaterialStyleSliderLineHeight) / 2.0f;
    CGFloat activeWidth = thumbX - thumbWidth / 2.0f - TGMaterialStyleSliderGap;
    CGFloat restX = thumbX + thumbWidth / 2.0f + TGMaterialStyleSliderGap;
    CGFloat restWidth = size.width - restX;

    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _activeLayer.hidden = activeWidth < TGMaterialStyleSliderLineHeight;
    _activeLayer.frame = CGRectMake(0.0f, lineY, MAX(0.0f, activeWidth), TGMaterialStyleSliderLineHeight);
    _restLayer.hidden = restWidth < TGMaterialStyleSliderLineHeight;
    _restLayer.frame = CGRectMake(restX, lineY, MAX(0.0f, restWidth), TGMaterialStyleSliderLineHeight);
    _stopLayer.hidden = _restLayer.hidden;
    _stopLayer.frame = CGRectMake(size.width - TGMaterialStyleSliderLineHeight, lineY, TGMaterialStyleSliderLineHeight, TGMaterialStyleSliderLineHeight);
    _thumbLayer.cornerRadius = thumbWidth / 2.0f;
    _thumbLayer.frame = CGRectMake(thumbX - thumbWidth / 2.0f, (size.height - TGMaterialStyleSliderThumbHeight) / 2.0f, thumbWidth, TGMaterialStyleSliderThumbHeight);
    [CATransaction commit];
}

- (void)trackTouch:(UITouch *)touch
{
    CGFloat span = self.bounds.size.width - 6.0f;
    if (span <= 0.0f)
        return;
    self.progress = MAX(0.0f, MIN(1.0f, ([touch locationInView:self].x - 3.0f) / span));
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)__unused event
{
    [self trackTouch:touch];
    return true;
}

- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)__unused event
{
    [self trackTouch:touch];
    return true;
}

- (void)endTrackingWithTouch:(UITouch *)__unused touch withEvent:(UIEvent *)__unused event
{
    [self setNeedsLayout];
}

- (void)cancelTrackingWithEvent:(UIEvent *)__unused event
{
    [self setNeedsLayout];
}

@end

@interface TGMaterialStyleSlider ()
{
    NSString *_setting;
    NSString *_valueFormat;
    NSInteger _minimum;
    NSInteger _maximum;
    NSInteger _step;
    NSInteger _value;
    UILabel *_titleLabel;
    UILabel *_valueLabel;
    TGMaterialStyleSliderTrack *_track;
}

@end

@implementation TGMaterialStyleSlider

- (instancetype)initWithSetting:(NSString *)setting title:(NSString *)title valueFormat:(NSString *)valueFormat minimum:(NSInteger)minimum maximum:(NSInteger)maximum step:(NSInteger)step
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        self.topMargin = 14.0f;
        self.sideMargin = TGMaterialStyleTextMargin;
        _setting = setting;
        _valueFormat = valueFormat;
        _minimum = minimum;
        _maximum = maximum;
        _step = step;

        _titleLabel = TGMaterialStyleCreateLabel(TGSystemFontOfSize(15.0f));
        _titleLabel.text = title;
        [self addSubview:_titleLabel];

        _valueLabel = TGMaterialStyleCreateLabel(TGBoldSystemFontOfSize(15.0f));
        _valueLabel.textAlignment = NSTextAlignmentRight;
        [self addSubview:_valueLabel];

        _track = [[TGMaterialStyleSliderTrack alloc] init];
        [_track addTarget:self action:@selector(trackValueChanged) forControlEvents:UIControlEventValueChanged];
        [self addSubview:_track];
        [self refresh];
    }
    return self;
}

- (CGFloat)heightForWidth:(CGFloat)__unused width
{
    return TGMaterialStyleSliderLabelHeight + TGMaterialStyleSliderTrackHeight;
}

- (void)setPalette:(NSDictionary *)palette
{
    _titleLabel.textColor = palette[OGMaterialPaletteOnSurface];
    _valueLabel.textColor = palette[OGMaterialPalettePrimary];
    [_track setActiveColor:palette[OGMaterialPalettePrimary] restColor:palette[OGMaterialPaletteSecondaryContainer]];
}

- (void)refresh
{
    _value = [TGOnegramSettings integerForKey:_setting];
    _valueLabel.text = [[NSString alloc] initWithFormat:_valueFormat, (int)_value];
    if (!_track.tracking)
        _track.progress = (CGFloat)(_value - _minimum) / (_maximum - _minimum);
}

- (void)trackValueChanged
{
    NSInteger steps = (NSInteger)round(_track.progress * (_maximum - _minimum) / _step);
    NSInteger value = _minimum + steps * _step;
    _track.progress = (CGFloat)(value - _minimum) / (_maximum - _minimum);
    if (value != _value)
        [TGOnegramSettings setInteger:value forKey:_setting];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width;
    _titleLabel.frame = CGRectMake(0.0f, 0.0f, width - 70.0f, TGMaterialStyleSliderLabelHeight);
    _valueLabel.frame = CGRectMake(width - 70.0f, 0.0f, 70.0f, TGMaterialStyleSliderLabelHeight);
    _track.frame = CGRectMake(0.0f, TGMaterialStyleSliderLabelHeight, width, TGMaterialStyleSliderTrackHeight);
}

@end

@interface TGMaterialStyleChip : UIControl
{
    UILabel *_titleLabel;
    CAShapeLayer *_checkLayer;
    NSDictionary *_palette;
}

@property (nonatomic, strong) NSString *setting;

@end

@implementation TGMaterialStyleChip

- (instancetype)initWithSetting:(NSString *)setting title:(NSString *)title
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _setting = setting;
        self.layer.cornerRadius = 8.0f;

        _checkLayer = [CAShapeLayer layer];
        _checkLayer.path = TGMaterialPlayerGlyphPath(TGMaterialPlayerGlyphCheck(), TGMaterialStyleChipIcon);
        _checkLayer.bounds = CGRectMake(0.0f, 0.0f, TGMaterialStyleChipIcon, TGMaterialStyleChipIcon);
        _checkLayer.fillColor = [UIColor clearColor].CGColor;
        _checkLayer.lineWidth = 1.8f;
        _checkLayer.lineCap = kCALineCapRound;
        _checkLayer.lineJoin = kCALineJoinRound;
        [self.layer addSublayer:_checkLayer];

        _titleLabel = TGMaterialStyleCreateLabel(TGBoldSystemFontOfSize(14.0f));
        _titleLabel.text = title;
        [self addSubview:_titleLabel];
        self.isAccessibilityElement = true;
        self.accessibilityLabel = title;
    }
    return self;
}

- (CGFloat)preferredWidth
{
    CGFloat titleWidth = (CGFloat)ceil([_titleLabel sizeThatFits:CGSizeZero].width);
    return self.selected ? 8.0f + TGMaterialStyleChipIcon + 8.0f + titleWidth + 16.0f : titleWidth + 32.0f;
}

- (void)setPalette:(NSDictionary *)palette
{
    _palette = palette;
    self.layer.cornerRadius = MIN(TGMaterialStyleChipHeight / 2.0f, TGMaterialStyleRadius(palette, TGMaterialStylePaletteOuterRadius, 8.0f));
    [self applyColors];
}

- (void)setSelected:(BOOL)selected
{
    [super setSelected:selected];
    self.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
    [self applyColors];
    [self setNeedsLayout];
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.6f : 1.0f;
}

- (void)applyColors
{
    bool selected = self.selected;
    UIColor *textColor = _palette[selected ? OGMaterialPaletteOnSecondaryContainer : OGMaterialPaletteOnSurfaceVariant];
    self.backgroundColor = selected ? _palette[OGMaterialPaletteSecondaryContainer] : [UIColor clearColor];
    self.layer.borderWidth = selected ? 0.0f : 1.0f;
    self.layer.borderColor = ((UIColor *)_palette[OGMaterialPaletteOutlineVariant]).CGColor;
    _titleLabel.textColor = textColor;
    _checkLayer.strokeColor = textColor.CGColor;
    _checkLayer.hidden = !selected;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    CGFloat titleX = self.selected ? 8.0f + TGMaterialStyleChipIcon + 8.0f : 16.0f;
    _titleLabel.frame = CGRectMake(titleX, 0.0f, MAX(0.0f, size.width - titleX - 12.0f), size.height);
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _checkLayer.position = CGPointMake(8.0f + TGMaterialStyleChipIcon / 2.0f, size.height / 2.0f);
    [CATransaction commit];
}

@end

@interface TGMaterialStyleChips ()
{
    NSMutableArray *_chips;
}

@end

@implementation TGMaterialStyleChips

- (instancetype)initWithSettings:(NSArray *)settings titles:(NSArray *)titles
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        self.topMargin = 12.0f;
        _chips = [[NSMutableArray alloc] init];
        for (NSUInteger index = 0; index < settings.count; index++)
        {
            TGMaterialStyleChip *chip = [[TGMaterialStyleChip alloc] initWithSetting:settings[index] title:titles[index]];
            [chip addTarget:self action:@selector(chipPressed:) forControlEvents:UIControlEventTouchUpInside];
            [self addSubview:chip];
            [_chips addObject:chip];
        }
        [self refresh];
    }
    return self;
}

- (void)setVisibleSettings:(NSArray *)visibleSettings
{
    for (TGMaterialStyleChip *chip in _chips)
        chip.hidden = ![visibleSettings containsObject:chip.setting];
    [self setNeedsLayout];
}

- (void)refresh
{
    for (TGMaterialStyleChip *chip in _chips)
        chip.selected = [TGOnegramSettings boolForKey:chip.setting];
    [self setNeedsLayout];
}

- (void)setPalette:(NSDictionary *)palette
{
    for (TGMaterialStyleChip *chip in _chips)
        [chip setPalette:palette];
}

- (void)chipPressed:(TGMaterialStyleChip *)chip
{
    [TGOnegramSettings setBool:!chip.selected forKey:chip.setting];
}

- (CGFloat)arrangeForWidth:(CGFloat)width apply:(bool)apply
{
    CGFloat x = 0.0f;
    CGFloat y = 0.0f;
    bool empty = true;
    for (TGMaterialStyleChip *chip in _chips)
    {
        if (chip.hidden)
            continue;
        CGFloat chipWidth = MIN(width, [chip preferredWidth]);
        if (x > 0.0f && x + chipWidth > width)
        {
            x = 0.0f;
            y += TGMaterialStyleChipHeight + TGMaterialStyleChipGap;
        }
        if (apply)
            chip.frame = CGRectMake(x, y, chipWidth, TGMaterialStyleChipHeight);
        x += chipWidth + TGMaterialStyleChipGap;
        empty = false;
    }
    return empty ? 0.0f : y + TGMaterialStyleChipHeight;
}

- (CGFloat)heightForWidth:(CGFloat)width
{
    return [self arrangeForWidth:width apply:false];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    [self arrangeForWidth:self.bounds.size.width apply:true];
}

@end

@interface TGMaterialStyleCard ()
{
    NSString *_visibilitySetting;
    CAShapeLayer *_shapeLayer;
    UIControl *_headerControl;
    UILabel *_titleLabel;
    TGMaterialPlayerIconButton *_upButton;
    TGMaterialPlayerIconButton *_downButton;
    TGMaterialPlayerIconButton *_shownButton;
    TGMaterialPlayerIconButton *_hiddenButton;
    CGFloat _outerRadius;
    CGFloat _innerRadius;
}

@end

@implementation TGMaterialStyleCard

- (instancetype)initWithTitle:(NSString *)title movable:(bool)movable visibilitySetting:(NSString *)visibilitySetting
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        self.clipsToBounds = true;
        self.topMargin = TGMaterialStyleSegmentGap;
        _visibilitySetting = visibilitySetting;

        _outerRadius = TGMaterialStyleCardOuterRadius;
        _innerRadius = TGMaterialStyleInnerRadius;
        _shapeLayer = [CAShapeLayer layer];
        [self.layer addSublayer:_shapeLayer];

        _headerControl = [[UIControl alloc] init];
        [_headerControl addTarget:self action:@selector(headerTapped) forControlEvents:UIControlEventTouchUpInside];
        _headerControl.isAccessibilityElement = true;
        _headerControl.accessibilityLabel = title;
        _headerControl.accessibilityTraits = UIAccessibilityTraitButton;
        [self addSubview:_headerControl];

        _titleLabel = TGMaterialStyleCreateLabel(TGBoldSystemFontOfSize(15.0f));
        _titleLabel.text = title;
        [self addSubview:_titleLabel];

        if (visibilitySetting != nil)
        {
            _shownButton = [self createButtonWithGlyph:TGMaterialPlayerGlyphEye() action:@selector(visibilityTapped)];
            _hiddenButton = [self createButtonWithGlyph:TGMaterialPlayerGlyphEyeCrossed() action:@selector(visibilityTapped)];
        }
        if (movable)
        {
            _upButton = [self createButtonWithGlyph:TGMaterialPlayerGlyphArrowUp() action:@selector(upTapped)];
            _downButton = [self createButtonWithGlyph:TGMaterialPlayerGlyphArrowDown() action:@selector(downTapped)];
        }
        [self refresh];
    }
    return self;
}

- (TGMaterialPlayerIconButton *)createButtonWithGlyph:(NSString *)glyph action:(SEL)action
{
    TGMaterialPlayerIconButton *button = [[TGMaterialPlayerIconButton alloc] initWithGlyph:glyph size:20.0f stroke:true];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:button];
    return button;
}

- (void)setElements:(NSArray *)elements
{
    for (TGMaterialStyleElementView *element in _elements)
    {
        if (![elements containsObject:element])
            [element removeFromSuperview];
    }
    _elements = elements;
    for (TGMaterialStyleElementView *element in elements)
    {
        if (element.superview != self)
            [self addSubview:element];
    }
    [self setNeedsLayout];
}

- (void)setMovableUp:(bool)movableUp
{
    _movableUp = movableUp;
    _upButton.enabled = movableUp;
    _upButton.alpha = movableUp ? 1.0f : TGMaterialStyleDisabledAlpha;
}

- (void)setMovableDown:(bool)movableDown
{
    _movableDown = movableDown;
    _downButton.enabled = movableDown;
    _downButton.alpha = movableDown ? 1.0f : TGMaterialStyleDisabledAlpha;
}

- (void)refresh
{
    if (_visibilitySetting != nil)
    {
        bool shown = [TGOnegramSettings boolForKey:_visibilitySetting];
        _shownButton.hidden = !shown;
        _hiddenButton.hidden = shown;
        _titleLabel.alpha = shown ? 1.0f : TGMaterialStyleDisabledAlpha;
    }
    for (TGMaterialStyleElementView *element in _elements)
        [element refresh];
}

- (void)setPalette:(NSDictionary *)palette
{
    UIColor *iconColor = palette[OGMaterialPaletteOnSurfaceVariant];
    UIColor *highlightColor = [iconColor colorWithAlphaComponent:0x1f / 255.0f];
    _shapeLayer.fillColor = ((UIColor *)palette[OGMaterialPaletteSurfaceHigh]).CGColor;
    _titleLabel.textColor = palette[OGMaterialPaletteOnSurface];
    [_upButton setIconColor:iconColor highlightColor:highlightColor];
    [_downButton setIconColor:iconColor highlightColor:highlightColor];
    [_shownButton setIconColor:iconColor highlightColor:highlightColor];
    [_hiddenButton setIconColor:iconColor highlightColor:highlightColor];
    _outerRadius = TGMaterialStyleRadius(palette, TGMaterialStylePaletteOuterRadius, TGMaterialStyleCardOuterRadius);
    _innerRadius = TGMaterialStyleRadius(palette, TGMaterialStylePaletteInnerRadius, TGMaterialStyleInnerRadius);
    [self setNeedsLayout];
    for (TGMaterialStyleElementView *element in _elements)
        [element setPalette:palette];
}

- (CGFloat)arrangeElementsForWidth:(CGFloat)width apply:(bool)apply
{
    CGFloat y = TGMaterialStyleCardHeaderHeight;
    for (TGMaterialStyleElementView *element in _elements)
    {
        CGFloat margin = MIN(element.sideMargin, TGMaterialStyleContentMargin);
        CGFloat elementWidth = MAX(0.0f, width - margin * 2.0f);
        CGFloat elementHeight = [element heightForWidth:elementWidth];
        if (y > TGMaterialStyleCardHeaderHeight)
            y += element.topMargin;
        if (apply)
            element.frame = CGRectMake(margin, y, elementWidth, elementHeight);
        y += elementHeight;
    }
    return y + TGMaterialStyleCardBottomPadding;
}

- (CGFloat)heightForWidth:(CGFloat)width
{
    return _expanded && _elements.count != 0 ? [self arrangeElementsForWidth:width apply:false] : TGMaterialStyleCardHeaderHeight;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width;
    CGFloat buttonY = (TGMaterialStyleCardHeaderHeight - TGMaterialStyleCardButtonSide) / 2.0f;
    CGFloat x = width - 8.0f;
    if (_downButton != nil)
    {
        x -= TGMaterialStyleCardButtonSide;
        _downButton.frame = CGRectMake(x, buttonY, TGMaterialStyleCardButtonSide, TGMaterialStyleCardButtonSide);
        x -= TGMaterialStyleCardButtonSide;
        _upButton.frame = CGRectMake(x, buttonY, TGMaterialStyleCardButtonSide, TGMaterialStyleCardButtonSide);
    }
    if (_shownButton != nil)
    {
        x -= TGMaterialStyleCardButtonSide;
        _shownButton.frame = CGRectMake(x, buttonY, TGMaterialStyleCardButtonSide, TGMaterialStyleCardButtonSide);
        _hiddenButton.frame = _shownButton.frame;
    }
    _headerControl.frame = CGRectMake(0.0f, 0.0f, x, TGMaterialStyleCardHeaderHeight);
    _titleLabel.frame = CGRectMake(20.0f, 0.0f, MAX(0.0f, x - 28.0f), TGMaterialStyleCardHeaderHeight);
    [self arrangeElementsForWidth:width apply:true];
    for (TGMaterialStyleElementView *element in _elements)
        element.alpha = _expanded ? 1.0f : 0.0f;
    [self applyShape];
}

- (void)applyShape
{
    CGFloat topRadius = _firstInGroup ? _outerRadius : _innerRadius;
    CGFloat bottomRadius = _lastInGroup ? _outerRadius : _innerRadius;
    CGPathRef path = TGMaterialStyleCreateRoundedPath(self.bounds, topRadius, topRadius, bottomRadius, bottomRadius);
    CGPathRef previousPath = _shapeLayer.path;
    if (previousPath != NULL && CGPathEqualToPath(previousPath, path))
    {
        CGPathRelease(path);
        return;
    }
    if (previousPath != NULL)
    {
        CABasicAnimation *corners = [CABasicAnimation animationWithKeyPath:@"path"];
        corners.fromValue = (__bridge id)previousPath;
        corners.toValue = (__bridge id)path;
        corners.duration = TGMaterialStyleCornerDuration;
        corners.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [_shapeLayer addAnimation:corners forKey:@"corners"];
    }
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _shapeLayer.path = path;
    [CATransaction commit];
    CGPathRelease(path);
}

- (void)headerTapped
{
    if (_headerPressed != nil)
        _headerPressed();
}

- (void)upTapped
{
    if (_movePressed != nil)
        _movePressed(-1);
}

- (void)downTapped
{
    if (_movePressed != nil)
        _movePressed(1);
}

- (void)visibilityTapped
{
    [TGOnegramSettings setBool:![TGOnegramSettings boolForKey:_visibilitySetting] forKey:_visibilitySetting];
}

@end
