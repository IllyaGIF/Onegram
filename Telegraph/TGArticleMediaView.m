#import "TGArticleMediaView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGArticleDocument.h"
#import "TGArticleMedia.h"
#import "TGPresentation.h"
#import "TGSpoilerThumbnail.h"

static const CGFloat TGArticleMediaSpacing = 3.0f;
static const CGFloat TGArticleMediaMaximumHeight = 320.0f;
static const CGFloat TGArticleMediaMinimumHeight = 80.0f;
static const CGFloat TGArticleMediaRowHeight = 56.0f;
static const CGFloat TGArticleMediaIconSide = 40.0f;
static const CGFloat TGArticleMediaBadgeSide = 44.0f;
static const CGFloat TGArticleMediaSpoilerSide = 160.0f;

@interface TGArticleMediaItemView : UIButton
{
    TGPresentation *_presentation;
    TGArticleMedia *_media;
    UIImageView *_mediaImageView;
    UIImage *_coveredImage;
    UIImageView *_badgeView;
    UILabel *_badgeLabel;
    UILabel *_titleLabel;
    UILabel *_subtitleLabel;
}

@end

@implementation TGArticleMediaItemView

- (instancetype)initWithPresentation:(TGPresentation *)presentation
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _presentation = presentation;
        TGPresentationPallete *pallete = presentation.pallete;
        self.clipsToBounds = true;
        self.exclusiveTouch = true;

        _mediaImageView = [[UIImageView alloc] init];
        _mediaImageView.contentMode = UIViewContentModeScaleAspectFill;
        _mediaImageView.clipsToBounds = true;
        [self addSubview:_mediaImageView];

        _badgeView = [[UIImageView alloc] init];
        [self addSubview:_badgeView];

        _badgeLabel = [self labelWithFont:TGBoldSystemFontOfSize(12.0f) color:[UIColor whiteColor]];
        _badgeLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel = [self labelWithFont:TGMediumSystemFontOfSize(16.0f) color:pallete.textColor];
        _subtitleLabel = [self labelWithFont:TGSystemFontOfSize(13.0f) color:pallete.secondaryTextColor];
    }
    return self;
}

- (UILabel *)labelWithFont:(UIFont *)font color:(UIColor *)color
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.font = font;
    label.textColor = color;
    label.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [self addSubview:label];
    return label;
}

- (UIImage *)badgeImageWithColor:(UIColor *)color side:(CGFloat)side
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextFillEllipseInRect(context, CGRectMake(0.0f, 0.0f, side, side));
    CGContextTranslateCTM(context, side / 2.0f, side / 2.0f);
    CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextSetStrokeColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextSetLineWidth(context, 2.0f);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    if (_media.failed)
    {
        CGContextFillRect(context, CGRectMake(-1.5f, -10.0f, 3.0f, 13.0f));
        CGContextFillEllipseInRect(context, CGRectMake(-2.0f, 6.0f, 4.0f, 4.0f));
    }
    else if (![_media isReady])
        CGContextSetFillColorWithColor(context, [UIColor clearColor].CGColor);
    else if (_media.kind == TGArticleMediaKindVideo || _media.kind == TGArticleMediaKindAudio)
    {
        CGContextMoveToPoint(context, -5.0f, -9.0f);
        CGContextAddLineToPoint(context, 10.0f, 0.0f);
        CGContextAddLineToPoint(context, -5.0f, 9.0f);
        CGContextClosePath(context);
        CGContextFillPath(context);
    }
    else if (_media.kind == TGArticleMediaKindLocation)
    {
        CGContextFillEllipseInRect(context, CGRectMake(-6.0f, -11.0f, 12.0f, 12.0f));
        CGContextMoveToPoint(context, -5.0f, -2.0f);
        CGContextAddLineToPoint(context, 0.0f, 11.0f);
        CGContextAddLineToPoint(context, 5.0f, -2.0f);
        CGContextClosePath(context);
        CGContextFillPath(context);
    }
    else
    {
        CGContextMoveToPoint(context, -7.0f, -10.0f);
        CGContextAddLineToPoint(context, 2.0f, -10.0f);
        CGContextAddLineToPoint(context, 7.0f, -5.0f);
        CGContextAddLineToPoint(context, 7.0f, 10.0f);
        CGContextAddLineToPoint(context, -7.0f, 10.0f);
        CGContextClosePath(context);
        CGContextStrokePath(context);
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (void)updateWithMedia:(TGArticleMedia *)media spoiler:(bool)spoiler
{
    if (_media != media)
        _coveredImage = nil;
    _media = media;
    TGPresentationPallete *pallete = _presentation.pallete;
    bool visual = [media isVisual];
    self.backgroundColor = visual ? [pallete.secondaryTextColor colorWithAlphaComponent:0.2f] : [UIColor clearColor];
    if (visual && spoiler && media.previewImage != nil)
    {
        if (_coveredImage == nil)
            _coveredImage = [TGSpoilerThumbnail coveredImage:media.previewImage size:CGSizeMake(TGArticleMediaSpoilerSide, TGArticleMediaSpoilerSide) cornerRadius:0.0f];
        _mediaImageView.image = _coveredImage;
    }
    else
        _mediaImageView.image = visual ? media.previewImage : nil;

    bool showsBadge = !visual || media.kind == TGArticleMediaKindVideo || media.failed || ![media isReady];
    _badgeView.hidden = !showsBadge;
    if (showsBadge)
        _badgeView.image = [self badgeImageWithColor:visual ? [UIColor colorWithWhite:0.0f alpha:0.55f] : pallete.accentColor side:visual ? TGArticleMediaBadgeSide : TGArticleMediaIconSide];
    _badgeLabel.hidden = media.failed || [media isReady];
    _badgeLabel.text = [NSString stringWithFormat:@"%d%%", (int)(MAX(0.0f, MIN(1.0f, media.progress)) * 100.0f)];
    _titleLabel.hidden = visual;
    _subtitleLabel.hidden = visual;
    _titleLabel.text = media.title;
    _subtitleLabel.text = media.subtitle;
    self.accessibilityLabel = visual ? TGLocalized(media.kind == TGArticleMediaKindVideo ? @"Message.Video" : @"Message.Photo") : media.title;
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    _mediaImageView.frame = self.bounds;
    if ([_media isVisual])
        _badgeView.frame = CGRectMake(CGFloor((size.width - TGArticleMediaBadgeSide) / 2.0f), CGFloor((size.height - TGArticleMediaBadgeSide) / 2.0f), TGArticleMediaBadgeSide, TGArticleMediaBadgeSide);
    else
        _badgeView.frame = CGRectMake(0.0f, CGFloor((size.height - TGArticleMediaIconSide) / 2.0f), TGArticleMediaIconSide, TGArticleMediaIconSide);
    _badgeLabel.frame = _badgeView.frame;
    CGFloat textLeft = TGArticleMediaIconSide + 12.0f;
    _titleLabel.frame = CGRectMake(textLeft, CGFloor(size.height / 2.0f) - 20.0f, MAX(0.0f, size.width - textLeft), 21.0f);
    _subtitleLabel.frame = CGRectMake(textLeft, CGFloor(size.height / 2.0f) + 2.0f, MAX(0.0f, size.width - textLeft), 17.0f);
}

@end

@interface TGArticleMediaView ()
{
    TGPresentation *_presentation;
    NSArray *_medias;
    NSMutableArray *_itemViews;
}

@end

@implementation TGArticleMediaView

- (instancetype)initWithPresentation:(TGPresentation *)presentation
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _presentation = presentation;
        _itemViews = [[NSMutableArray alloc] init];
    }
    return self;
}

