#import "MHFormArea.h"

#include <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>

namespace {

constexpr CGFloat kPageMargin = 8;
constexpr CGFloat kUnwrappedLineWidth = 100000;
NSString* const kAlignments[] = { @"left", @"center", @"right" };

UIFont* fontWithDescriptor(id descriptor, CGFloat size)
{
    const SEL selector = NSSelectorFromString(@"fontWithDescriptor:size:");
    return reinterpret_cast<UIFont* (*)(id, SEL, id, CGFloat)>(objc_msgSend)([UIFont class], selector, descriptor, size);
}

void lockPageThread()
{
    static void (*lock)() = reinterpret_cast<void (*)()>(dlsym(RTLD_DEFAULT, "WebThreadLock"));
    if (lock)
        lock();
}

}

@interface UITextView (LineStyle)

- (NSString*)styleString;
- (void)recalculateStyle;

@end

@interface NSObject (PageElements)

- (id)ownerDocument;
- (id)documentElement;
- (id)createElement:(NSString*)name;
- (id)appendChild:(id)child;
- (id)lastChild;
- (void)setTextContent:(NSString*)text;
- (void)setInnerHTML:(NSString*)markup;
- (void)setAttribute:(NSString*)name value:(NSString*)value;
- (int)offsetTop;

@end

@interface MHFormArea ()

- (BOOL)drawsWithLayoutManager;
- (id)pageBody;
- (NSString*)lineStyleWithFont:(UIFont*)font faces:(NSString**)faces;
- (CGFloat)pageBaselineWithStyle:(NSString*)style;
- (void)arrangePageInBounds:(CGRect)bounds font:(UIFont*)font;
- (void)arrangeContainerInBounds:(CGRect)bounds;
- (void)applyLineAttributesWithFont:(UIFont*)font;
- (CGFloat)firstBaseline;

@end

BOOL deletesNothing(id<UITextInput> field)
{
    UITextRange* selection = field.selectedTextRange;
    return selection && selection.empty && !field.markedTextRange && [field comparePosition:selection.start toPosition:field.beginningOfDocument] == NSOrderedSame;
}

@implementation MHFormArea

@synthesize fallbackFonts = _fallbackFonts;
@synthesize lineHeight = _lineHeight;
@synthesize baseline = _baseline;
@synthesize letterSpacing = _letterSpacing;
@synthesize lineAlignment = _lineAlignment;
@synthesize wrapsLines = _wrapsLines;

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
    }
    return self;
}

- (void)dealloc
{
    [_fallbackFonts release];
    [_lineStyle release];
    [_fontFaces release];
    [_fontSheet release];
    [_probe release];
    [_lineAttributes release];
    [super dealloc];
}

- (void)deleteBackward
{
    if (deletesNothing(self))
        [(NSObject*)self.delegate backspaceWithoutText];
    [super deleteBackward];
}

- (void)setText:(NSString*)text
{
    [super setText:text];
    [_lineAttributes release];
    _lineAttributes = nil;
}

- (NSString*)styleString
{
    NSString* style = [super styleString];
    return _lineStyle ? [style stringByAppendingString:_lineStyle] : style;
}

- (BOOL)drawsWithLayoutManager
{
    return [self respondsToSelector:NSSelectorFromString(@"textStorage")];
}

- (id)pageBody
{
    id body = nil;
    if (class_getInstanceVariable([UITextView class], "m_body"))
        object_getInstanceVariable(self, "m_body", reinterpret_cast<void**>(&body));
    return [body respondsToSelector:@selector(ownerDocument)] ? body : nil;
}

- (void)arrangeInBounds:(CGRect)bounds font:(UIFont*)font
{
    if ([self drawsWithLayoutManager]) {
        [self arrangeContainerInBounds:bounds];
        [self applyLineAttributesWithFont:font];
        return;
    }
    if (![self.font isEqual:font])
        self.font = font;
    [self arrangePageInBounds:bounds font:font];
}

- (NSString*)lineStyleWithFont:(UIFont*)font faces:(NSString**)faces
{
    NSMutableString* families = [NSMutableString string];
    NSMutableString* sheet = [NSMutableString string];
    for (NSString* fallback in _fallbackFonts) {
        const NSRange separator = [fallback rangeOfString:@" "];
        if (separator.location == NSNotFound)
            continue;
        NSString* name = [fallback substringToIndex:separator.location];
        [families appendFormat:@"\"Fallback %@\", ", name];
        [sheet appendFormat:@"@font-face { font-family: \"Fallback %@\"; src: local(\"%@\"); unicode-range: %@; }\n", name, name, [fallback substringFromIndex:NSMaxRange(separator)]];
    }
    *faces = sheet;
    return [NSString stringWithFormat:@"; font-family: %@\"%@\"; line-height: %gpx; letter-spacing: %gpx; text-align: %@;%@", families, font.familyName,
        _lineHeight, _letterSpacing, kAlignments[_lineAlignment], _wrapsLines ? @"" : @" white-space: pre; word-wrap: normal;"];
}

- (CGFloat)pageBaselineWithStyle:(NSString*)style
{
    id document = [[self pageBody] ownerDocument];
    if (!_probe) {
        _probe = [[document createElement:@"div"] retain];
        [[document documentElement] appendChild:_probe];
        [_probe setInnerHTML:@"x<span style=\"display: inline-block; width: 1px; height: 0\"></span>"];
    }
    [_probe setAttribute:@"style" value:[@"position: absolute; top: 0; left: 0; visibility: hidden; " stringByAppendingString:style]];
    return [[_probe lastChild] offsetTop];
}

