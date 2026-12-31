#import "TGCollectionItem.h"

@interface TGOnegramInterfacePreviewCollectionItem : TGCollectionItem

@property (nonatomic, copy) void (^heightChanged)(void);

- (void)refresh;

@end

@interface TGOnegramChatListPreviewCollectionItem : TGOnegramInterfacePreviewCollectionItem

@end

@interface TGOnegramFolderTabsPreviewCollectionItem : TGOnegramInterfacePreviewCollectionItem

+ (bool)hasContent;

@end
