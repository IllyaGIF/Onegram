#import <UIKit/UIKit.h>

#import "TGCollectionMenuView.h"

@class TGCollectionMenuController;
@class TGPresentationPallete;

@interface TGMaterialFormView : UIView <TGCollectionMenuViewHost>

+ (bool)available;

- (instancetype)initWithController:(TGCollectionMenuController *)controller collectionView:(TGCollectionMenuView *)collectionView;

- (void)setEditing:(bool)editing;
- (void)updatePresentation;
- (TGPresentationPallete *)contentPallete;
- (bool)displaysProfileHeader;
- (void)invalidate;

@end
