#import "TGMaterialPlayerGlyphs.h"

#include <math.h>

TGMaterialSpring TGMaterialSpringMake(CGFloat value, CGFloat stiffness, CGFloat dampingRatio, CGFloat epsilon)
{
    TGMaterialSpring spring;
    spring.value = value;
    spring.target = value;
    spring.velocity = 0.0f;
    spring.stiffness = stiffness;
    spring.damping = 2.0f * dampingRatio * (CGFloat)sqrt(stiffness);
    spring.epsilon = epsilon;
    return spring;
}

void TGMaterialSpringSnap(TGMaterialSpring *spring, CGFloat value)
{
    spring->value = value;
    spring->target = value;
    spring->velocity = 0.0f;
}

bool TGMaterialSpringSettled(const TGMaterialSpring *spring)
{
    return fabs(spring->value - spring->target) < spring->epsilon && fabs(spring->velocity) < spring->epsilon * 10.0f;
}

bool TGMaterialSpringStep(TGMaterialSpring *spring, CGFloat dt)
{
    if (TGMaterialSpringSettled(spring))
    {
        spring->value = spring->target;
        spring->velocity = 0.0f;
        return false;
    }
    CGFloat remaining = MIN(dt, 0.064f);
    while (remaining > 0.0f)
    {
        CGFloat h = MIN(remaining, 0.008f);
        CGFloat acceleration = -spring->stiffness * (spring->value - spring->target) - spring->damping * spring->velocity;
        spring->velocity += acceleration * h;
        spring->value += spring->velocity * h;
        remaining -= h;
    }
    if (TGMaterialSpringSettled(spring))
    {
        spring->value = spring->target;
        spring->velocity = 0.0f;
        return false;
    }
    return true;
}

static NSString *TGMaterialPlayerGlyphCircle(CGFloat cx, CGFloat cy, CGFloat r)
{
    return [NSString stringWithFormat:@"M%g %ga%g %g 0 1 0 %g 0a%g %g 0 1 0 %g 0z", cx - r, cy, r, r, 2.0f * r, r, r, -2.0f * r];
}

static NSString *TGMaterialPlayerGlyphRoundRect(CGFloat x, CGFloat y, CGFloat w, CGFloat h, CGFloat r)
{
    return [NSString stringWithFormat:@"M%g %gh%ga%g %g 0 0 1 %g %gv%ga%g %g 0 0 1 %g %gh%ga%g %g 0 0 1 %g %gv%ga%g %g 0 0 1 %g %gz", x + r, y, w - 2.0f * r, r, r, r, r, h - 2.0f * r, r, r, -r, r, 2.0f * r - w, r, r, -r, -r, 2.0f * r - h, r, r, r, -r];
}

NSString *TGMaterialPlayerGlyphPlay(void)
{
    return @"M8 5.8v12.4a1 1 0 0 0 1.54.84l9.6-6.2a1 1 0 0 0 0-1.68l-9.6-6.2A1 1 0 0 0 8 5.8z";
}

NSString *TGMaterialPlayerGlyphPause(void)
{
    return [TGMaterialPlayerGlyphRoundRect(6.0f, 5.0f, 4.6f, 14.0f, 1.6f) stringByAppendingString:TGMaterialPlayerGlyphRoundRect(13.4f, 5.0f, 4.6f, 14.0f, 1.6f)];
}

NSString *TGMaterialPlayerGlyphNext(void)
{
    return [TGMaterialPlayerGlyphRoundRect(16.4f, 5.5f, 2.6f, 13.0f, 1.2f) stringByAppendingString:@"M5 6.6v10.8a1 1 0 0 0 1.55.84l8.1-5.4a1 1 0 0 0 0-1.68l-8.1-5.4A1 1 0 0 0 5 6.6z"];
}

NSString *TGMaterialPlayerGlyphPrevious(void)
{
    return [TGMaterialPlayerGlyphRoundRect(5.0f, 5.5f, 2.6f, 13.0f, 1.2f) stringByAppendingString:@"M19 6.6v10.8a1 1 0 0 1-1.55.84l-8.1-5.4a1 1 0 0 1 0-1.68l8.1-5.4A1 1 0 0 1 19 6.6z"];
}

