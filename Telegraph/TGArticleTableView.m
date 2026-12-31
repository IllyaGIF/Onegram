#import "TGArticleTableView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGArticleBlockView.h"
#import "TGArticleDocument.h"
#import "TGArticleTable.h"
#import "TGPresentation.h"

static const CGFloat TGArticleTableInset = 15.0f;
static const CGFloat TGArticleTableHandleZone = 18.0f;
static const CGFloat TGArticleTableHandleLength = 30.0f;
static const CGFloat TGArticleTableHandleThickness = 14.0f;
static const CGFloat TGArticleTableHandleTouchOutset = 8.0f;
static const CGFloat TGArticleTableMinimumColumnWidth = 88.0f;
static const CGFloat TGArticleTableMinimumCompactColumnWidth = 60.0f;

@interface TGArticleTableHandleButton : UIButton

@end

@implementation TGArticleTableHandleButton

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)__unused event
{
    return CGRectContainsPoint(CGRectInset(self.bounds, -TGArticleTableHandleTouchOutset, -TGArticleTableHandleTouchOutset), point);
}

@end

@interface TGArticleTableGridView : UIView

@property (nonatomic, strong) NSArray *cellFrames;
@property (nonatomic, strong) NSArray *headerFrames;
@property (nonatomic) bool bordered;
@property (nonatomic, strong) UIColor *lineColor;
@property (nonatomic, strong) UIColor *headerColor;

@end

@implementation TGArticleTableGridView

- (void)drawRect:(CGRect)__unused rect
{
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, self.headerColor.CGColor);
    for (NSValue *frame in self.headerFrames)
        CGContextFillRect(context, [frame CGRectValue]);
    if (!self.bordered)
        return;
    CGFloat lineWidth = TGScreenPixel;
    CGContextSetStrokeColorWithColor(context, self.lineColor.CGColor);
    CGContextSetLineWidth(context, lineWidth);
    for (NSValue *frame in self.cellFrames)
    {
        CGRect cellFrame = [frame CGRectValue];
        cellFrame.size.width += lineWidth;
        cellFrame.size.height += lineWidth;
        CGContextStrokeRect(context, CGRectInset(cellFrame, lineWidth / 2.0f, lineWidth / 2.0f));
    }
}

@end

@interface TGArticleTableView ()
{
    TGPresentation *_presentation;
    TGArticleTable *_table;
    TGArticleBlock *_focusedContent;
    NSMutableArray *_cellViews;
    UIScrollView *_scrollView;
    TGArticleTableGridView *_gridView;
    TGArticleTableHandleButton *_columnHandle;
    TGArticleTableHandleButton *_rowHandle;
}

@end

@implementation TGArticleTableView

- (instancetype)initWithPresentation:(TGPresentation *)presentation
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _presentation = presentation;
        _cellViews = [[NSMutableArray alloc] init];
        TGPresentationPallete *pallete = presentation.pallete;

        _scrollView = [[UIScrollView alloc] init];
        _scrollView.scrollsToTop = false;
        _scrollView.showsVerticalScrollIndicator = false;
        [self addSubview:_scrollView];

        _gridView = [[TGArticleTableGridView alloc] init];
        _gridView.backgroundColor = [UIColor clearColor];
        _gridView.opaque = false;
        _gridView.userInteractionEnabled = false;
        _gridView.contentMode = UIViewContentModeRedraw;
        _gridView.lineColor = [pallete.secondaryTextColor colorWithAlphaComponent:0.6f];
        _gridView.headerColor = [pallete.secondaryTextColor colorWithAlphaComponent:0.15f];
        [_scrollView addSubview:_gridView];

        _columnHandle = [self handleWithSize:CGSizeMake(TGArticleTableHandleLength, TGArticleTableHandleThickness) action:@selector(columnHandleTapped)];
        _rowHandle = [self handleWithSize:CGSizeMake(TGArticleTableHandleThickness, TGArticleTableHandleLength) action:@selector(rowHandleTapped)];
    }
    return self;
}

- (TGArticleTableHandleButton *)handleWithSize:(CGSize)size action:(SEL)action
{
    TGArticleTableHandleButton *button = [TGArticleTableHandleButton buttonWithType:UIButtonTypeCustom];
    button.frame = CGRectMake(0.0f, 0.0f, size.width, size.height);
    [button setImage:[self handleImageWithSize:size] forState:UIControlStateNormal];
    button.accessibilityLabel = TGLocalized(@"ArticleEditor.Table");
    button.hidden = true;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [_scrollView addSubview:button];
    return button;
}

