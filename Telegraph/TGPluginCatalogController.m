#import "TGPluginCatalogController.h"

#if OG_PLUGINS_AVAILABLE

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../OnegramPlugins/OGPluginHost.h"
#import "../OnegramPlugins/OGPluginManager.h"

#import "TL/TLMetaScheme.h"
#import "TGTelegramNetworking.h"
#import "TGConversation+Telegraph.h"
#import "TGMessageSearchSignals.h"
#import "TGSharedFileSignals.h"
#import "TGPluginsController.h"
#import "TGCustomAlertView.h"
#import "TGPresentation.h"

static const NSUInteger TGPluginCatalogPageSize = 100;
static const NSUInteger TGPluginCatalogMaximumPages = 5;
static const NSTimeInterval TGPluginCatalogDownloadTimeout = 120.0;

static NSString *TGPluginCatalogString(NSString *key)
{
    return TGLocalized([@"OnegramPlugins.Catalog" stringByAppendingString:key]);
}

static NSString *TGPluginCatalogText(id value)
{
    return [value isKindOfClass:[NSString class]] ? value : @"";
}

static NSString *TGPluginCatalogErrorText(NSError *error)
{
    NSArray *lines = [[error.localizedDescription stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    return [lines.lastObject length] != 0 ? lines.lastObject : TGPluginCatalogString(@"Failed");
}

static void TGPluginCatalogReportError(NSString *message)
{
    [TGCustomAlertView presentAlertWithTitle:nil message:message.length != 0 ? message : TGPluginCatalogString(@"Failed") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

@interface TGPluginCatalogLoader : NSObject
{
    NSMutableDictionary *_documents;
    NSMutableDictionary *_disposables;
    NSMutableDictionary *_downloads;
}

+ (TGPluginCatalogLoader *)sharedLoader;

- (void)refresh:(bool)force;
- (bool)isLoadingRepository:(NSString *)identifier;
- (bool)isDownloadingPlugin:(NSDictionary *)plugin;
- (void)openPlugin:(NSDictionary *)plugin address:(NSString *)address;

@end

@implementation TGPluginCatalogLoader

+ (TGPluginCatalogLoader *)sharedLoader
{
    static TGPluginCatalogLoader *loader = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        loader = [[TGPluginCatalogLoader alloc] init];
    });
    return loader;
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _documents = [[NSMutableDictionary alloc] init];
        _disposables = [[NSMutableDictionary alloc] init];
        _downloads = [[NSMutableDictionary alloc] init];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(pluginsEventNotification:) name:OGPluginsEventNotification object:nil];
    }
    return self;
}

- (NSString *)keyForRepository:(NSString *)identifier plugin:(NSString *)plugin
{
    return [[NSString alloc] initWithFormat:@"%@/%@", identifier, plugin];
}

- (SSignal *)channelWithUsername:(NSString *)username
{
    TLRPCcontacts_resolveUsername$contacts_resolveUsername *request = [[TLRPCcontacts_resolveUsername$contacts_resolveUsername alloc] init];
    request.username = username;
    return [[[TGTelegramNetworking instance] requestSignal:request] mapToSignal:^SSignal *(TLcontacts_ResolvedPeer *resolvedPeer)
    {
        TGConversation *conversation = [resolvedPeer.peer isKindOfClass:[TLPeer$peerChannel class]] && resolvedPeer.chats.count != 0 ? [[TGConversation alloc] initWithTelegraphChatDesc:resolvedPeer.chats[0]] : nil;
        return conversation.conversationId != 0 ? [SSignal single:conversation] : [SSignal fail:nil];
    }];
}