- (void)arrangePageInBounds:(CGRect)bounds font:(UIFont*)font
{
    CGFloat shift = 0;
    id body = [self pageBody];
    if (body && [self respondsToSelector:@selector(recalculateStyle)]) {
        lockPageThread();
        NSString* faces = nil;
        NSString* style = [self lineStyleWithFont:font faces:&faces];
        const BOOL facesChanged = ![_fontFaces isEqualToString:faces];
        if (facesChanged) {
            if (!_fontSheet) {
                _fontSheet = [[[body ownerDocument] createElement:@"style"] retain];
                [[[body ownerDocument] documentElement] appendChild:_fontSheet];
            }
            [_fontSheet setTextContent:faces];
            [_fontFaces release];
            _fontFaces = [faces copy];
        }
        if (facesChanged || ![_lineStyle isEqualToString:style]) {
            [_lineStyle release];
            _lineStyle = [style copy];
            [self recalculateStyle];
            _pageBaseline = [self pageBaselineWithStyle:[self styleString]];
        }
        shift = roundf(static_cast<float>(_pageBaseline - _baseline));
    }
    CGRect frame = CGRectInset(bounds, -kPageMargin, -kPageMargin);
    frame.origin.y -= shift;
    frame.size.height += shift;
    if (!CGRectEqualToRect(self.frame, frame))
        self.frame = frame;
}

- (void)arrangeContainerInBounds:(CGRect)bounds
{
    self.frame = bounds;
    [self setValue:[NSValue valueWithUIEdgeInsets:UIEdgeInsetsZero] forKey:@"textContainerInset"];
    id container = [self valueForKey:@"textContainer"];
    [container setValue:[NSNumber numberWithFloat:0] forKey:@"lineFragmentPadding"];
    [container setValue:[NSNumber numberWithBool:_wrapsLines] forKey:@"widthTracksTextView"];
    const CGFloat width = _wrapsLines ? bounds.size.width : kUnwrappedLineWidth;
    [container setValue:[NSValue valueWithCGSize:CGSizeMake(width, CGFLOAT_MAX)] forKey:@"size"];
}

- (CGFloat)firstBaseline
{
    id manager = [self valueForKey:@"layoutManager"];
    const SEL selector = NSSelectorFromString(@"locationForGlyphAtIndex:");
    if (![[self valueForKey:@"textStorage"] length] || ![manager respondsToSelector:selector])
        return _baseline;
    NSInvocation* call = [NSInvocation invocationWithMethodSignature:[manager methodSignatureForSelector:selector]];
    NSUInteger glyph = 0;
    CGPoint location = CGPointZero;
    [call setSelector:selector];
    [call setArgument:&glyph atIndex:2];
    [call invokeWithTarget:manager];
    [call getReturnValue:&location];
    return location.y;
}

- (void)applyLineAttributesWithFont:(UIFont*)font
{
    NSMutableArray* descriptors = [NSMutableArray array];
    for (NSString* fallback in _fallbackFonts) {
        UIFont* other = [UIFont fontWithName:[[fallback componentsSeparatedByString:@" "] objectAtIndex:0] size:font.pointSize];
        if (other)
            [descriptors addObject:[other valueForKey:@"fontDescriptor"]];
    }
    if ([descriptors count]) {
        NSDictionary* cascade = [NSDictionary dictionaryWithObject:descriptors forKey:@"NSCTFontCascadeListAttribute"];
        id descriptor = [[font valueForKey:@"fontDescriptor"] performSelector:NSSelectorFromString(@"fontDescriptorByAddingAttributes:") withObject:cascade];
        font = fontWithDescriptor(descriptor, font.pointSize);
    }
    static const NSTextAlignment alignments[] = { NSTextAlignmentLeft, NSTextAlignmentCenter, NSTextAlignmentRight };
    NSMutableParagraphStyle* paragraph = [[[NSMutableParagraphStyle alloc] init] autorelease];
    paragraph.minimumLineHeight = paragraph.maximumLineHeight = _lineHeight;
    paragraph.alignment = alignments[_lineAlignment];
    NSDictionary* attributes = [NSDictionary dictionaryWithObjectsAndKeys:font, NSFontAttributeName, self.textColor ? self.textColor : [UIColor blackColor], NSForegroundColorAttributeName,
        paragraph, NSParagraphStyleAttributeName, [NSNumber numberWithFloat:static_cast<float>(_letterSpacing)], NSKernAttributeName, nil];
    if ([_lineAttributes isEqual:attributes])
        return;
    [_lineAttributes release];
    _lineAttributes = [attributes retain];
    NSMutableAttributedString* storage = [self valueForKey:@"textStorage"];
    const NSRange everything = NSMakeRange(0, [storage length]);
    [storage setAttributes:attributes range:everything];
    NSMutableDictionary* placed = [NSMutableDictionary dictionaryWithDictionary:attributes];
    const CGFloat offset = [self firstBaseline] - _baseline;
    if (offset) {
        [placed setObject:[NSNumber numberWithFloat:static_cast<float>(offset)] forKey:@"NSBaselineOffset"];
        [storage setAttributes:placed range:everything];
    }
    self.typingAttributes = placed;
}

@end
