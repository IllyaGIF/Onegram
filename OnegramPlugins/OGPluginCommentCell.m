#import "OGPlugins.h"

#if OG_PLUGINS_AVAILABLE

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>

#import "../Telegraph/TGPresentation.h"

extern void OGPluginCellMetricsRecord(unsigned int kind, double elapsedMilliseconds);

@interface OGPluginCommentCell : NSObject

+ (CGFloat)heightForDescription:(NSDictionary *)description width:(CGFloat)width;
+ (void)configureCell:(UITableViewCell *)cell description:(NSDictionary *)description width:(CGFloat)width;

@end

@implementation OGPluginCommentCell

+ (CGFloat)heightForDescription:(NSDictionary *)description width:(CGFloat)width
{
    NSString *body = [description objectForKey:@"text"];
    if (![body isKindOfClass:[NSString class]])
        body = @"";
    CGFloat indent = MIN(3, MAX(0, [[description objectForKey:@"depth"] integerValue])) * 12.0f;
    CGFloat available = MAX(90.0f, width - 84.0f - indent);
    CGSize size = [body sizeWithFont:[UIFont systemFontOfSize:15.0f]
                constrainedToSize:CGSizeMake(available, CGFLOAT_MAX)
                    lineBreakMode:UILineBreakModeWordWrap];
    NSString *reply = [description objectForKey:@"reply_name"];
    CGFloat replyHeight = [reply isKindOfClass:[NSString class]] && reply.length != 0 ? 18.0f : 0.0f;
    return MAX(92.0f, 69.0f + ceilf(size.height) + replyHeight);
}

+ (void)configureCell:(UITableViewCell *)cell description:(NSDictionary *)description width:(CGFloat)width
{
    CFTimeInterval begin = CACurrentMediaTime();
    UIView *content = [cell contentView];
    UIView *surface = [content viewWithTag:73117];
    if (surface == nil || surface.superview != content)
    {
        surface = [[UIView alloc] initWithFrame:content.bounds];
        surface.tag = 73117;
        surface.backgroundColor = [UIColor clearColor];
        surface.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [content addSubview:surface];
    }
    for (UIView *previous in [surface.subviews copy])
        [previous removeFromSuperview];
    CGFloat indent = MIN(3, MAX(0, [[description objectForKey:@"depth"] integerValue])) * 12.0f;
    CGFloat left = 12.0f + indent;
    CGFloat available = MAX(90.0f, width - left - 72.0f);
    NSString *name = [description objectForKey:@"name"];
    NSString *body = [description objectForKey:@"text"];
    NSString *reply = [description objectForKey:@"reply_name"];
    if (![name isKindOfClass:[NSString class]])
        name = @"";
    if (![body isKindOfClass:[NSString class]])
        body = @"";

    UIImageView *avatar = [[UIImageView alloc] initWithFrame:CGRectMake(left, 12, 40, 40)];
    TGPresentationPallete *pallete = TGPresentation.current.pallete;
    avatar.backgroundColor = pallete.accentColor;
    avatar.layer.cornerRadius = 20.0f;
    avatar.clipsToBounds = YES;
    NSString *path = [description objectForKey:@"avatar_path"];
    if ([path isKindOfClass:[NSString class]] && path.length != 0)
        avatar.image = [UIImage imageWithContentsOfFile:path];
    [surface addSubview:avatar];

    if (avatar.image == nil)
    {
        UILabel *initial = [[UILabel alloc] initWithFrame:avatar.bounds];
        initial.backgroundColor = [UIColor clearColor];
        initial.textColor = pallete.accentContrastColor ?: [UIColor whiteColor];
        initial.font = [UIFont boldSystemFontOfSize:19.0f];
        initial.textAlignment = UITextAlignmentCenter;
        initial.text = name.length == 0 ? @"?" : [[name substringWithRange:[name rangeOfComposedCharacterSequenceAtIndex:0]] uppercaseString];
        [avatar addSubview:initial];
    }

    CGFloat x = left + 52.0f;
    UILabel *author = [[UILabel alloc] initWithFrame:CGRectMake(x, 9, available, 22)];
    author.font = [UIFont boldSystemFontOfSize:15.0f];
    author.textColor = pallete.menuAccentColor;
    author.backgroundColor = [UIColor clearColor];
    author.text = name;
    [surface addSubview:author];

    CGFloat y = 32.0f;
    if ([reply isKindOfClass:[NSString class]] && reply.length != 0)
    {
        UILabel *replyLabel = [[UILabel alloc] initWithFrame:CGRectMake(x, y, available, 17)];
        replyLabel.backgroundColor = [UIColor clearColor];
        replyLabel.font = [UIFont systemFontOfSize:12.0f];
        replyLabel.textColor = pallete.menuSecondaryTextColor;
        replyLabel.text = [NSString stringWithFormat:@"↳ %@", reply];
        [surface addSubview:replyLabel];
        y += 18.0f;
    }

    CGSize size = [body sizeWithFont:[UIFont systemFontOfSize:15.0f]
                constrainedToSize:CGSizeMake(available, CGFLOAT_MAX)
                    lineBreakMode:UILineBreakModeWordWrap];
    UILabel *message = [[UILabel alloc] initWithFrame:CGRectMake(x, y, available, ceilf(size.height))];
    message.numberOfLines = 0;
    message.lineBreakMode = UILineBreakModeWordWrap;
    message.font = [UIFont systemFontOfSize:15.0f];
    message.backgroundColor = [UIColor clearColor];
    message.textColor = pallete.menuTextColor;
    message.text = body;
    [surface addSubview:message];

    CGFloat footerY = y + ceilf(size.height) + 7.0f;
    UILabel *footer = [[UILabel alloc] initWithFrame:CGRectMake(x, footerY, MAX(0.0f, available - 70.0f), 18)];
    footer.font = [UIFont systemFontOfSize:12.0f];
    footer.backgroundColor = [UIColor clearColor];
    footer.textColor = pallete.menuSecondaryTextColor;
    NSString *stamp = [description objectForKey:@"timestamp"];
    footer.text = [stamp isKindOfClass:[NSString class]] ? stamp : @"";
    [surface addSubview:footer];
    UIButton *like = [UIButton buttonWithType:UIButtonTypeCustom];
    like.tag = 73118;
    like.frame = CGRectMake(x + available - 70.0f, footerY - 6.0f, 70.0f, 32.0f);
    like.titleLabel.font = [UIFont systemFontOfSize:13.0f];
    [like setContentHorizontalAlignment:UIControlContentHorizontalAlignmentRight];
    [like setTitle:[NSString stringWithFormat:@"%@ %ld",
                    [[description objectForKey:@"liked"] boolValue] ? @"♥" : @"♡",
                    (long)MAX(0, [[description objectForKey:@"likes"] integerValue])]
        forState:UIControlStateNormal];
    [like setTitleColor:[[description objectForKey:@"liked"] boolValue]
                    ? pallete.menuDestructiveColor : pallete.menuSecondaryTextColor
              forState:UIControlStateNormal];
    like.enabled = [[description objectForKey:@"likeable"] boolValue];
    [surface addSubview:like];
    [cell setSelectionStyle:UITableViewCellSelectionStyleNone];
    OGPluginCellMetricsRecord(2, (CACurrentMediaTime() - begin) * 1000.0);
}

@end

#endif