- (SSignal *)messagesInChannel:(TGConversation *)conversation maximumMessageId:(int32_t)maximumMessageId pages:(NSUInteger)pages loaded:(NSArray *)loaded
{
    return [[TGMessageSearchSignals searchPeer:conversation.conversationId accessHash:conversation.accessHash query:@"" filter:TGMessageSearchFilterFile maxMessageId:maximumMessageId limit:TGPluginCatalogPageSize] mapToSignal:^SSignal *(NSArray *messages)
    {
        NSArray *combined = [loaded arrayByAddingObjectsFromArray:messages];
        int32_t minimumMessageId = maximumMessageId;
        for (TGMessage *message in messages)
        {
            if (minimumMessageId == 0 || message.mid < minimumMessageId)
                minimumMessageId = message.mid;
        }
        if (messages.count == 0 || pages <= 1 || minimumMessageId == maximumMessageId)
            return [SSignal single:combined];
        return [self messagesInChannel:conversation maximumMessageId:minimumMessageId pages:pages - 1 loaded:combined];
    }];
}

- (TGDocumentMediaAttachment *)pluginDocumentInMessage:(TGMessage *)message
{
    for (id attachment in message.mediaAttachments)
    {
        if ([attachment isKindOfClass:[TGDocumentMediaAttachment class]] && [TGPluginsController isPluginArchivePath:nil fileName:((TGDocumentMediaAttachment *)attachment).fileName])
            return attachment;
    }
    return nil;
}

- (void)refresh:(bool)force
{
    [[OGPluginManager sharedManager] callFunction:@"catalog_refresh" arguments:@[@(force)] completion:^(id channels, NSError *error)
    {
        if (error != nil)
        {
            TGLog(@"Plugin catalog refresh failed: %@", error);
            return;
        }
        for (NSDictionary *channel in [channels isKindOfClass:[NSArray class]] ? channels : @[])
            [self loadChannel:channel[@"id"] address:channel[@"address"] completion:nil];
    }];
}

- (bool)isLoadingRepository:(NSString *)identifier
{
    return _disposables[identifier] != nil;
}

- (bool)isDownloadingPlugin:(NSDictionary *)plugin
{
    return _downloads[[self keyForRepository:plugin[@"repository"] plugin:plugin[@"key"]]] != nil;
}

- (void)loadChannel:(NSString *)identifier address:(NSString *)address completion:(void (^)(void))completion
{
    if (_disposables[identifier] != nil)
        return;
    SMetaDisposable *disposable = [[SMetaDisposable alloc] init];
    _disposables[identifier] = disposable;
    [self postChange];
    __block NSString *title = nil;
    SSignal *messages = [[self channelWithUsername:address] mapToSignal:^SSignal *(TGConversation *conversation)
    {
        title = conversation.chatTitle;
        return [self messagesInChannel:conversation maximumMessageId:0 pages:TGPluginCatalogMaximumPages loaded:@[]];
    }];
    [disposable setDisposable:[[messages deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *loaded)
    {
        NSMutableArray *documents = [[NSMutableArray alloc] init];
        for (TGMessage *message in loaded)
        {
            TGDocumentMediaAttachment *document = [self pluginDocumentInMessage:message];
            if (document == nil)
                continue;
            _documents[[self keyForRepository:identifier plugin:[@(message.mid) stringValue]]] = document;
            [documents addObject:@{@"message_id": @(message.mid), @"file_name": document.fileName, @"size": @(document.size), @"caption": message.text ?: @""}];
        }
        [_disposables removeObjectForKey:identifier];
        [[OGPluginManager sharedManager] callFunction:@"catalog_store_channel" arguments:@[identifier, title ?: address, documents] completion:^(id candidates, NSError *error)
        {
            if (error != nil)
            {
                TGLog(@"Plugin channel %@ was not stored: %@", address, error);
                [self postChange];
            }
            for (NSNumber *messageId in [candidates isKindOfClass:[NSArray class]] ? candidates : @[])
                [self verifyDocument:_documents[[self keyForRepository:identifier plugin:[messageId stringValue]]] repository:identifier messageId:messageId];
            if (completion != nil)
                completion();
        }];
    } error:^(__unused id error)
    {
        [_disposables removeObjectForKey:identifier];
        [[OGPluginManager sharedManager] callFunction:@"catalog_channel_failed" arguments:@[identifier, TGPluginCatalogString(@"ChannelFailed")] completion:nil];
        if (completion != nil)
            completion();
    } completed:nil]];
}

