#import "TGCollectionItemView.h"

@class TGUser;

@interface TGUserSubtitleCollectionItemView : TGCollectionItemView

- (void)setUser:(TGUser *)user subtitle:(NSString *)subtitle comment:(NSString *)comment showsDisclosure:(bool)showsDisclosure;

@end
