#import "TGStarGiftCollectionTitleController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGUsernameCollectionItem.h"

static const NSUInteger TGStarGiftCollectionTitleMaxLength = 12;

@interface TGStarGiftCollectionTitleController ()
{
    TGUsernameCollectionItem *_titleItem;
    UIBarButtonItem *_doneItem;
}

@end

@implementation TGStarGiftCollectionTitleController

- (instancetype)initWithTitle:(NSString *)title isNew:(bool)isNew
{
    self = [super init];
    if (self != nil)
    {
        self.title = TGLocalized(isNew ? @"GiftCollections.NewTitle" : @"GiftCollections.RenameTitle");
        
        _doneItem = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(isNew ? @"GiftCollections.Create" : @"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)];
        _doneItem.enabled = title.length != 0;
        [self setRightBarButtonItem:_doneItem];
        
        __weak TGStarGiftCollectionTitleController *weakSelf = self;
        _titleItem = [[TGUsernameCollectionItem alloc] init];
        _titleItem.placeholder = TGLocalized(@"GiftCollections.TitlePlaceholder");
        _titleItem.username = title;
        _titleItem.usernameValid = true;
        _titleItem.clearable = true;
        _titleItem.autocapitalizationType = UITextAutocapitalizationTypeSentences;
        _titleItem.returnKeyType = UIReturnKeyDone;
        _titleItem.shouldChangeText = ^bool(NSString *text)
        {
            return text.length <= TGStarGiftCollectionTitleMaxLength;
        };
        _titleItem.usernameChanged = ^(NSString *text)
        {
            __strong TGStarGiftCollectionTitleController *strongSelf = weakSelf;
            if (strongSelf != nil)
                strongSelf->_doneItem.enabled = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length != 0;
        };
        _titleItem.returnPressed = ^(__unused TGUsernameCollectionItem *item)
        {
            [weakSelf donePressed];
        };
        
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:@[
            [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"GiftCollections.TitleHeader")],
            _titleItem,
            [[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"GiftCollections.TitleHelp")]
        ]];
        section.insets = UIEdgeInsetsMake(32.0f, 0.0f, 32.0f, 0.0f);
        [self.menuSections addSection:section];
    }
    return self;
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    [_titleItem becomeFirstResponder];
}

- (void)donePressed
{
    NSString *title = [_titleItem.username stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (title.length == 0)
        return;
    [self.view endEditing:true];
    if (_completion != nil)
        _completion(title);
}

@end