- (SSignal *)pathForDocument:(TGDocumentMediaAttachment *)document
{
    SSignal *path = [[TGSharedFileSignals documentPath:document priority:true] mapToSignal:^SSignal *(NSArray *signals)
    {
        return signals[0];
    }];
    return [[path timeout:TGPluginCatalogDownloadTimeout onQueue:[SQueue mainQueue] orSignal:[SSignal fail:nil]] deliverOn:[SQueue mainQueue]];
}

- (void)verifyDocument:(TGDocumentMediaAttachment *)document repository:(NSString *)identifier messageId:(NSNumber *)messageId
{
    if (document == nil)
        return;
    [[self pathForDocument:document] startWithNext:^(NSString *path)
    {
        [[OGPluginManager sharedManager] callFunction:@"catalog_verify" arguments:@[identifier, messageId, path] completion:^(__unused id result, NSError *error)
        {
            if (error != nil)
                TGLog(@"Plugin %@ in %@ could not be verified: %@", messageId, identifier, error);
        }];
    } error:^(__unused id error)
    {
        TGLog(@"Plugin %@ in %@ could not be downloaded", messageId, identifier);
    } completed:nil];
}

- (void)openPlugin:(NSDictionary *)plugin address:(NSString *)address
{
    NSString *identifier = plugin[@"repository"];
    NSString *key = [self keyForRepository:identifier plugin:plugin[@"key"]];
    if (_downloads[key] != nil)
        return;
    if (plugin[@"message_id"] == nil)
    {
        _downloads[key] = @true;
        [self postChange];
        [[OGPluginManager sharedManager] callFunction:@"catalog_download" arguments:@[identifier, plugin[@"key"], key] completion:^(__unused id result, NSError *error)
        {
            if (error != nil)
                [self finishDownload:key path:nil fileName:nil error:TGPluginCatalogErrorText(error)];
        }];
        return;
    }
    TGDocumentMediaAttachment *document = _documents[key];
    if (document == nil)
    {
        if ([self isLoadingRepository:identifier])
            return;
        [self loadChannel:identifier address:address completion:^
        {
            if (_documents[key] != nil)
                [self openPlugin:plugin address:address];
            else
                TGPluginCatalogReportError(TGPluginCatalogString(@"Unavailable"));
        }];
        return;
    }
    _downloads[key] = @true;
    [self postChange];
    [[self pathForDocument:document] startWithNext:^(NSString *path)
    {
        [self verifyDocument:document repository:identifier messageId:plugin[@"message_id"]];
        [self finishDownload:key path:path fileName:document.fileName error:nil];
    } error:^(__unused id error)
    {
        [self finishDownload:key path:nil fileName:nil error:nil];
    } completed:nil];
}

- (void)finishDownload:(NSString *)key path:(NSString *)path fileName:(NSString *)fileName error:(NSString *)error
{
    if (_downloads[key] == nil)
        return;
    [_downloads removeObjectForKey:key];
    [self postChange];
    if (path.length != 0)
        [TGPluginsController presentCatalogInstallPromptForPath:path fileName:fileName];
    else
        TGPluginCatalogReportError(error);
}

- (void)postChange
{
    [[NSNotificationCenter defaultCenter] postNotificationName:OGPluginsEventNotification object:nil userInfo:@{OGPluginsEventNameKey: @"catalog"}];
}

- (void)pluginsEventNotification:(NSNotification *)notification
{
    NSDictionary *payload = notification.userInfo[OGPluginsEventPayloadKey];
    if (![notification.userInfo[OGPluginsEventNameKey] isEqualToString:@"catalog_file"] || ![payload isKindOfClass:[NSDictionary class]])
        return;
    [self finishDownload:payload[@"token"] path:payload[@"path"] fileName:payload[@"file_name"] error:payload[@"error"]];
}

