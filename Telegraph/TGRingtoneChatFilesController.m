#import "TGRingtoneChatFilesController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGCommentCollectionItem.h"
#import "TGPresentation.h"
#import "TGRingtoneStore.h"
#import "TGCheckCollectionItem.h"

@interface TGRingtoneChatFilesController ()
{
    NSArray *_documents;
    SMetaDisposable *_documentsDisposable;
    TGActivityIndicatorView *_activityIndicator;
}

@end

@implementation TGRingtoneChatFilesController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        [self setTitleText:TGLocalized(@"Notifications.UploadSound")];
        _documentsDisposable = [[SMetaDisposable alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [_documentsDisposable dispose];
}

- (void)loadView
{
    [super loadView];
    
    _activityIndicator = [[TGActivityIndicatorView alloc] initWithActivityIndicatorStyle:self.presentation.pallete.isDark ? UIActivityIndicatorViewStyleWhite : UIActivityIndicatorViewStyleGray];
    _activityIndicator.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    _activityIndicator.center = CGPointMake(CGFloor(self.view.bounds.size.width / 2.0f), CGFloor(self.view.bounds.size.height / 2.0f));
    [self.view addSubview:_activityIndicator];
    [_activityIndicator startAnimating];
    
    __weak TGRingtoneChatFilesController *weakSelf = self;
    [_documentsDisposable setDisposable:[[[TGRingtoneStore suitableDocumentsInChats] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *documents)
    {
        [weakSelf showDocuments:documents];
    } error:^(__unused id error)
    {
        [weakSelf showDocuments:@[]];
    } completed:nil]];
}

- (void)showDocuments:(NSArray *)documents
{
    [_activityIndicator stopAnimating];
    _documents = documents;
    
    NSMutableArray *items = [[NSMutableArray alloc] init];
    for (TGDocumentMediaAttachment *document in documents)
    {
        [items addObject:[[TGCheckCollectionItem alloc] initWithTitle:[TGRingtone titleForDocument:document] action:@selector(documentPressed:)]];
    }
    NSString *durationLimit = [NSString stringWithFormat:@"%d:%02d", [TGRingtoneStore maximumDuration] / 60, [TGRingtoneStore maximumDuration] % 60];
    NSString *hint = [[NSString alloc] initWithFormat:TGLocalized(@"OnegramSounds.ChatFilesHint"), [TGStringUtils stringForFileSize:[TGRingtoneStore maximumSize]], durationLimit];
    [items addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:hint]];
    
    TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
    section.insets = UIEdgeInsetsMake(32.0f, 0.0f, 32.0f, 0.0f);
    [self.menuSections addSection:section];
    [self.collectionView reloadData];
}

- (void)documentPressed:(TGCheckCollectionItem *)item
{
    NSIndexPath *indexPath = [self indexPathForItem:item];
    if (indexPath == nil || indexPath.item >= (NSInteger)_documents.count)
        return;
    if (_documentSelected != nil)
        _documentSelected(_documents[indexPath.item]);
}

@end
