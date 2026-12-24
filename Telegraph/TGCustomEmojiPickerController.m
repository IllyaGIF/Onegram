#import "TGCustomEmojiPickerController.h"

#import "TGCustomEmojiKeyboardView.h"
#import "TGCustomEmojiSignals.h"
#import "TGCustomEmojiThumbnail.h"
#import "TGPresentation.h"

@interface TGCustomEmojiPickerController () {
    NSString *_featuredTitle;
    SSignal *_featuredDocumentIds;
    SMetaDisposable *_featuredDisposable;
    TGCustomEmojiKeyboardView *_keyboardView;
}

@end

@implementation TGCustomEmojiPickerController

- (instancetype)initWithTitle:(NSString *)title removeTitle:(NSString *)removeTitle featuredTitle:(NSString *)featuredTitle featuredDocumentIds:(SSignal *)featuredDocumentIds {
    self = [super init];
    if (self != nil) {
        self.title = title;
        _featuredTitle = featuredTitle;
        _featuredDocumentIds = featuredDocumentIds;
        _featuredDisposable = [[SMetaDisposable alloc] init];
        
        if (removeTitle.length != 0)
            [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:removeTitle style:UIBarButtonItemStylePlain target:self action:@selector(removePressed)]];
    }
    return self;
}

- (void)dealloc {
    [_featuredDisposable dispose];
}

- (void)loadView {
    [super loadView];
    
    TGPresentation *presentation = TGPresentation.current;
    self.view.backgroundColor = presentation.pallete.backgroundColor;
    
    _keyboardView = [[TGCustomEmojiKeyboardView alloc] initWithFrame:self.view.bounds];
    _keyboardView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _keyboardView.hidesHint = true;
    _keyboardView.presentation = presentation;
    _keyboardView.featuredTitle = _featuredTitle;
    __weak TGCustomEmojiPickerController *weakSelf = self;
    _keyboardView.itemSelected = ^(TGCustomEmojiItem *item, __unused UIImage *image) {
        __strong TGCustomEmojiPickerController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf _complete:item.documentId];
    };
    [self.view addSubview:_keyboardView];
    
    [self controllerInsetUpdated:UIEdgeInsetsZero];
    [_keyboardView loadIfNeeded];
    
    if (_featuredDocumentIds != nil) {
        [_featuredDisposable setDisposable:[[_featuredDocumentIds deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *documentIds) {
            __strong TGCustomEmojiPickerController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf _loadFeatured:documentIds];
        }]];
    }
}

- (void)_loadFeatured:(NSArray *)documentIds {
    NSMutableDictionary *uris = [[NSMutableDictionary alloc] init];
    __block NSUInteger remaining = documentIds.count;
    __weak TGCustomEmojiPickerController *weakSelf = self;
    for (NSNumber *documentId in documentIds) {
        TGCustomEmojiLoadThumbnail([documentId longLongValue], ^(NSString *thumbnailUri) {
            TGDispatchOnMainThread(^{
                if (thumbnailUri.length != 0)
                    uris[documentId] = thumbnailUri;
                remaining--;
                if (remaining != 0)
                    return;
                __strong TGCustomEmojiPickerController *strongSelf = weakSelf;
                if (strongSelf == nil)
                    return;
                NSMutableArray *items = [[NSMutableArray alloc] init];
                for (NSNumber *featuredId in documentIds) {
                    NSString *uri = uris[featuredId];
                    if (uri != nil)
                        [items addObject:[[TGCustomEmojiItem alloc] initWithDocumentId:[featuredId longLongValue] alt:@"" thumbnailUri:uri]];
                }
                strongSelf->_keyboardView.featuredItems = items;
            });
        });
    }
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset {
    [super controllerInsetUpdated:previousInset];
    
    _keyboardView.contentInset = self.controllerInset;
}

- (void)removePressed {
    [self _complete:0];
}

- (void)_complete:(int64_t)documentId {
    if (_completion != nil)
        _completion(documentId);
}

@end