- (UIImage *)handleImageWithSize:(CGSize)size
{
    TGPresentationPallete *pallete = _presentation.pallete;
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, pallete.accentColor.CGColor);
    CGContextAddPath(context, [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0.0f, 0.0f, size.width, size.height) cornerRadius:MIN(size.width, size.height) / 2.0f].CGPath);
    CGContextFillPath(context);
    CGContextSetFillColorWithColor(context, pallete.accentContrastColor.CGColor);
    bool horizontal = size.width > size.height;
    for (NSInteger index = -1; index <= 1; index++)
    {
        CGFloat x = size.width / 2.0f + (horizontal ? 6.0f * index : 0.0f);
        CGFloat y = size.height / 2.0f + (horizontal ? 0.0f : 6.0f * index);
        CGContextFillEllipseInRect(context, CGRectMake(x - 1.5f, y - 1.5f, 3.0f, 3.0f));
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (void)columnHandleTapped
{
    if (self.columnHandlePressed != nil && _focusedContent != nil)
        self.columnHandlePressed(_focusedContent);
}

- (void)rowHandleTapped
{
    if (self.rowHandlePressed != nil && _focusedContent != nil)
        self.rowHandlePressed(_focusedContent);
}

- (TGArticleBlockView *)viewForContent:(TGArticleBlock *)content
{
    for (TGArticleBlockView *cellView in _cellViews)
    {
        if (cellView.block == content)
            return cellView;
    }
    return nil;
}

- (void)updateWithTable:(TGArticleTable *)table
{
    _table = table;
    NSMutableArray *removedViews = [[NSMutableArray alloc] initWithArray:_cellViews];
    NSMutableArray *updatedViews = [[NSMutableArray alloc] init];
    for (TGArticleTableCell *cell in table.cells)
    {
        TGArticleBlockView *cellView = [self viewForContent:cell.content];
        if (cellView == nil)
        {
            cellView = [[TGArticleBlockView alloc] initWithBlock:cell.content presentation:_presentation];
            cellView.delegate = self.cellDelegate;
            [_scrollView insertSubview:cellView aboveSubview:_gridView];
        }
        [cellView reloadTextIfNeeded];
        [cellView updateContentWithNumber:0 placeholder:nil];
        [removedViews removeObjectIdenticalTo:cellView];
        [updatedViews addObject:cellView];
    }
    _cellViews = updatedViews;
    for (TGArticleBlockView *cellView in removedViews)
    {
        cellView.delegate = nil;
        [cellView removeFromSuperview];
    }
}

- (void)setFocusedContent:(TGArticleBlock *)content
{
    _focusedContent = [self viewForContent:content] == nil ? nil : content;
    [self layoutHandles];
}

- (void)layoutHandles
{
    TGArticleTableCell *cell = [_table cellWithContent:_focusedContent];
    NSUInteger index = cell == nil ? NSNotFound : [_table.cells indexOfObjectIdenticalTo:cell];
    bool visible = index != NSNotFound && index < _gridView.cellFrames.count;
    _columnHandle.hidden = !visible;
    _rowHandle.hidden = !visible;
    if (!visible)
        return;
    CGRect cellFrame = CGRectOffset([_gridView.cellFrames[index] CGRectValue], _gridView.frame.origin.x, _gridView.frame.origin.y);
    _columnHandle.frame = CGRectMake(CGFloor(CGRectGetMidX(cellFrame) - TGArticleTableHandleLength / 2.0f), 1.0f, TGArticleTableHandleLength, TGArticleTableHandleThickness);
    _rowHandle.frame = CGRectMake(1.0f, CGFloor(CGRectGetMidY(cellFrame) - TGArticleTableHandleLength / 2.0f), TGArticleTableHandleThickness, TGArticleTableHandleLength);
    [_scrollView bringSubviewToFront:_columnHandle];
    [_scrollView bringSubviewToFront:_rowHandle];
}

- (void)scrollToContent:(TGArticleBlock *)content
{
    TGArticleBlockView *cellView = [self viewForContent:content];
    if (cellView != nil)
        [_scrollView scrollRectToVisible:cellView.frame animated:false];
}

- (CGFloat)layoutForWidth:(CGFloat)width
{
    if (_table == nil)
        return 0.0f;
    NSInteger rowCount = _table.rowCount;
    NSInteger columnCount = _table.columnCount;
    CGFloat availableWidth = width - TGArticleTableHandleZone - TGArticleTableInset;
    CGFloat minimumWidth = _table.compact ? TGArticleTableMinimumCompactColumnWidth : TGArticleTableMinimumColumnWidth;
    CGFloat columnWidth = MAX(minimumWidth, CGFloor(availableWidth / columnCount));

    NSArray *cells = _table.cells;
    NSMutableArray *contentHeights = [[NSMutableArray alloc] initWithCapacity:cells.count];
    NSMutableArray *rowHeights = [[NSMutableArray alloc] init];
    for (NSInteger row = 0; row < rowCount; row++)
        [rowHeights addObject:@0.0f];
    for (NSUInteger index = 0; index < cells.count; index++)
    {
        TGArticleTableCell *cell = cells[index];
        CGFloat height = [(TGArticleBlockView *)_cellViews[index] layoutForWidth:columnWidth * cell.colspan];
        [contentHeights addObject:@(height)];
        if (cell.rowspan == 1)
            rowHeights[(NSUInteger)cell.row] = @(MAX(height, [rowHeights[(NSUInteger)cell.row] floatValue]));
    }
    for (NSUInteger index = 0; index < cells.count; index++)
    {
        TGArticleTableCell *cell = cells[index];
        if (cell.rowspan == 1)
            continue;
        CGFloat height = [self heightOfRowsFrom:cell.row count:cell.rowspan inHeights:rowHeights];
        NSUInteger lastRow = (NSUInteger)MIN(rowCount, cell.row + cell.rowspan) - 1;
        CGFloat missingHeight = [contentHeights[index] floatValue] - height;
        if (missingHeight > 0.0f)
            rowHeights[lastRow] = @([rowHeights[lastRow] floatValue] + missingHeight);
    }

    NSMutableArray *cellFrames = [[NSMutableArray alloc] initWithCapacity:cells.count];
    NSMutableArray *headerFrames = [[NSMutableArray alloc] init];
    for (NSUInteger index = 0; index < cells.count; index++)
    {
        TGArticleTableCell *cell = cells[index];
        CGRect frame = CGRectMake(columnWidth * cell.column, [self heightOfRowsFrom:0 count:cell.row inHeights:rowHeights], columnWidth * cell.colspan, [self heightOfRowsFrom:cell.row count:cell.rowspan inHeights:rowHeights]);
        [cellFrames addObject:[NSValue valueWithCGRect:frame]];
        if (cell.content.headerCell)
            [headerFrames addObject:[NSValue valueWithCGRect:frame]];
        CGFloat contentHeight = [contentHeights[index] floatValue];
        CGFloat contentOffset = 0.0f;
        if (cell.verticalAlignment == TGArticleTableVerticalAlignmentMiddle)
            contentOffset = CGFloor((frame.size.height - contentHeight) / 2.0f);
        else if (cell.verticalAlignment == TGArticleTableVerticalAlignmentBottom)
            contentOffset = frame.size.height - contentHeight;
        ((UIView *)_cellViews[index]).frame = CGRectMake(TGArticleTableHandleZone + frame.origin.x, TGArticleTableHandleZone + frame.origin.y + contentOffset, frame.size.width, contentHeight);
    }

    CGFloat tableWidth = columnWidth * columnCount;
    CGFloat tableHeight = [self heightOfRowsFrom:0 count:rowCount inHeights:rowHeights];
    _gridView.cellFrames = cellFrames;
    _gridView.headerFrames = headerFrames;
    _gridView.bordered = _table.bordered;
    _gridView.frame = CGRectMake(TGArticleTableHandleZone, TGArticleTableHandleZone, tableWidth + 1.0f, tableHeight + 1.0f);
    [_gridView setNeedsDisplay];
    CGFloat height = TGArticleTableHandleZone + tableHeight + 1.0f;
    _scrollView.frame = CGRectMake(0.0f, 0.0f, width, height);
    _scrollView.contentSize = CGSizeMake(TGArticleTableHandleZone + tableWidth + TGArticleTableInset, height);
    [self layoutHandles];
    return height;
}

- (CGFloat)heightOfRowsFrom:(NSInteger)row count:(NSInteger)count inHeights:(NSArray *)heights
{
    CGFloat height = 0.0f;
    for (NSInteger index = row; index < MIN(row + count, (NSInteger)heights.count); index++)
        height += [heights[(NSUInteger)index] floatValue];
    return height;
}

@end
