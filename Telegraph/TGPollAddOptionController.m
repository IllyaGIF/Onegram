#import "TGPollAddOptionController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPollOptionCollectionItem.h"
#import "TGPollMediaPicker.h"
#import "TGPollMediaSignals.h"
#import "TGPollSignals.h"
#import "TGCustomEmojiSignals.h"
#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGCustomAlertView.h"

static const NSUInteger TGPollAddOptionMaxLength = 100;

@interface TGPollAddOptionController ()
{
    int64_t _peerId;
    int64_t _accessHash;
    int32_t _messageId;
    bool _hasMedia;
    bool _sendPending;
    TGPollAttachedMedia *_media;
    TGPollOptionCollectionItem *_optionItem;
    SMetaDisposable *_uploadDisposable;
    SMetaDisposable *_requestDisposable;
    TGProgressWindow *_progressWindow;
}

@end

@implementation TGPollAddOptionController

- (instancetype)initWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash messageId:(int32_t)messageId
{
    self = [super init];
    if (self != nil)
    {
        _peerId = peerId;
        _accessHash = accessHash;
        _messageId = messageId;
        _uploadDisposable = [[SMetaDisposable alloc] init];
        _requestDisposable = [[SMetaDisposable alloc] init];

        self.title = TGLocalized(@"CreatePoll.AddOption");
        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)] animated:false];
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)] animated:false];

        __weak TGPollAddOptionController *weakSelf = self;
        _optionItem = [[TGPollOptionCollectionItem alloc] init];
        _optionItem.placeholder = TGLocalized(@"CreatePoll.OptionPlaceholder");
        _optionItem.maxLength = TGPollAddOptionMaxLength;
        _optionItem.returnKeyType = UIReturnKeyDone;
        _optionItem.allowsMedia = true;
        _optionItem.allowsCustomEmoji = iosMajorVersion() >= 6 && [TGCustomEmojiSignals canSendCustomEmoji];
        _optionItem.textChanged = ^
        {
            __strong TGPollAddOptionController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf updateNavigation];
        };
        _optionItem.heightChanged = ^
        {
            __strong TGPollAddOptionController *strongSelf = weakSelf;
            if (strongSelf != nil)
            {
                [strongSelf.collectionLayout invalidateLayout];
                [strongSelf.collectionView layoutSubviews];
            }
        };
        _optionItem.returned = ^
        {
            __strong TGPollAddOptionController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf donePressed];
        };
        _optionItem.attachPressed = ^
        {
            __strong TGPollAddOptionController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf attachPressed];
        };
        _optionItem.emojiPressed = ^
        {
            __strong TGPollAddOptionController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf emojiPressed];
        };

        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:@[[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"CreatePoll.Options")], _optionItem, [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"MessagePoll.AddOptionInfo")]]];
        section.insets = UIEdgeInsetsMake(24.0f, 0.0f, 16.0f, 0.0f);
        [self.menuSections addSection:section];

        [self updateNavigation];
    }
    return self;
}

- (void)dealloc
{
    [_uploadDisposable dispose];
    [_requestDisposable dispose];
    [_progressWindow dismiss:false];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    if ([_optionItem text].length == 0)
        [_optionItem becomeFirstResponder];
}

- (void)updateNavigation
{
    self.navigationItem.rightBarButtonItem.enabled = [_optionItem trimmedTextWithEntities:NULL].length != 0;
}

- (void)showProgress
{
    if (_progressWindow != nil)
        return;
    _progressWindow = [[TGProgressWindow alloc] init];
    [_progressWindow show:true];
}

- (void)hideProgress
{
    [_progressWindow dismiss:true];
    _progressWindow = nil;
}