@end

@interface TGPluginCatalogController ()
{
    NSString *_repositoryId;
    NSArray *_repositories;
    NSString *_query;
    id _observer;
    bool _loading;
    bool _reloadRequired;
}

@end

@implementation TGPluginCatalogController

+ (void)refreshRepositories:(bool)force
{
    [[TGPluginCatalogLoader sharedLoader] refresh:force];
}

+ (NSArray *)updatesInRepositories:(NSArray *)repositories
{
    NSMutableDictionary *updates = [[NSMutableDictionary alloc] init];
    for (NSDictionary *repository in [repositories isKindOfClass:[NSArray class]] ? repositories : @[])
    {
        for (NSDictionary *plugin in repository[@"plugins"])
        {
            if (![plugin[@"update"] boolValue])
                continue;
            NSDictionary *current = updates[plugin[@"id"]];
            if (current == nil || [TGPluginCatalogText(plugin[@"version"]) compare:TGPluginCatalogText(current[@"version"]) options:NSNumericSearch] == NSOrderedDescending)
                updates[plugin[@"id"]] = plugin;
        }
    }
    return [[updates allValues] sortedArrayUsingDescriptors:@[[[NSSortDescriptor alloc] initWithKey:@"name" ascending:true selector:@selector(localizedCaseInsensitiveCompare:)]]];
}

- (instancetype)init
{
    return [self initWithRepositoryId:nil title:TGPluginCatalogString(@"Title")];
}

- (instancetype)initWithRepositoryId:(NSString *)repositoryId title:(NSString *)title
{
    self = [super initWithTitle:title];
    if (self != nil)
    {
        _repositoryId = repositoryId;
        _repositories = @[];
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(refreshPressed)]];
        __weak TGPluginCatalogController *weakSelf = self;
        _observer = [[NSNotificationCenter defaultCenter] addObserverForName:OGPluginsEventNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *notification)
        {
            NSString *name = notification.userInfo[OGPluginsEventNameKey];
            if ([name isEqualToString:@"catalog"] || [name isEqualToString:@"changed"])
                [weakSelf reload];
        }];
        [self reload];
        [TGPluginCatalogController refreshRepositories:false];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:_observer];
}

- (void)refreshPressed
{
    [TGPluginCatalogController refreshRepositories:true];
}

- (void)reload
{
    if (_loading)
    {
        _reloadRequired = true;
        return;
    }
    _loading = true;
    __weak TGPluginCatalogController *weakSelf = self;
    [[OGPluginManager sharedManager] callFunction:@"catalog" arguments:@[] completion:^(id result, NSError *error)
    {
        __strong TGPluginCatalogController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_loading = false;
        if (error != nil)
            TGPluginCatalogReportError(TGPluginCatalogErrorText(error));
        else if ([result isKindOfClass:[NSArray class]])
            strongSelf->_repositories = result;
        if (strongSelf.isViewLoaded)
            [strongSelf rebuild];
        if (strongSelf->_reloadRequired)
        {
            strongSelf->_reloadRequired = false;
            [strongSelf reload];
        }
    }];
}

- (NSDictionary *)repositoryWithId:(NSString *)identifier
{
    for (NSDictionary *repository in _repositories)
    {
        if ([repository[@"id"] isEqualToString:identifier])
            return repository;
    }
    return nil;
}