NSString *TGMaterialPlayerGlyphClose(void)
{
    return @"M6 6l12 12M18 6L6 18";
}

NSString *TGMaterialPlayerGlyphShuffle(void)
{
    return @"M16 4h4v4M4 20L20 4M20 16v4h-4M14.5 14.5L20 20M4 4l5 5";
}

NSString *TGMaterialPlayerGlyphRepeat(void)
{
    return @"M17 2l3 3-3 3M4 11V9a4 4 0 0 1 4-4h12M7 22l-3-3 3-3M20 13v2a4 4 0 0 1-4 4H4";
}

NSString *TGMaterialPlayerGlyphRepeatOne(void)
{
    return [TGMaterialPlayerGlyphRepeat() stringByAppendingString:@"M10.8 10.4L12.4 9.4V14.6"];
}

NSString *TGMaterialPlayerGlyphOnce(void)
{
    return @"M9 2h6M12 9v4l3 2M20 13a8 8 0 1 1-16 0a8 8 0 1 1 16 0";
}

NSString *TGMaterialPlayerGlyphReverse(void)
{
    return @"M7 4v16M3 16l4 4 4-4M13 6h8M13 11h6M13 16h4";
}

NSString *TGMaterialPlayerGlyphSearch(void)
{
    return [TGMaterialPlayerGlyphCircle(10.5f, 10.5f, 6.5f) stringByAppendingString:@"M15.3 15.3L20.5 20.5"];
}

NSString *TGMaterialPlayerGlyphDrag(void)
{
    return @"M5 9.5h14M5 14.5h14";
}

NSString *TGMaterialPlayerGlyphArrowUp(void)
{
    return @"M12 19.5v-15M5.5 11L12 4.5L18.5 11";
}

NSString *TGMaterialPlayerGlyphArrowDown(void)
{
    return @"M12 4.5v15M5.5 13L12 19.5L18.5 13";
}

NSString *TGMaterialPlayerGlyphCheck(void)
{
    return @"M4.8 12.6L9.6 17.4L19.2 7.2";
}

NSString *TGMaterialPlayerGlyphEye(void)
{
    return [@"M2.4 12C4.7 7.9 8 5.8 12 5.8C16 5.8 19.3 7.9 21.6 12C19.3 16.1 16 18.2 12 18.2C8 18.2 4.7 16.1 2.4 12z" stringByAppendingString:TGMaterialPlayerGlyphCircle(12.0f, 12.0f, 3.0f)];
}

NSString *TGMaterialPlayerGlyphEyeCrossed(void)
{
    return [TGMaterialPlayerGlyphEye() stringByAppendingString:@"M4.5 4.5L19.5 19.5"];
}

NSString *TGMaterialPlayerGlyphNote(void)
{
    return [[@"M9 17V5l11-2v12" stringByAppendingString:TGMaterialPlayerGlyphCircle(6.5f, 17.0f, 2.5f)] stringByAppendingString:TGMaterialPlayerGlyphCircle(17.5f, 15.0f, 2.5f)];
}

typedef struct {
    const unichar *characters;
    NSUInteger length;
    NSUInteger position;
} TGMaterialPathScanner;

static void TGMaterialPathSkipSeparators(TGMaterialPathScanner *scanner)
{
    while (scanner->position < scanner->length)
    {
        unichar c = scanner->characters[scanner->position];
        if (c != ' ' && c != ',' && c != '\n' && c != '\t' && c != '\r')
            break;
        scanner->position++;
    }
}

static bool TGMaterialPathHasNumber(TGMaterialPathScanner *scanner)
{
    TGMaterialPathSkipSeparators(scanner);
    if (scanner->position >= scanner->length)
        return false;
    unichar c = scanner->characters[scanner->position];
    return (c >= '0' && c <= '9') || c == '-' || c == '+' || c == '.';
}

