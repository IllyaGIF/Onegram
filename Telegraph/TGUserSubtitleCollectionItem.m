#import "TGUserSubtitleCollectionItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGUserSubtitleCollectionItemView.h"

@implementation TGUserSubtitleCollectionItem


- (bool)scalesWithInterface
{
    return false;
}
- (instancetype)initWithUser:(TGUser *)user subtitle:(NSString *)subtitle selected:(void (^)(TGUserSubtitleCollectionItem *))selected {
    self = [super init];
    if (self != nil) {
        _user = user;
        _subtitle = subtitle;
        _selected = [selected copy];
        self.deselectAutomatically = true;
        self.selectable = selected != nil;
        self.highlightable = selected != nil;
    }
    return self;
}

- (Class)itemViewClass {
    return [TGUserSubtitleCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize {
    if (_comment.length == 0)
        return CGSizeMake(containerSize.width, 58.0f);
    CGFloat textWidth = containerSize.width - 15.0f - 40.0f - 14.0f - 32.0f;
    CGSize commentSize = [_comment sizeWithFont:TGSystemFontOfSize(14.0f) constrainedToSize:CGSizeMake(textWidth, 60.0f) lineBreakMode:NSLineBreakByWordWrapping];
    return CGSizeMake(containerSize.width, 58.0f + CGCeil(commentSize.height) + 4.0f);
}

- (void)bindView:(TGCollectionItemView *)view {
    [super bindView:view];
    
    [(TGUserSubtitleCollectionItemView *)view setUser:_user subtitle:_subtitle comment:_comment showsDisclosure:_showsDisclosure];
}

- (void)itemSelected:(id)__unused actionTarget {
    if (_selected != nil)
        _selected(self);
}

@end
