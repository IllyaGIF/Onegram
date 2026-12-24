#import <UIKit/UIKit.h>
#import <CoreGraphics/CoreGraphics.h>

@protocol OGPluginGraphEvents <NSObject>

- (void)graphEvents:(NSArray *)events;

@end

@interface OGPluginGraphCanvas : UIView

@property (nonatomic, strong) id<OGPluginGraphEvents> eventTarget;
- (void)setGraph:(NSDictionary *)graph;
- (void)resetViewport;

@end

@implementation OGPluginGraphCanvas {
    NSArray *_nodes;
    NSArray *_wires;
    NSMutableArray *_events;
    NSMutableSet *_selected;
    NSMutableDictionary *_positions;
    NSMutableDictionary *_nodeIndex;
    CGPoint _offset;
    CGFloat _zoom;
    CGPoint _start;
    CGPoint _last;
    CGFloat _startDistance;
    CGFloat _startZoom;
    NSInteger _dragId;
    NSInteger _knobIndex;
    NSInteger _linkSource;
    NSInteger _linkOutput;
    CGPoint _linkEnd;
    BOOL _linking;
    BOOL _panning;
    BOOL _pinching;
    BOOL _knobDragging;
    BOOL _textEditing;
    BOOL _foldTapped;
    BOOL _selectionTriggered;
    NSInteger _disconnectPin;
    NSMutableSet *_dragSelection;
    UILongPressGestureRecognizer *_selectionRecognizer;
    CGFloat _originalKnob;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self) {
        self.opaque = YES;
        self.backgroundColor = [UIColor colorWithRed:.065 green:.08 blue:.12 alpha:1];
        self.multipleTouchEnabled = YES;
        _nodes = @[];
        _wires = @[];
        _events = [NSMutableArray array];
        _selected = [NSMutableSet set];
        _positions = [NSMutableDictionary dictionary];
        _nodeIndex = [NSMutableDictionary dictionary];
        _zoom = 1;
        _offset = CGPointMake(45, 45);
        _dragId = -1;
        _knobIndex = -1;
        _linkSource = -1;
        _disconnectPin = -1;
        _dragSelection = [NSMutableSet set];
        _selectionRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(longSelect:)];
        _selectionRecognizer.minimumPressDuration = .45;
        _selectionRecognizer.cancelsTouchesInView = NO;
        [self addGestureRecognizer:_selectionRecognizer];
    }
    return self;
}

- (void)setGraph:(NSDictionary *)graph
{
    if (![graph isKindOfClass:[NSDictionary class]]) return;
    NSArray *nodes = graph[@"nodes"];
    NSArray *wires = graph[@"wires"];
    if (![nodes isKindOfClass:[NSArray class]] || ![wires isKindOfClass:[NSArray class]] || nodes.count > 512 || wires.count > 2048) return;
    _nodes = [nodes copy];
    _wires = [wires copy];
    [_positions removeAllObjects];
    [_nodeIndex removeAllObjects];
    NSMutableSet *known = [NSMutableSet set];
    for (NSDictionary *node in _nodes) {
        NSNumber *identifier = node[@"id"];
        if (![identifier isKindOfClass:[NSNumber class]]) continue;
        [known addObject:identifier];
        _nodeIndex[identifier] = node;
        _positions[identifier] = [NSValue valueWithCGPoint:CGPointMake([node[@"x"] doubleValue], [node[@"y"] doubleValue])];
    }
    [_selected intersectSet:known];
    [self setNeedsDisplay];
}

- (void)resetViewport
{
    _zoom = 1;
    _offset = CGPointMake(45, 45);
    [self setNeedsDisplay];
}

- (void)longSelect:(UILongPressGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateBegan) return;
    NSDictionary *node = [self nodeAt:[self world:[recognizer locationInView:self]]];
    if (node == nil) return;
    NSNumber *identifier = node[@"id"];
    if ([_selected containsObject:identifier]) [_selected removeObject:identifier];
    else [_selected addObject:identifier];
    _selectionTriggered = YES;
    _dragId = -1;
    _linking = NO;
    _knobDragging = NO;
    _textEditing = NO;
    _foldTapped = NO;
    _disconnectPin = -1;
    [self emit:@{@"type":@"select_many", @"ids":[_selected allObjects]}];
    [self setNeedsDisplay];
    [self flush];
}

- (NSDictionary *)nodeForId:(NSNumber *)identifier
{
    return _nodeIndex[identifier];
}