- (TGOnegramActionCollectionItem *)itemForPlugin:(NSDictionary *)plugin
{
    TGPluginCatalogLoader *loader = [TGPluginCatalogLoader sharedLoader];
    NSString *installed = TGPluginCatalogText(plugin[@"installed_version"]);
    NSString *version = TGPluginCatalogText(plugin[@"version"]);
    NSString *variant = version;
    if ([loader isDownloadingPlugin:plugin])
        variant = TGPluginCatalogString(@"Downloading");
    else if ([plugin[@"update"] boolValue])
        variant = [[NSString alloc] initWithFormat:@"%@ → %@", installed, version];
    else if (installed.length != 0)
        variant = TGPluginCatalogString(@"Installed");
    NSMutableArray *details = [[NSMutableArray alloc] init];
    for (NSString *text in @[TGPluginCatalogText(plugin[@"author"]), [TGPluginCatalogText(plugin[@"description"]) stringByReplacingOccurrencesOfString:@"\n" withString:@" "]])
    {
        if (text.length != 0)
            [details addObject:text.length > 160 ? [[text substringToIndex:[text rangeOfComposedCharacterSequenceAtIndex:160].location] stringByAppendingString:@"…"] : text];
    }
    [details addObjectsFromArray:plugin[@"problems"]];
    __weak TGPluginCatalogController *weakSelf = self;
    return [self actionWithTitle:TGPluginCatalogText(plugin[@"name"]) variant:variant description:details.count != 0 ? [details componentsJoinedByString:@"\n"] : nil pressed:^
    {
        __strong TGPluginCatalogController *strongSelf = weakSelf;
        [loader openPlugin:plugin address:[strongSelf repositoryWithId:plugin[@"repository"]][@"address"]];
    }];
}

- (NSArray *)buildSections
{
    return _repositoryId != nil ? [self buildRepositorySections] : [self buildCatalogSections];
}

- (NSArray *)buildCatalogSections
{
    NSMutableArray *sections = [[NSMutableArray alloc] init];
    NSMutableArray *updateItems = [[NSMutableArray alloc] init];
    for (NSDictionary *plugin in [TGPluginCatalogController updatesInRepositories:_repositories])
        [updateItems addObject:[self itemForPlugin:plugin]];
    if (updateItems.count != 0)
        [sections addObject:[self sectionWithHeader:TGPluginCatalogString(@"Updates") items:updateItems footer:nil]];

    __weak TGPluginCatalogController *weakSelf = self;
    NSMutableArray *repositoryItems = [[NSMutableArray alloc] init];
    for (NSDictionary *repository in _repositories)
    {
        NSString *identifier = repository[@"id"];
        NSString *title = TGPluginCatalogText(repository[@"title"]);
        NSString *variant = [[NSString alloc] initWithFormat:@"%lu", (unsigned long)[repository[@"plugins"] count]];
        if ([repository[@"refreshing"] boolValue] || [[TGPluginCatalogLoader sharedLoader] isLoadingRepository:identifier])
            variant = TGPluginCatalogString(@"Refreshing");
        else if (TGPluginCatalogText(repository[@"error"]).length != 0)
            variant = TGPluginCatalogString(@"RepositoryError");
        NSString *address = TGPluginCatalogText(repository[@"address"]);
        [repositoryItems addObject:[self actionWithTitle:title variant:variant description:[repository[@"kind"] isEqualToString:@"channel"] ? [@"@" stringByAppendingString:address] : address pressed:^
        {
            __strong TGPluginCatalogController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            TGPluginCatalogController *controller = [[TGPluginCatalogController alloc] initWithRepositoryId:identifier title:title];
            controller.presentation = strongSelf.presentation;
            [strongSelf.navigationController pushViewController:controller animated:true];
        }]];
    }
    [repositoryItems addObject:[self actionWithTitle:TGPluginCatalogString(@"AddRepository") variant:nil pressed:^
    {
        [weakSelf addRepository];
    }]];
    [sections addObject:[self sectionWithHeader:TGPluginCatalogString(@"Repositories") items:repositoryItems footer:TGPluginCatalogString(@"RepositoriesHint")]];
    return sections;
}

