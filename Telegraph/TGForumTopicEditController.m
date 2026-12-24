#import "TGForumTopicEditController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGForumTopicSignals.h"
#import "TGPeerAppearanceSignals.h"
#import "TGCustomEmojiPickerController.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGUsernameCollectionItem.h"
#import "TGBlockVariantCollectionItem.h"
#import "TGPeerColorPickerCollectionItem.h"

static const NSUInteger TGForumTopicTitleMaxLength = 128;

@interface TGForumTopicEditController () {
    bool _isNew;
    int32_t _iconColor;
    int64_t _iconEmojiId;
    
    TGUsernameCollectionItem *_titleItem;
    TGPeerColorPickerCollectionItem *_colorItem;
    TGBlockVariantCollectionItem *_iconItem;
    UIBarButtonItem *_doneItem;
}

@end

@implementation TGForumTopicEditController

- (instancetype)initWithTitle:(NSString *)title iconColor:(int32_t)iconColor iconEmojiId:(int64_t)iconEmojiId isNew:(bool)isNew {
    self = [super init];
    if (self != nil) {
        _isNew = isNew;
        _iconColor = iconColor;
        _iconEmojiId = iconEmojiId;
        
        self.title = TGLocalized(isNew ? @"ForumTopic.NewTitle" : @"ForumTopic.EditTitle");
        
        _doneItem = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(isNew ? @"ForumTopic.Create" : @"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)];
        _doneItem.enabled = title.length != 0;
        [self setRightBarButtonItem:_doneItem];
        
        __weak TGForumTopicEditController *weakSelf = self;
        _titleItem = [[TGUsernameCollectionItem alloc] init];
        _titleItem.placeholder = TGLocalized(@"ForumTopic.TitlePlaceholder");
        _titleItem.username = title;
        _titleItem.usernameValid = true;
        _titleItem.clearable = true;
        _titleItem.autocapitalizationType = UITextAutocapitalizationTypeSentences;
        _titleItem.returnKeyType = UIReturnKeyDone;
        _titleItem.shouldChangeText = ^bool(NSString *text) {
            return text.length <= TGForumTopicTitleMaxLength;
        };
        _titleItem.usernameChanged = ^(NSString *text) {
            __strong TGForumTopicEditController *strongSelf = weakSelf;
            if (strongSelf != nil)
                strongSelf->_doneItem.enabled = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length != 0;
        };
        _titleItem.returnPressed = ^(__unused TGUsernameCollectionItem *item) {
            [weakSelf donePressed];
        };
        
        TGCollectionMenuSection *titleSection = [[TGCollectionMenuSection alloc] initWithItems:@[[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"ForumTopic.TitleHeader")], _titleItem]];
        titleSection.insets = UIEdgeInsetsMake(32.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:titleSection];
        
        NSMutableArray *iconItems = [[NSMutableArray alloc] init];
        [iconItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"ForumTopic.IconHeader")]];
        if (isNew) {
            NSMutableArray *options = [[NSMutableArray alloc] init];
            for (NSNumber *color in [TGForumTopicSignals iconColors]) {
                [options addObject:[[TGPeerColorOption alloc] initWithColorId:[color intValue] hidden:false colors:@[color] darkColors:nil channelMinLevel:0 groupMinLevel:0]];
            }
            _colorItem = [[TGPeerColorPickerCollectionItem alloc] init];
            _colorItem.options = options;
            _colorItem.selectedColorId = iconColor;
            _colorItem.optionSelected = ^(TGPeerColorOption *option) {
                __strong TGForumTopicEditController *strongSelf = weakSelf;
                if (strongSelf == nil)
                    return;
                strongSelf->_iconColor = option.colorId;
                strongSelf->_colorItem.selectedColorId = option.colorId;
            };
            [iconItems addObject:_colorItem];
        }
        _iconItem = [[TGBlockVariantCollectionItem alloc] initWithTitle:TGLocalized(@"ForumTopic.Emoji") variant:@"" selected:^{
            [weakSelf _pickIcon];
        }];
        [iconItems addObject:_iconItem];
        [iconItems addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(isNew ? @"ForumTopic.IconHelpNew" : @"ForumTopic.IconHelp")]];
        TGCollectionMenuSection *iconSection = [[TGCollectionMenuSection alloc] initWithItems:iconItems];
        iconSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 32.0f, 0.0f);
        [self.menuSections addSection:iconSection];
        
        [self _updateIconVariant];
    }
    return self;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    
    if (_isNew && _titleItem.username.length == 0)
        [_titleItem becomeFirstResponder];
}

- (void)_updateIconVariant {
    _iconItem.variant = TGLocalized(_iconEmojiId != 0 ? @"PeerAppearance.EmojiSet" : @"PeerAppearance.EmojiNone");
}

- (void)_pickIcon {
    [self.view endEditing:true];
    TGCustomEmojiPickerController *controller = [[TGCustomEmojiPickerController alloc] initWithTitle:TGLocalized(@"ForumTopic.Emoji") removeTitle:_iconEmojiId != 0 ? TGLocalized(@"PeerAppearance.EmojiRemove") : nil featuredTitle:TGLocalized(@"ForumTopic.DefaultIcons") featuredDocumentIds:[[TGForumTopicSignals defaultIconDocumentIds] catch:^SSignal *(__unused id error) {
        return [SSignal single:@[]];
    }]];
    __weak TGForumTopicEditController *weakSelf = self;
    controller.completion = ^(int64_t documentId) {
        __strong TGForumTopicEditController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_iconEmojiId = documentId;
        [strongSelf _updateIconVariant];
        [strongSelf.navigationController popToViewController:strongSelf animated:true];
    };
    [self.navigationController pushViewController:controller animated:true];
}

- (void)donePressed {
    NSString *title = [_titleItem.username stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (title.length == 0)
        return;
    [self.view endEditing:true];
    if (_completion != nil)
        _completion(title, _iconColor, _iconEmojiId);
}

@end
