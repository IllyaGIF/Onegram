#import "TGArticleTable.h"

#import "TGArticleDocument.h"

static const NSInteger TGArticleTableMaximumRowCount = 100;
static const NSInteger TGArticleTableMaximumColumnCount = 20;

@interface TGArticleTableCell ()

@property (nonatomic, readwrite) NSInteger row;
@property (nonatomic, readwrite) NSInteger column;
@property (nonatomic, readwrite) NSInteger rowspan;
@property (nonatomic, readwrite) NSInteger colspan;

@end

@implementation TGArticleTableCell

- (instancetype)initWithContent:(TGArticleBlock *)content row:(NSInteger)row column:(NSInteger)column
{
    self = [super init];
    if (self != nil)
    {
        _content = content;
        _row = row;
        _column = column;
        _rowspan = 1;
        _colspan = 1;
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)decoder
{
    TGArticleBlock *content = [decoder decodeObjectForKey:@"content"];
    if (![content isKindOfClass:[TGArticleBlock class]])
        return nil;
    self = [self initWithContent:content row:[decoder decodeInt32ForKey:@"row"] column:[decoder decodeInt32ForKey:@"column"]];
    if (self != nil)
    {
        _rowspan = MAX(1, [decoder decodeInt32ForKey:@"rowspan"]);
        _colspan = MAX(1, [decoder decodeInt32ForKey:@"colspan"]);
        _verticalAlignment = (TGArticleTableVerticalAlignment)MAX(TGArticleTableVerticalAlignmentTop, MIN(TGArticleTableVerticalAlignmentBottom, [decoder decodeInt32ForKey:@"verticalAlignment"]));
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_content forKey:@"content"];
    [coder encodeInt32:(int32_t)_row forKey:@"row"];
    [coder encodeInt32:(int32_t)_column forKey:@"column"];
    [coder encodeInt32:(int32_t)_rowspan forKey:@"rowspan"];
    [coder encodeInt32:(int32_t)_colspan forKey:@"colspan"];
    [coder encodeInt32:(int32_t)_verticalAlignment forKey:@"verticalAlignment"];
}

- (id)copyWithZone:(NSZone *)__unused zone
{
    TGArticleTableCell *cell = [[TGArticleTableCell alloc] initWithContent:[_content copy] row:_row column:_column];
    cell.rowspan = _rowspan;
    cell.colspan = _colspan;
    cell.verticalAlignment = _verticalAlignment;
    return cell;
}

- (bool)isMerged
{
    return _rowspan > 1 || _colspan > 1;
}

- (bool)coversRow:(NSInteger)row
{
    return row >= _row && row < _row + _rowspan;
}

- (bool)coversColumn:(NSInteger)column
{
    return column >= _column && column < _column + _colspan;
}

@end

@interface TGArticleTable ()
{
    NSMutableArray *_cells;
}

@end

@implementation TGArticleTable

- (instancetype)initWithRowCount:(NSInteger)rowCount columnCount:(NSInteger)columnCount
{
    self = [super init];
    if (self != nil)
    {
        _rowCount = MAX(1, rowCount);
        _columnCount = MAX(1, columnCount);
        _bordered = true;
        _cells = [[NSMutableArray alloc] init];
        [self fillEmptyPositions];
        for (TGArticleTableCell *cell in _cells)
            cell.content.headerCell = cell.row == 0;
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)decoder
{
    self = [super init];
    if (self != nil)
    {
        _rowCount = MAX(1, MIN(TGArticleTableMaximumRowCount, [decoder decodeInt32ForKey:@"rowCount"]));
        _columnCount = MAX(1, MIN(TGArticleTableMaximumColumnCount, [decoder decodeInt32ForKey:@"columnCount"]));
        _bordered = [decoder decodeBoolForKey:@"bordered"];
        _compact = [decoder decodeBoolForKey:@"compact"];
        _cells = [[NSMutableArray alloc] init];
        NSArray *cells = [decoder decodeObjectForKey:@"cells"];
        if ([cells isKindOfClass:[NSArray class]])
        {
            for (id cell in cells)
            {
                if ([cell isKindOfClass:[TGArticleTableCell class]])
                    [_cells addObject:cell];
            }
        }
        [self fillEmptyPositions];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInt32:(int32_t)_rowCount forKey:@"rowCount"];
    [coder encodeInt32:(int32_t)_columnCount forKey:@"columnCount"];
    [coder encodeBool:_bordered forKey:@"bordered"];
    [coder encodeBool:_compact forKey:@"compact"];
    [coder encodeObject:_cells forKey:@"cells"];
}

- (id)copyWithZone:(NSZone *)__unused zone
{
    TGArticleTable *table = [[TGArticleTable alloc] init];
    table->_rowCount = _rowCount;
    table->_columnCount = _columnCount;
    table->_bordered = _bordered;
    table->_compact = _compact;
    table->_cells = [[NSMutableArray alloc] initWithArray:_cells copyItems:true];
    return table;
}

- (NSArray *)cells
{
    return [_cells copy];
}

- (TGArticleTableCell *)cellAtRow:(NSInteger)row column:(NSInteger)column
{
    for (TGArticleTableCell *cell in _cells)
    {
        if ([cell coversRow:row] && [cell coversColumn:column])
            return cell;
    }
    return nil;
}

- (TGArticleTableCell *)cellWithContent:(TGArticleBlock *)content
{
    for (TGArticleTableCell *cell in _cells)
    {
        if (cell.content == content)
            return cell;
    }
    return nil;
}

- (NSArray *)cellsInRowsOfCell:(TGArticleTableCell *)cell
{
    NSMutableArray *result = [[NSMutableArray alloc] init];
    for (TGArticleTableCell *otherCell in _cells)
    {
        if ([cell coversRow:otherCell.row])
            [result addObject:otherCell];
    }
    return result;
}

- (NSArray *)cellsInColumnsOfCell:(TGArticleTableCell *)cell
{
    NSMutableArray *result = [[NSMutableArray alloc] init];
    for (TGArticleTableCell *otherCell in _cells)
    {
        if ([cell coversColumn:otherCell.column])
            [result addObject:otherCell];
    }
    return result;
}

- (void)fillEmptyPositions
{
    for (NSInteger row = 0; row < _rowCount; row++)
    {
        for (NSInteger column = 0; column < _columnCount; column++)
        {
            if ([self cellAtRow:row column:column] == nil)
                [_cells addObject:[[TGArticleTableCell alloc] initWithContent:[TGArticleBlock blockWithKind:TGArticleBlockKindTableCell] row:row column:column]];
        }
    }
    [_cells sortUsingComparator:^NSComparisonResult(TGArticleTableCell *first, TGArticleTableCell *second)
    {
        NSInteger difference = first.row != second.row ? first.row - second.row : first.column - second.column;
        return difference < 0 ? NSOrderedAscending : (difference > 0 ? NSOrderedDescending : NSOrderedSame);
    }];
}

- (bool)canInsertRow
{
    return _rowCount < TGArticleTableMaximumRowCount;
}

- (bool)canInsertColumn
{
    return _columnCount < TGArticleTableMaximumColumnCount;
}

- (void)insertRowAtIndex:(NSInteger)index
{
    for (TGArticleTableCell *cell in _cells)
    {
        if (cell.row >= index)
            cell.row++;
        else if (cell.row + cell.rowspan > index)
            cell.rowspan++;
    }
    _rowCount++;
    [self fillEmptyPositions];
}

- (void)insertColumnAtIndex:(NSInteger)index
{
    NSMutableIndexSet *headerRows = [[NSMutableIndexSet alloc] init];
    for (NSInteger row = 0; row < _rowCount; row++)
    {
        if ([self cellAtRow:row column:MAX(0, index - 1)].content.headerCell)
            [headerRows addIndex:(NSUInteger)row];
    }
    for (TGArticleTableCell *cell in _cells)
    {
        if (cell.column >= index)
            cell.column++;
        else if (cell.column + cell.colspan > index)
            cell.colspan++;
    }
    _columnCount++;
    [self fillEmptyPositions];
    for (TGArticleTableCell *cell in _cells)
    {
        if (cell.column == index && [headerRows containsIndex:(NSUInteger)cell.row])
            cell.content.headerCell = true;
    }
}

- (void)deleteRowAtIndex:(NSInteger)index
{
    for (TGArticleTableCell *cell in [_cells copy])
    {
        if (cell.row > index)
            cell.row--;
        else if ([cell coversRow:index])
        {
            if (cell.rowspan == 1)
                [_cells removeObjectIdenticalTo:cell];
            else
                cell.rowspan--;
        }
    }
    _rowCount--;
}

- (void)deleteColumnAtIndex:(NSInteger)index
{
    for (TGArticleTableCell *cell in [_cells copy])
    {
        if (cell.column > index)
            cell.column--;
        else if ([cell coversColumn:index])
        {
            if (cell.colspan == 1)
                [_cells removeObjectIdenticalTo:cell];
            else
                cell.colspan--;
        }
    }
    _columnCount--;
}

- (void)deleteRowsOfCell:(TGArticleTableCell *)cell
{
    NSInteger row = cell.row;
    NSInteger rowspan = cell.rowspan;
    for (NSInteger index = 0; index < rowspan && _rowCount > 0; index++)
        [self deleteRowAtIndex:row];
    [self fillEmptyPositions];
}

- (void)deleteColumnsOfCell:(TGArticleTableCell *)cell
{
    NSInteger column = cell.column;
    NSInteger colspan = cell.colspan;
    for (NSInteger index = 0; index < colspan && _columnCount > 0; index++)
        [self deleteColumnAtIndex:column];
    [self fillEmptyPositions];
}

- (TGArticleTableCell *)cellToMergeWithCell:(TGArticleTableCell *)cell horizontally:(bool)horizontally
{
    for (TGArticleTableCell *otherCell in _cells)
    {
        if (horizontally && otherCell.row == cell.row && otherCell.rowspan == cell.rowspan && otherCell.column == cell.column + cell.colspan)
            return otherCell;
        if (!horizontally && otherCell.column == cell.column && otherCell.colspan == cell.colspan && otherCell.row == cell.row + cell.rowspan)
            return otherCell;
    }
    return nil;
}

- (TGArticleTableCell *)cellBeforeCell:(TGArticleTableCell *)cell horizontally:(bool)horizontally
{
    for (TGArticleTableCell *otherCell in _cells)
    {
        if ([self cellToMergeWithCell:otherCell horizontally:horizontally] == cell)
            return otherCell;
    }
    return nil;
}

- (bool)canMergeCell:(TGArticleTableCell *)cell horizontally:(bool)horizontally
{
    return [self cellToMergeWithCell:cell horizontally:horizontally] != nil || [self cellBeforeCell:cell horizontally:horizontally] != nil;
}

- (TGArticleTableCell *)mergeCell:(TGArticleTableCell *)cell horizontally:(bool)horizontally
{
    TGArticleTableCell *firstCell = cell;
    TGArticleTableCell *secondCell = [self cellToMergeWithCell:cell horizontally:horizontally];
    if (secondCell == nil)
    {
        firstCell = [self cellBeforeCell:cell horizontally:horizontally];
        secondCell = cell;
    }
    if (firstCell == nil)
        return cell;
    if (horizontally)
        firstCell.colspan += secondCell.colspan;
    else
        firstCell.rowspan += secondCell.rowspan;
    if ([secondCell.content hasVisibleText])
    {
        if ([firstCell.content hasVisibleText])
            [firstCell.content replaceCharactersInRange:NSMakeRange(firstCell.content.text.length, 0) withString:@"\n" format:nil];
        [firstCell.content appendContentOfBlock:secondCell.content];
    }
    [_cells removeObjectIdenticalTo:secondCell];
    return firstCell;
}

- (void)splitCell:(TGArticleTableCell *)cell
{
    NSInteger lastRow = cell.row + cell.rowspan;
    NSInteger lastColumn = cell.column + cell.colspan;
    cell.rowspan = 1;
    cell.colspan = 1;
    [self fillEmptyPositions];
    for (TGArticleTableCell *otherCell in _cells)
    {
        if (otherCell.row < cell.row || otherCell.row >= lastRow || otherCell.column < cell.column || otherCell.column >= lastColumn)
            continue;
        otherCell.content.headerCell = cell.content.headerCell;
        otherCell.content.alignment = cell.content.alignment;
        otherCell.verticalAlignment = cell.verticalAlignment;
    }
}

- (bool)hasVisibleText
{
    for (TGArticleTableCell *cell in _cells)
    {
        if ([cell.content hasVisibleText])
            return true;
    }
    return false;
}

- (NSArray *)plainRows
{
    NSMutableArray *rows = [[NSMutableArray alloc] initWithCapacity:(NSUInteger)_rowCount];
    for (NSInteger row = 0; row < _rowCount; row++)
    {
        TGArticleBlock *rowBlock = [TGArticleBlock blockWithKind:TGArticleBlockKindParagraph];
        for (TGArticleTableCell *cell in _cells)
        {
            if (cell.row != row)
                continue;
            if (rowBlock.text.length != 0)
                [rowBlock replaceCharactersInRange:NSMakeRange(rowBlock.text.length, 0) withString:@" " format:nil];
            [rowBlock appendContentOfBlock:cell.content];
        }
        [rows addObject:rowBlock];
    }
    return rows;
}

@end