- (void)updateWithBlock:(TGArticleBlock *)block
{
    _medias = block.medias;
    while (_itemViews.count > _medias.count)
    {
        [[_itemViews lastObject] removeFromSuperview];
        [_itemViews removeLastObject];
    }
    while (_itemViews.count < _medias.count)
    {
        TGArticleMediaItemView *itemView = [[TGArticleMediaItemView alloc] initWithPresentation:_presentation];
        itemView.tag = (NSInteger)_itemViews.count;
        [itemView addTarget:self action:@selector(itemPressed:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:itemView];
        [_itemViews addObject:itemView];
    }
    for (NSUInteger index = 0; index < _medias.count; index++)
        [(TGArticleMediaItemView *)_itemViews[index] updateWithMedia:_medias[index] spoiler:block.spoiler];
}

- (void)itemPressed:(UIView *)itemView
{
    if (self.mediaPressed != nil)
        self.mediaPressed((NSUInteger)itemView.tag);
}

- (CGFloat)heightForMedia:(TGArticleMedia *)media width:(CGFloat)width
{
    if (![media isVisual])
        return TGArticleMediaRowHeight;
    CGFloat ratio = media.size.width < 1.0f || media.size.height < 1.0f ? 0.75f : media.size.height / media.size.width;
    return CGFloor(MAX(TGArticleMediaMinimumHeight, MIN(TGArticleMediaMaximumHeight, width * ratio)));
}

- (CGFloat)layoutForWidth:(CGFloat)width
{
    NSUInteger count = _medias.count;
    if (count == 0)
        return 0.0f;
    CGFloat offset = 0.0f;
    NSUInteger index = 0;
    if (count % 2 == 1)
    {
        CGFloat height = [self heightForMedia:_medias[0] width:width];
        ((UIView *)_itemViews[0]).frame = CGRectMake(0.0f, 0.0f, width, height);
        offset = height + TGArticleMediaSpacing;
        index = 1;
    }
    CGFloat side = CGFloor((width - TGArticleMediaSpacing) / 2.0f);
    CGFloat rowHeight = MIN(side, TGArticleMediaMaximumHeight);
    for (; index + 1 < count; index += 2)
    {
        ((UIView *)_itemViews[index]).frame = CGRectMake(0.0f, offset, side, rowHeight);
        ((UIView *)_itemViews[index + 1]).frame = CGRectMake(side + TGArticleMediaSpacing, offset, width - side - TGArticleMediaSpacing, rowHeight);
        offset += rowHeight + TGArticleMediaSpacing;
    }
    return offset - TGArticleMediaSpacing;
}

@end
