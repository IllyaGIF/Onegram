#import <UIKit/UIKit.h>

#import "TGCollectionMenuView.h"

@class TGCollectionMenuController;

@interface TGMaterialFormView : UIView <TGCollectionMenuViewHost>

+ (bool)available;

- (instancetype)initWithController:(TGCollectionMenuController *)controller collectionView:(TGCollectionMenuView *)collectionView;

- (void)setEditing:(bool)editing;
- (void)updatePresentation;
- (void)invalidate;

@end
