#import "TGCollectionItem.h"

@class TGOnegramDownloadItem;

@interface TGOnegramDownloadCollectionItem : TGCollectionItem

@property (nonatomic, strong, readonly) TGOnegramDownloadItem *downloadItem;
@property (nonatomic, copy) void (^pressed)(TGOnegramDownloadItem *downloadItem);
@property (nonatomic, copy) void (^longPressed)(TGOnegramDownloadItem *downloadItem);

- (instancetype)initWithDownloadItem:(TGOnegramDownloadItem *)downloadItem;
- (void)setDownloadItem:(TGOnegramDownloadItem *)downloadItem animated:(bool)animated;

@end
