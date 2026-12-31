#import <UIKit/UIKit.h>
#import "../submodules/LegacyComponents/LegacyComponents/TGFont.h"

#ifdef __cplusplus
extern "C" {
#endif

UIFont *TGCollectionItemDescriptionFont(void);
UILabel *TGCollectionItemDescriptionLabel(void);
CGFloat TGCollectionItemDescriptionTextHeight(NSString *text, CGFloat width);
CGFloat TGCollectionItemDescriptionHorizontalInset(void);
UIEdgeInsets TGCollectionItemContentInset(UIEdgeInsets safeAreaInset);
CGFloat TGCollectionItemSwitchDescriptionWidth(CGFloat contentWidth);
CGFloat TGCollectionItemVariantDescriptionWidth(CGFloat contentWidth, bool hasIcon, bool besideArrow);
UIFont *TGCollectionItemTitleFont(void);
CGFloat TGCollectionItemTitleHeight(NSString *title, CGFloat width);
CGFloat TGCollectionItemVariantTitleWidth(NSString *title, NSString *variant, CGFloat availableWidth);
CGFloat TGCollectionItemSwitchHeightWithDescription(NSString *title, NSString *text, CGFloat contentWidth);
CGFloat TGCollectionItemVariantHeightWithDescription(NSString *title, NSString *variant, NSString *text, CGFloat contentWidth, bool hasIcon, bool hasArrow);
CGFloat TGCollectionItemDescriptionContentWidth(CGSize containerSize, UIEdgeInsets safeAreaInset, bool transparent);

#ifdef __cplusplus
}
#endif

#define TGCollectionItemDescriptionTitleTop OGInterfaceMetric(11.0f)
#define TGCollectionItemDescriptionTitleHeight OGInterfaceMetric(22.0f)
#define TGCollectionItemDescriptionSpacing OGInterfaceMetric(2.0f)
#define TGCollectionItemDescriptionBottom OGInterfaceMetric(11.0f)
#define TGCollectionItemDescriptionVariantTop OGInterfaceMetric(36.0f)