- (CGPoint)world:(CGPoint)point
{
    return CGPointMake((point.x - _offset.x) / _zoom, (point.y - _offset.y) / _zoom);
}

- (CGFloat)heightFor:(NSDictionary *)node
{
    NSArray *knobs = node[@"knobs"];
    NSInteger inputs = MIN(100, [node[@"inputs"] integerValue]);
    NSInteger outputs = MIN(100, [node[@"outputs"] integerValue]);
    CGFloat knobHeight = [node[@"expanded"] boolValue] ? 56 + MIN([knobs isKindOfClass:[NSArray class]] ? knobs.count : 0, 16) * 25 : 54;
    return MAX(knobHeight, 46 + MAX(0, MAX(inputs, outputs) - 1) * 17);
}

- (NSDictionary *)nodeAt:(CGPoint)point
{
    for (NSDictionary *node in [_nodes reverseObjectEnumerator]) {
        NSValue *position = _positions[node[@"id"]];
        if (!position) continue;
        CGPoint origin = [position CGPointValue];
        if (CGRectContainsPoint(CGRectMake(origin.x - 8, origin.y, 202, [self heightFor:node]), point)) return node;
    }
    return nil;
}

- (void)emit:(NSDictionary *)event
{
    if (_events.count < 64) [_events addObject:event];
}

- (void)flush
{
    if (!_events.count) return;
    NSArray *batch = [_events copy];
    [_events removeAllObjects];
    id<OGPluginGraphEvents> target = self.eventTarget;
    if (target && [target respondsToSelector:@selector(graphEvents:)]) {
        [target graphEvents:batch];
    }
}

