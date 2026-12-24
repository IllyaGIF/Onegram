#import "TGBlockVariantCollectionItem.h"

@implementation TGBlockVariantCollectionItem

- (instancetype)initWithTitle:(NSString *)title variant:(NSString *)variant selected:(void (^)(void))selected {
    self = [super initWithTitle:title variant:variant action:NULL];
    if (self != nil) {
        _selected = [selected copy];
        self.deselectAutomatically = true;
    }
    return self;
}

- (void)itemSelected:(id)__unused actionTarget {
    if (_selected != nil && self.enabled)
        _selected();
}

@end