static CGFloat TGMaterialPathReadNumber(TGMaterialPathScanner *scanner)
{
    TGMaterialPathSkipSeparators(scanner);
    char buffer[64];
    NSUInteger count = 0;
    bool seenDot = false;
    bool seenExponent = false;
    while (scanner->position < scanner->length && count < sizeof(buffer) - 1)
    {
        unichar c = scanner->characters[scanner->position];
        bool sign = c == '-' || c == '+';
        if (sign && count != 0 && buffer[count - 1] != 'e' && buffer[count - 1] != 'E')
            break;
        if (c == '.')
        {
            if (seenDot || seenExponent)
                break;
            seenDot = true;
        }
        else if (c == 'e' || c == 'E')
        {
            if (seenExponent)
                break;
            seenExponent = true;
        }
        else if (!sign && (c < '0' || c > '9'))
            break;
        buffer[count++] = (char)c;
        scanner->position++;
    }
    buffer[count] = 0;
    return (CGFloat)strtod(buffer, NULL);
}

static bool TGMaterialPathReadFlag(TGMaterialPathScanner *scanner)
{
    TGMaterialPathSkipSeparators(scanner);
    if (scanner->position >= scanner->length)
        return false;
    unichar c = scanner->characters[scanner->position];
    scanner->position++;
    return c == '1';
}

static void TGMaterialPathAddArc(CGMutablePathRef path, CGPoint from, CGFloat rx, CGFloat ry, CGFloat rotation, bool largeArc, bool sweep, CGPoint to)
{
    if (CGPointEqualToPoint(from, to))
        return;
    rx = (CGFloat)fabs(rx);
    ry = (CGFloat)fabs(ry);
    if (rx < FLT_EPSILON || ry < FLT_EPSILON)
    {
        CGPathAddLineToPoint(path, NULL, to.x, to.y);
        return;
    }

    CGFloat phi = rotation * (CGFloat)M_PI / 180.0f;
    CGFloat cosPhi = (CGFloat)cos(phi);
    CGFloat sinPhi = (CGFloat)sin(phi);
    CGFloat dx = (from.x - to.x) / 2.0f;
    CGFloat dy = (from.y - to.y) / 2.0f;
    CGFloat x1 = cosPhi * dx + sinPhi * dy;
    CGFloat y1 = -sinPhi * dx + cosPhi * dy;

    CGFloat lambda = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry);
    if (lambda > 1.0f)
    {
        CGFloat scale = (CGFloat)sqrt(lambda);
        rx *= scale;
        ry *= scale;
    }

    CGFloat numerator = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1;
    CGFloat denominator = rx * rx * y1 * y1 + ry * ry * x1 * x1;
    CGFloat coefficient = denominator > FLT_EPSILON ? (CGFloat)sqrt(MAX(0.0f, numerator / denominator)) : 0.0f;
    if (largeArc == sweep)
        coefficient = -coefficient;
    CGFloat cx1 = coefficient * rx * y1 / ry;
    CGFloat cy1 = -coefficient * ry * x1 / rx;

    CGFloat cx = cosPhi * cx1 - sinPhi * cy1 + (from.x + to.x) / 2.0f;
    CGFloat cy = sinPhi * cx1 + cosPhi * cy1 + (from.y + to.y) / 2.0f;

    CGFloat startAngle = (CGFloat)atan2((y1 - cy1) / ry, (x1 - cx1) / rx);
    CGFloat endAngle = (CGFloat)atan2((-y1 - cy1) / ry, (-x1 - cx1) / rx);
    CGFloat delta = endAngle - startAngle;
    if (sweep && delta < 0.0f)
        delta += 2.0f * (CGFloat)M_PI;
    else if (!sweep && delta > 0.0f)
        delta -= 2.0f * (CGFloat)M_PI;

    CGAffineTransform transform = CGAffineTransformMakeTranslation(cx, cy);
    transform = CGAffineTransformRotate(transform, phi);
    transform = CGAffineTransformScale(transform, rx, ry);
    CGPathAddArc(path, &transform, 0.0f, 0.0f, 1.0f, startAngle, startAngle + delta, !sweep);
}