- (void)drawRect:(CGRect)rect
{
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;
    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx, _offset.x, _offset.y);
    CGContextScaleCTM(ctx, _zoom, _zoom);
    CGRect world = CGRectMake(-_offset.x / _zoom, -_offset.y / _zoom,
                              self.bounds.size.width / _zoom, self.bounds.size.height / _zoom);
    CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithRed:.13 green:.17 blue:.23 alpha:1].CGColor);
    CGContextSetLineWidth(ctx, 1 / _zoom);
    NSInteger firstX = (NSInteger)floor(CGRectGetMinX(world) / 36);
    NSInteger lastX = (NSInteger)ceil(CGRectGetMaxX(world) / 36);
    NSInteger firstY = (NSInteger)floor(CGRectGetMinY(world) / 36);
    NSInteger lastY = (NSInteger)ceil(CGRectGetMaxY(world) / 36);
    for (NSInteger x = firstX; x <= lastX; x++) {
        CGContextMoveToPoint(ctx, x * 36, CGRectGetMinY(world));
        CGContextAddLineToPoint(ctx, x * 36, CGRectGetMaxY(world));
    }
    for (NSInteger y = firstY; y <= lastY; y++) {
        CGContextMoveToPoint(ctx, CGRectGetMinX(world), y * 36);
        CGContextAddLineToPoint(ctx, CGRectGetMaxX(world), y * 36);
    }
    CGContextStrokePath(ctx);
    NSDictionary *positions = [_positions copy];
    for (NSArray *wire in _wires) {
        if (![wire isKindOfClass:[NSArray class]] || wire.count != 4) continue;
        NSValue *from = positions[wire[0]];
        NSValue *to = positions[wire[1]];
        if (!from || !to) continue;
        CGPoint a = [from CGPointValue];
        CGPoint b = [to CGPointValue];
        a.x += 186;
        a.y += 32 + [wire[3] integerValue] * 17;
        NSInteger inputPin = [wire[2] integerValue];
        if (inputPin >= 100 && ![[self nodeForId:wire[1]][@"expanded"] boolValue]) continue;
        b.y += inputPin >= 100 ? 38 + (inputPin - 100) * 25 : 32 + inputPin * 17;
        CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithRed:.31 green:.77 blue:.95 alpha:.85].CGColor);
        CGContextSetLineWidth(ctx, 2.5 / _zoom);
        CGContextMoveToPoint(ctx, a.x, a.y);
        CGContextAddCurveToPoint(ctx, a.x + 70, a.y, b.x - 70, b.y, b.x, b.y);
        CGContextStrokePath(ctx);
    }
    if (_linking && _linkSource > 0) {
        CGPoint a = [positions[@(_linkSource)] CGPointValue];
        a.x += 186;
        a.y += 32 + _linkOutput * 17;
        CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithRed:.94 green:.73 blue:.28 alpha:1].CGColor);
        CGContextSetLineWidth(ctx, 2 / _zoom);
        CGContextMoveToPoint(ctx, a.x, a.y);
        CGContextAddCurveToPoint(ctx, a.x + 70, a.y, _linkEnd.x - 70, _linkEnd.y, _linkEnd.x, _linkEnd.y);
        CGContextStrokePath(ctx);
    }
    UIFont *titleFont = [UIFont boldSystemFontOfSize:13];
    UIFont *detailFont = [UIFont systemFontOfSize:11];
    for (NSDictionary *node in _nodes) {
        NSNumber *identifier = node[@"id"];
        NSValue *position = positions[identifier];
        if (!position) continue;
        CGPoint a = [position CGPointValue];
        CGFloat height = [self heightFor:node];
        CGRect card = CGRectMake(a.x, a.y, 186, height);
        if (!CGRectIntersectsRect(card, CGRectInset(world, -200, -200))) continue;
        BOOL active = [_selected containsObject:identifier];
        UIBezierPath *base = [UIBezierPath bezierPathWithRoundedRect:card cornerRadius:8];
        [[UIColor colorWithRed:.12 green:.16 blue:.22 alpha:1] setFill];
        [base fill];
        [[UIColor colorWithRed:active ? .94 : .27 green:active ? .68 : .4 blue:active ? .23 : .55 alpha:1] setStroke];
        base.lineWidth = active ? 2.4 : 1;
        [base stroke];
        UIBezierPath *header = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(a.x + 1, a.y + 1, 184, 27) cornerRadius:7];
        [[UIColor colorWithRed:.22 green:.33 blue:.48 alpha:1] setFill];
        [header fill];
        NSString *name = [node[@"name"] isKindOfClass:[NSString class]] ? node[@"name"] : @"Node";
        [[UIColor whiteColor] set];
        [name drawAtPoint:CGPointMake(a.x + 12, a.y + 6) withFont:titleFont];
        NSString *fold = [node[@"expanded"] boolValue] ? @"−" : @"+";
        [fold drawAtPoint:CGPointMake(a.x + 165, a.y + 6) withFont:titleFont];
        NSInteger inputs = [node[@"inputs"] integerValue];
        NSInteger outputs = [node[@"outputs"] integerValue];
        CGContextSetFillColorWithColor(ctx, [UIColor colorWithRed:.32 green:.72 blue:.96 alpha:1].CGColor);
        for (NSInteger i = 0; i < MIN(inputs, 100); i++) {
            CGContextFillEllipseInRect(ctx, CGRectMake(a.x - 5, a.y + 27 + i * 17, 10, 10));
        }
        for (NSInteger i = 0; i < MIN(outputs, 100); i++) {
            CGContextFillEllipseInRect(ctx, CGRectMake(a.x + 181, a.y + 27 + i * 17, 10, 10));
        }
        NSArray *knobs = node[@"knobs"];
        if (![knobs isKindOfClass:[NSArray class]] || ![node[@"expanded"] boolValue]) continue;
        for (NSUInteger i = 0; i < MIN(knobs.count, 16); i++) {
            NSDictionary *knob = knobs[i];
            CGFloat y = a.y + 35 + i * 25;
            [[UIColor colorWithRed:.64 green:.73 blue:.85 alpha:1] set];
            NSString *label = knob[@"name"];
            if ([label isKindOfClass:[NSString class]]) [label drawAtPoint:CGPointMake(a.x + 12, y) withFont:detailFont];
            [[UIColor whiteColor] set];
            NSString *value = [knob[@"value"] description];
            if (value.length > 9) value = [value substringToIndex:9];
            [value drawAtPoint:CGPointMake(a.x + 120, y) withFont:detailFont];
            CGContextSetFillColorWithColor(ctx, [UIColor colorWithRed:.31 green:.77 blue:.95 alpha:1].CGColor);
            CGContextFillEllipseInRect(ctx, CGRectMake(a.x + 3, y + 2, 5, 5));
        }
    }
    CGContextRestoreGState(ctx);
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event
{
    NSArray *all = [[event allTouches] allObjects];
    if (all.count >= 2) {
        CGPoint a = [all[0] locationInView:self];
        CGPoint b = [all[1] locationInView:self];
        _pinching = YES;
        _dragId = -1;
        _startDistance = hypot(a.x - b.x, a.y - b.y);
        _startZoom = _zoom;
        _last = CGPointMake((a.x + b.x) / 2, (a.y + b.y) / 2);
        return;
    }
    CGPoint point = [[touches anyObject] locationInView:self];
    _start = _last = point;
    CGPoint world = [self world:point];
    NSDictionary *node = [self nodeAt:world];
    _dragId = -1;
    _knobIndex = -1;
    _panning = node == nil;
    _knobDragging = NO;
    _textEditing = NO;
    _foldTapped = NO;
    _selectionTriggered = NO;
    _disconnectPin = -1;
    _linking = NO;
    [_dragSelection removeAllObjects];
    if (node) {
        _dragId = [node[@"id"] integerValue];
        CGPoint origin = [_positions[node[@"id"]] CGPointValue];
        if (world.y < origin.y + 27 && world.x >= origin.x + 156) {
            _foldTapped = YES;
        } else if (world.x >= origin.x + 172 && world.y >= origin.y + 24 && world.y <= origin.y + 37 + [node[@"outputs"] integerValue] * 17 && [node[@"outputs"] integerValue]) {
            _linkSource = _dragId;
            _linkOutput = MIN([node[@"outputs"] integerValue] - 1,
                              MAX(0, (NSInteger)floor((world.y - origin.y - 27) / 17)));
            _linking = YES;
            _linkEnd = world;
        } else if (world.x <= origin.x + 2 && world.y >= origin.y + 24 && world.y <= origin.y + 39 + [node[@"inputs"] integerValue] * 17) {
            NSInteger pin = MAX(0, (NSInteger)round((world.y - origin.y - 32) / 17));
            if (pin < [node[@"inputs"] integerValue]) _disconnectPin = pin;
        } else if ([node[@"expanded"] boolValue] && world.y >= origin.y + 34 && world.x >= origin.x + 110) {
            NSInteger index = (NSInteger)floor((world.y - origin.y - 34) / 25);
            NSArray *knobs = node[@"knobs"];
            if (index >= 0 && index < (NSInteger)knobs.count) {
                _knobIndex = index;
                if ([knobs[index][@"editable"] boolValue]) {
                    _textEditing = YES;
                } else if ([knobs[index][@"value"] isKindOfClass:[NSNumber class]]) {
                    _knobDragging = YES;
                    _originalKnob = [knobs[index][@"value"] doubleValue];
                }
            }
        }
        if (![_selected containsObject:node[@"id"]]) {
            [_dragSelection addObject:node[@"id"]];
        } else {
            [_dragSelection unionSet:_selected];
        }
    }
}

- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event
{
    if (_pinching) {
        NSArray *all = [[event allTouches] allObjects];
        if (all.count < 2) return;
        CGPoint a = [all[0] locationInView:self];
        CGPoint b = [all[1] locationInView:self];
        CGFloat distance = hypot(a.x - b.x, a.y - b.y);
        CGFloat zoom = MIN(2.5, MAX(.25, _startZoom * distance / MAX(1, _startDistance)));
        CGPoint center = CGPointMake((a.x + b.x) / 2, (a.y + b.y) / 2);
        CGPoint world = [self world:center];
        _zoom = zoom;
        _offset = CGPointMake(center.x - world.x * zoom, center.y - world.y * zoom);
        [self setNeedsDisplay];
        return;
    }
    CGPoint point = [[touches anyObject] locationInView:self];
    if (_selectionTriggered) return;
    CGPoint delta = CGPointMake(point.x - _last.x, point.y - _last.y);
    if (_linking) {
        _linkEnd = [self world:point];
    } else if (_panning) {
        _offset.x += delta.x;
        _offset.y += delta.y;
    } else if (_dragId > 0 && !_knobDragging && !_textEditing && !_foldTapped && _disconnectPin < 0) {
        for (NSNumber *identifier in _dragSelection) {
            NSValue *old = _positions[identifier];
            if (!old) continue;
            CGPoint position = [old CGPointValue];
            position.x += delta.x / _zoom;
            position.y += delta.y / _zoom;
            _positions[identifier] = [NSValue valueWithCGPoint:position];
        }
    }
    _last = point;
    [self setNeedsDisplay];
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event
{
    if (_selectionTriggered) {
        _selectionTriggered = NO;
        _dragId = -1;
        [_dragSelection removeAllObjects];
        return;
    }
    if (_pinching) {
        NSUInteger active = 0;
        for (UITouch *touch in [event allTouches]) {
            if (touch.phase != UITouchPhaseEnded && touch.phase != UITouchPhaseCancelled) active++;
        }
        if (active < 2) {
            _pinching = NO;
            [self emit:@{@"type":@"viewport", @"zoom":@(_zoom), @"x":@(_offset.x), @"y":@(_offset.y)}];
            [self flush];
        }
        return;
    }
    CGPoint point = [[touches anyObject] locationInView:self];
    if (_foldTapped) {
        [self emit:@{@"type":@"toggle", @"id":@(_dragId)}];
    } else if (_disconnectPin >= 0) {
        if (hypot(point.x - _start.x, point.y - _start.y) < 8) {
            [self emit:@{@"type":@"disconnect", @"target":@(_dragId), @"pin":@(_disconnectPin)}];
        }
    } else if (_linking) {
        NSDictionary *target = [self nodeAt:[self world:point]];
        if (target && [target[@"id"] integerValue] != _linkSource) {
            CGPoint origin = [_positions[target[@"id"]] CGPointValue];
            CGPoint world = [self world:point];
            CGFloat localX = world.x - origin.x;
            CGFloat localY = world.y - origin.y;
            NSInteger pin = -1;
            if (localX >= -8 && localX < 3) {
                NSInteger index = (NSInteger)round((localY - 32) / 17);
                if (index >= 0 && index < [target[@"inputs"] integerValue] && fabs(localY - 32 - index * 17) < 9) pin = index;
            } else if ([target[@"expanded"] boolValue] && localX < 28) {
                NSInteger index = (NSInteger)round((localY - 37) / 25);
                NSArray *knobs = target[@"knobs"];
                if (index >= 0 && index < (NSInteger)knobs.count && fabs(localY - 37 - index * 25) < 11) pin = 100 + index;
            }
            if (pin >= 0) {
                [self emit:@{@"type":@"connect", @"source":@(_linkSource), @"target":target[@"id"], @"pin":@(pin), @"output":@(_linkOutput)}];
            }
        }
    } else if (_textEditing) {
        [self emit:@{@"type":@"edit", @"id":@(_dragId), @"index":@(_knobIndex)}];
    } else if (_knobDragging) {
        NSDictionary *node = [self nodeAt:[self world:_start]];
        NSArray *knobs = node[@"knobs"];
        if (_knobIndex >= 0 && _knobIndex < (NSInteger)knobs.count) {
            NSDictionary *knob = knobs[_knobIndex];
            CGFloat scaled = (point.x - _start.x) * (1 / _zoom);
            NSInteger value = (NSInteger)round(MIN([knob[@"max"] doubleValue], MAX([knob[@"min"] doubleValue], _originalKnob + scaled)));
            [self emit:@{@"type":@"knob", @"id":@(_dragId), @"index":@(_knobIndex), @"value":@(value)}];
        }
    } else if (_dragId > 0) {
        CGPoint position = [_positions[@(_dragId)] CGPointValue];
        if (hypot(point.x - _start.x, point.y - _start.y) > 5) {
            if (_dragSelection.count > 1) {
                NSMutableArray *positions = [NSMutableArray array];
                for (NSNumber *identifier in _dragSelection) {
                    CGPoint value = [_positions[identifier] CGPointValue];
                    [positions addObject:@{@"id":identifier, @"x":@((NSInteger)round(value.x)), @"y":@((NSInteger)round(value.y))}];
                }
                [self emit:@{@"type":@"move_many", @"positions":positions}];
            } else {
                [self emit:@{@"type":@"move", @"id":@(_dragId), @"x":@((NSInteger)round(position.x)), @"y":@((NSInteger)round(position.y))}];
            }
        } else {
            [_selected removeAllObjects];
            [_selected addObject:@(_dragId)];
            [self emit:@{@"type":@"select", @"id":@(_dragId)}];
        }
    } else if (_panning) {
        if (hypot(point.x - _start.x, point.y - _start.y) < 5) {
            [_selected removeAllObjects];
            [self emit:@{@"type":@"select", @"id":@0}];
        }
        [self emit:@{@"type":@"viewport", @"zoom":@(_zoom), @"x":@(_offset.x), @"y":@(_offset.y)}];
    }
    _dragId = -1;
    _knobIndex = -1;
    _textEditing = NO;
    _foldTapped = NO;
    _selectionTriggered = NO;
    _disconnectPin = -1;
    _linking = NO;
    _panning = NO;
    [_dragSelection removeAllObjects];
    [self setNeedsDisplay];
    [self flush];
}

- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event
{
    _dragId = -1;
    _knobIndex = -1;
    _textEditing = NO;
    _foldTapped = NO;
    _selectionTriggered = NO;
    _disconnectPin = -1;
    _linking = NO;
    _pinching = NO;
    _panning = NO;
    [_dragSelection removeAllObjects];
    [_events removeAllObjects];
    [self setNeedsDisplay];
}

@end
