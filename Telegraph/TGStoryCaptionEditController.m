#import "TGStoryCaptionEditController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGCustomAlertView.h"
#import "TGFormattedInputItem.h"
#import "TGStoriesSignals.h"
#import "TGStoryItem.h"

@interface TGStoryCaptionEditController ()
{
    TGStoryItem *_story;
    TGFormattedInputItem *_captionItem;
    TGProgressWindow *_progressWindow;
    SMetaDisposable *_saveDisposable;
}

@end

@implementation TGStoryCaptionEditController

- (instancetype)initWithStory:(TGStoryItem *)story
{
    self = [super init];
    if (self != nil)
    {
        _story = story;
        _saveDisposable = [[SMetaDisposable alloc] init];
        [self setTitleText:TGLocalized(@"OnegramStories.EditCaption")];
        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)] animated:false];
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)] animated:false];
        
        _captionItem = [[TGFormattedInputItem alloc] init];
        _captionItem.placeholder = TGLocalized(@"OnegramStories.CaptionPlaceholder");
        _captionItem.maxLength = TGStoryCaptionMaxLength;
        [_captionItem setText:story.caption ?: @"" entities:story.captionEntities];
        __weak TGStoryCaptionEditController *weakSelf = self;
        _captionItem.heightChanged = ^
        {
            __strong TGStoryCaptionEditController *strongSelf = weakSelf;
            [strongSelf.collectionLayout invalidateLayout];
            [strongSelf.collectionView layoutSubviews];
        };
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:@[_captionItem]];
        section.insets = UIEdgeInsetsMake(32.0f, 0.0f, 32.0f, 0.0f);
        [self.menuSections addSection:section];
    }
    return self;
}

- (void)dealloc
{
    [_saveDisposable dispose];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    [_captionItem becomeFirstResponder];
}

- (void)finishWithChange:(bool)changed
{
    [self.view endEditing:true];
    void (^completion)(bool) = _completion;
    _completion = nil;
    if (completion != nil)
        completion(changed);
}

- (void)cancelPressed
{
    [_saveDisposable setDisposable:nil];
    [self finishWithChange:false];
}

- (void)donePressed
{
    if (_progressWindow != nil)
        return;
    if (!_captionItem.edited)
    {
        [self finishWithChange:false];
        return;
    }
    _progressWindow = [[TGProgressWindow alloc] init];
    [_progressWindow showWithDelay:0.1];
    __weak TGStoryCaptionEditController *weakSelf = self;
    [_saveDisposable setDisposable:[[[TGStoriesSignals editCaption:_captionItem.text entities:_captionItem.entities storyId:_story.storyId peerId:_story.peerId] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
    {
        __strong TGStoryCaptionEditController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf->_progressWindow dismiss:true];
        strongSelf->_progressWindow = nil;
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramStories.ActionFailed") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:^
    {
        __strong TGStoryCaptionEditController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf->_progressWindow dismissWithSuccess];
        strongSelf->_progressWindow = nil;
        [strongSelf finishWithChange:true];
    }]];
}

@end