- (void)presentError:(NSString *)message
{
    [TGCustomAlertView presentAlertWithTitle:nil message:message cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

- (void)cancelPressed
{
    [self.view endEditing:true];
    _sendPending = false;
    [_uploadDisposable setDisposable:nil];
    [_requestDisposable setDisposable:nil];
    [self hideProgress];
    TGDismissViewController(self, true, nil);
}

- (void)emojiPressed
{
    __weak TGPollAddOptionController *weakSelf = self;
    [TGPollMediaPicker presentEmojiPickerFromController:self selected:^(TGCustomEmojiItem *emoji, UIImage *image)
    {
        __strong TGPollAddOptionController *strongSelf = weakSelf;
        if (strongSelf != nil && emoji.alt.length != 0)
            [strongSelf->_optionItem insertCustomEmojiWithDocumentId:emoji.documentId alt:emoji.alt image:image];
    }];
}

- (void)removeMedia
{
    [_uploadDisposable setDisposable:nil];
    _hasMedia = false;
    _media = nil;
    [_optionItem clearMedia];
}

- (void)attachPressed
{
    [self.view endEditing:true];
    __weak TGPollAddOptionController *weakSelf = self;
    [TGPollMediaPicker presentFromController:self peerId:_peerId accessHash:_accessHash allowRemove:_hasMedia selected:^(SSignal *mediaSignal, UIImage *previewImage, NSString *fileName)
    {
        __strong TGPollAddOptionController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf setMediaSignal:mediaSignal previewImage:previewImage fileName:fileName];
    } removed:^
    {
        __strong TGPollAddOptionController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf removeMedia];
    }];
}

- (void)setMediaSignal:(SSignal *)mediaSignal previewImage:(UIImage *)previewImage fileName:(NSString *)fileName
{
    [self removeMedia];
    _hasMedia = true;
    [_optionItem setMediaPreviewImage:previewImage fileName:fileName uploading:true progress:0.0f];

    __weak TGPollAddOptionController *weakSelf = self;
    [_uploadDisposable setDisposable:[[mediaSignal deliverOn:[SQueue mainQueue]] startWithNext:^(id next)
    {
        __strong TGPollAddOptionController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if ([next isKindOfClass:[NSNumber class]])
            [strongSelf->_optionItem setMediaPreviewImage:nil fileName:nil uploading:true progress:[next floatValue]];
        else if ([next isKindOfClass:[TGPollAttachedMedia class]])
        {
            strongSelf->_media = next;
            [strongSelf->_optionItem setMediaAttachment:((TGPollAttachedMedia *)next).attachment previewImage:((TGPollAttachedMedia *)next).previewImage];
            if (strongSelf->_sendPending)
                [strongSelf sendOption];
        }
    } error:^(__unused id error)
    {
        __strong TGPollAddOptionController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf mediaUploadFailed];
    } completed:^
    {
        __strong TGPollAddOptionController *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_hasMedia && strongSelf->_media == nil)
            [strongSelf mediaUploadFailed];
    }]];
}

- (void)mediaUploadFailed
{
    _sendPending = false;
    [self removeMedia];
    [self hideProgress];
    [self presentError:TGLocalized(@"CreatePoll.MediaUploadFailed")];
}

- (void)donePressed
{
    [self.view endEditing:true];
    if ([_optionItem trimmedTextWithEntities:NULL].length == 0 || _sendPending)
        return;
    _sendPending = true;
    [self showProgress];
    if (!_hasMedia || _media != nil)
        [self sendOption];
}

- (void)sendOption
{
    NSArray *entities = nil;
    NSString *text = [_optionItem trimmedTextWithEntities:&entities];
    __weak TGPollAddOptionController *weakSelf = self;
    [_requestDisposable setDisposable:[[[TGPollSignals addAnswerWithPeerId:_peerId accessHash:_accessHash messageId:_messageId text:text entities:entities inputMedia:_media.inputMedia] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
    {
        __strong TGPollAddOptionController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_sendPending = false;
        [strongSelf hideProgress];
        [strongSelf presentError:TGLocalized(@"MessagePoll.AddOptionFailed")];
    } completed:^
    {
        __strong TGPollAddOptionController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_sendPending = false;
        [strongSelf hideProgress];
        TGDismissViewController(strongSelf, true, nil);
    }]];
}

@end