static CGPathRef TGMaterialPathCreate(NSString *svgPath)
{
    NSUInteger length = svgPath.length;
    unichar *characters = malloc(sizeof(unichar) * MAX((NSUInteger)1, length));
    [svgPath getCharacters:characters range:NSMakeRange(0, length)];
    TGMaterialPathScanner scanner = { characters, length, 0 };

    CGMutablePathRef path = CGPathCreateMutable();
    CGPoint current = CGPointZero;
    CGPoint subpathStart = CGPointZero;
    unichar command = 0;

    while (true)
    {
        TGMaterialPathSkipSeparators(&scanner);
        if (scanner.position >= scanner.length)
            break;
        unichar c = characters[scanner.position];
        if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z'))
        {
            command = c;
            scanner.position++;
        }
        else if (command == 0)
            break;

        bool relative = command >= 'a' && command <= 'z';
        CGPoint origin = relative ? current : CGPointZero;
        switch (command)
        {
            case 'M':
            case 'm':
            {
                CGFloat x = TGMaterialPathReadNumber(&scanner) + origin.x;
                CGFloat y = TGMaterialPathReadNumber(&scanner) + origin.y;
                CGPathMoveToPoint(path, NULL, x, y);
                current = CGPointMake(x, y);
                subpathStart = current;
                command = relative ? 'l' : 'L';
                break;
            }
            case 'L':
            case 'l':
            {
                CGFloat x = TGMaterialPathReadNumber(&scanner) + origin.x;
                CGFloat y = TGMaterialPathReadNumber(&scanner) + origin.y;
                CGPathAddLineToPoint(path, NULL, x, y);
                current = CGPointMake(x, y);
                break;
            }
            case 'H':
            case 'h':
            {
                CGFloat x = TGMaterialPathReadNumber(&scanner) + origin.x;
                CGPathAddLineToPoint(path, NULL, x, current.y);
                current.x = x;
                break;
            }
            case 'V':
            case 'v':
            {
                CGFloat y = TGMaterialPathReadNumber(&scanner) + origin.y;
                CGPathAddLineToPoint(path, NULL, current.x, y);
                current.y = y;
                break;
            }
            case 'C':
            case 'c':
            {
                CGFloat x1 = TGMaterialPathReadNumber(&scanner) + origin.x;
                CGFloat y1 = TGMaterialPathReadNumber(&scanner) + origin.y;
                CGFloat x2 = TGMaterialPathReadNumber(&scanner) + origin.x;
                CGFloat y2 = TGMaterialPathReadNumber(&scanner) + origin.y;
                CGFloat x = TGMaterialPathReadNumber(&scanner) + origin.x;
                CGFloat y = TGMaterialPathReadNumber(&scanner) + origin.y;
                CGPathAddCurveToPoint(path, NULL, x1, y1, x2, y2, x, y);
                current = CGPointMake(x, y);
                break;
            }
            case 'A':
            case 'a':
            {
                CGFloat rx = TGMaterialPathReadNumber(&scanner);
                CGFloat ry = TGMaterialPathReadNumber(&scanner);
                CGFloat rotation = TGMaterialPathReadNumber(&scanner);
                bool largeArc = TGMaterialPathReadFlag(&scanner);
                bool sweep = TGMaterialPathReadFlag(&scanner);
                CGFloat x = TGMaterialPathReadNumber(&scanner) + origin.x;
                CGFloat y = TGMaterialPathReadNumber(&scanner) + origin.y;
                TGMaterialPathAddArc(path, current, rx, ry, rotation, largeArc, sweep, CGPointMake(x, y));
                current = CGPointMake(x, y);
                break;
            }
            case 'Z':
            case 'z':
                CGPathCloseSubpath(path);
                current = subpathStart;
                command = 0;
                break;
            default:
                command = 0;
                break;
        }
        if (command != 0 && !TGMaterialPathHasNumber(&scanner))
            command = 0;
    }

    free(characters);
    return path;
}

CGPathRef TGMaterialPlayerGlyphPath(NSString *svgPath, CGFloat size)
{
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSMutableDictionary alloc] init];
    });

    NSString *key = [NSString stringWithFormat:@"%g|%@", size, svgPath];
    id cached = [cache objectForKey:key];
    if (cached != nil)
        return (__bridge CGPathRef)cached;

    CGPathRef unit = TGMaterialPathCreate(svgPath);
    CGAffineTransform transform = CGAffineTransformMakeScale(size / 24.0f, size / 24.0f);
    CGMutablePathRef scaled = CGPathCreateMutable();
    CGPathAddPath(scaled, &transform, unit);
    CGPathRelease(unit);
    [cache setObject:(__bridge_transfer id)scaled forKey:key];
    return scaled;
}