- (NSArray *)buildRepositorySections
{
    NSDictionary *repository = [self repositoryWithId:_repositoryId];
    if (repository == nil)
        return @[];
    __weak TGPluginCatalogController *weakSelf = self;
    NSMutableArray *sections = [[NSMutableArray alloc] init];
    TGOnegramActionCollectionItem *searchItem = [self actionWithTitle:TGLocalized(@"Common.Search") variant:_query pressed:^
    {
        __strong TGPluginCatalogController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf pushTextInputWithTitle:TGLocalized(@"Common.Search") text:strongSelf->_query placeholder:TGLocalized(@"Common.Search") secure:false footer:nil completion:^(NSString *text)
        {
            __strong TGPluginCatalogController *controller = weakSelf;
            if (controller != nil)
                controller->_query = text;
        }];
    }];
    [sections addObject:[self sectionWithHeader:nil items:@[searchItem] footer:nil]];

    NSMutableArray *pluginItems = [[NSMutableArray alloc] init];
    for (NSDictionary *plugin in repository[@"plugins"])
    {
        NSString *content = [@[TGPluginCatalogText(plugin[@"name"]), TGPluginCatalogText(plugin[@"author"]), TGPluginCatalogText(plugin[@"description"])] componentsJoinedByString:@"\n"];
        if (_query.length == 0 || [content rangeOfString:_query options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].location != NSNotFound)
            [pluginItems addObject:[self itemForPlugin:plugin]];
    }
    NSString *footer = TGPluginCatalogText(repository[@"error"]);
    if (footer.length == 0 && pluginItems.count == 0)
        footer = TGPluginCatalogString(_query.length != 0 ? @"NothingFound" : @"RepositoryEmpty");
    [sections addObject:[self sectionWithHeader:TGPluginCatalogString(@"Plugins") items:pluginItems footer:footer]];

    TGOnegramActionCollectionItem *removeItem = [self actionWithTitle:TGPluginCatalogString(@"RemoveRepository") variant:nil pressed:^
    {
        [weakSelf removeRepository];
    }];
    removeItem.hideArrow = true;
    removeItem.titleColor = TGPresentation.current.pallete.collectionMenuDestructiveColor;
    [sections addObject:[self sectionWithHeader:nil items:@[removeItem] footer:nil]];
    return sections;
}

- (void)addRepository
{
    __weak TGPluginCatalogController *weakSelf = self;
    [TGCustomAlertView presentTextInputAlertWithTitle:TGPluginCatalogString(@"AddRepository") message:TGPluginCatalogString(@"AddRepositoryText") placeholder:@"@channel" text:nil keyboardType:UIKeyboardTypeURL cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.OK") completionBlock:^(NSString *address)
    {
        if ([address stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length == 0)
            return;
        [[OGPluginManager sharedManager] callFunction:@"catalog_add" arguments:@[address] completion:^(__unused id result, NSError *error)
        {
            if (error != nil)
            {
                TGPluginCatalogReportError(TGPluginCatalogString(@"InvalidAddress"));
                return;
            }
            [weakSelf reload];
            [TGPluginCatalogController refreshRepositories:false];
        }];
    }];
}

- (void)removeRepository
{
    NSString *identifier = _repositoryId;
    __weak TGPluginCatalogController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:nil message:TGPluginCatalogString(@"RemoveRepositoryConfirm") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGPluginCatalogString(@"RemoveRepository") completionBlock:^(bool okButtonPressed)
    {
        if (!okButtonPressed)
            return;
        [[OGPluginManager sharedManager] callFunction:@"catalog_remove" arguments:@[identifier] completion:^(__unused id result, NSError *error)
        {
            if (error != nil)
            {
                TGPluginCatalogReportError(TGPluginCatalogErrorText(error));
                return;
            }
            [[NSNotificationCenter defaultCenter] postNotificationName:OGPluginsEventNotification object:nil userInfo:@{OGPluginsEventNameKey: @"catalog"}];
            [weakSelf.navigationController popViewControllerAnimated:true];
        }];
    }];
}

@end

#endif
