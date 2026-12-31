#import <Foundation/Foundation.h>

@class TGArticleBlock;

typedef enum {
    TGArticleTableVerticalAlignmentTop = 0,
    TGArticleTableVerticalAlignmentMiddle = 1,
    TGArticleTableVerticalAlignmentBottom = 2
} TGArticleTableVerticalAlignment;

@interface TGArticleTableCell : NSObject <NSCoding, NSCopying>

@property (nonatomic, strong, readonly) TGArticleBlock *content;
@property (nonatomic) TGArticleTableVerticalAlignment verticalAlignment;
@property (nonatomic, readonly) NSInteger row;
@property (nonatomic, readonly) NSInteger column;
@property (nonatomic, readonly) NSInteger rowspan;
@property (nonatomic, readonly) NSInteger colspan;

- (bool)isMerged;

@end

@interface TGArticleTable : NSObject <NSCoding, NSCopying>

@property (nonatomic, readonly) NSInteger rowCount;
@property (nonatomic, readonly) NSInteger columnCount;
@property (nonatomic, strong, readonly) NSArray *cells;
@property (nonatomic) bool bordered;
@property (nonatomic) bool compact;

- (instancetype)initWithRowCount:(NSInteger)rowCount columnCount:(NSInteger)columnCount;

- (TGArticleTableCell *)cellAtRow:(NSInteger)row column:(NSInteger)column;
- (TGArticleTableCell *)cellWithContent:(TGArticleBlock *)content;
- (NSArray *)cellsInRowsOfCell:(TGArticleTableCell *)cell;
- (NSArray *)cellsInColumnsOfCell:(TGArticleTableCell *)cell;

- (bool)canInsertRow;
- (bool)canInsertColumn;
- (void)insertRowAtIndex:(NSInteger)index;
- (void)insertColumnAtIndex:(NSInteger)index;
- (void)deleteRowsOfCell:(TGArticleTableCell *)cell;
- (void)deleteColumnsOfCell:(TGArticleTableCell *)cell;

- (bool)canMergeCell:(TGArticleTableCell *)cell horizontally:(bool)horizontally;
- (TGArticleTableCell *)mergeCell:(TGArticleTableCell *)cell horizontally:(bool)horizontally;
- (void)splitCell:(TGArticleTableCell *)cell;

- (bool)hasVisibleText;
- (NSArray *)plainRows;

@end
