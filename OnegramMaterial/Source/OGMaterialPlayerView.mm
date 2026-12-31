#import "OGMaterialPlayerView.h"

#include "OGMaterialConversion.h"
#include "OGMaterialEngine.h"
#include "OGMaterialPlayer.h"
#include "OGMaterialPlayerPalette.h"

#include <QtGui/QColor>
#include <QtGui/QWindow>
#include <QtQml/QQmlError>
#include <QtQuick/QQuickItem>
#include <QtQuick/QQuickView>

static const CGFloat OGMaterialPlayerCoverPixelLimit = 1024.0f;

@implementation OGMaterialPlayerView
{
    OGMaterialPlayer *_player;
    QWindow *_hostWindow;
    QQuickView *_quickView;
    NSUInteger _coverGeneration;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.opaque = YES;
        self.backgroundColor = [UIColor blackColor];
        self.autoresizesSubviews = YES;

        OGMaterialEngine *engine = OGMaterialEngine::instance();

        _player = new OGMaterialPlayer();
        __unsafe_unretained OGMaterialPlayerView *playerView = self;
        QObject::connect(_player, &OGMaterialPlayer::actionTriggered, _player, [playerView](const QString &action, const QVariantMap &payload)
        {
            NSDictionary *nativePayload = OGMaterialObjectFromVariant(QVariant(payload));
            [playerView.delegate materialPlayer:playerView performAction:action.toNSString() payload:nativePayload != nil ? nativePayload : @{}];
        });

        QObject::connect(_player, &OGMaterialPlayer::paletteChanged, _player, [playerView]
        {
            [playerView.delegate materialPlayer:playerView performAction:OGMaterialPlayerActionPaletteChanged payload:@{}];
        });

        _hostWindow = OGMaterialEngine::hostWindowForView(self);
        _quickView = new QQuickView(engine->qmlEngine(), _hostWindow);
        QObject::connect(_quickView, &QQuickWindow::sceneGraphError, _player, [](QQuickWindow::SceneGraphError, const QString &message)
        {
            NSLog(@"MATERIAL player.scenegraph.error %@", message.toNSString());
        });
        _quickView->setResizeMode(QQuickView::SizeRootObjectToView);
        _quickView->setColor(Qt::black);
        _quickView->setInitialProperties({ { QStringLiteral("player"), QVariant::fromValue<QObject *>(_player) } });
        _quickView->loadFromModule(QStringLiteral("Onegram.Material"), QStringLiteral("Player"));
        for (const QQmlError &error : _quickView->errors())
            NSLog(@"MATERIAL player.qml.error %@", error.toString().toNSString());
        [self updateQuickViewGeometry];

        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(releaseGraphicsResources) name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    OGMaterialEngine::dispose(_quickView, _hostWindow, _player);
}

- (void)updateQuickViewGeometry
{
    if (_quickView == nullptr)
        return;
    CGSize size = self.bounds.size;
    QRect geometry(0, 0, int(size.width), int(size.height));
    if (_quickView->geometry() != geometry)
        _quickView->setGeometry(geometry);
}

- (void)releaseGraphicsResources
{
    if (_quickView != nullptr)
        _quickView->releaseResources();
}

- (void)performAfterNextFrame:(void (^)(void))block
{
    void (^frameBlock)(void) = [block copy];
    QObject::connect(_quickView, &QQuickWindow::frameSwapped, _player, [frameBlock]
    {
        dispatch_async(dispatch_get_main_queue(), frameBlock);
    }, Qt::ConnectionType(Qt::DirectConnection | Qt::SingleShotConnection));
    _quickView->update();
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    OGMaterialEngine::setViewVisible(_quickView, self.window != nil);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    [self updateQuickViewGeometry];
}

- (void)setStateValue:(id)value forKey:(NSString *)key
{
    if (key.length != 0)
        _player->setStateValue(QString::fromNSString(key), OGMaterialVariantFromObject(value));
}

- (BOOL)allowsSheetDragAtPoint:(CGPoint)point
{
    QQuickItem *rootItem = _quickView->rootObject();
    if (rootItem == nullptr)
        return NO;
    QVariant allowed;
    QMetaObject::invokeMethod(rootItem, "sheetDragAllowedAt", Q_RETURN_ARG(QVariant, allowed), Q_ARG(QVariant, double(point.x)), Q_ARG(QVariant, double(point.y)));
    return allowed.toBool();
}

- (NSString *)elementAtPoint:(CGPoint)point
{
    QQuickItem *rootItem = _quickView->rootObject();
    if (rootItem == nullptr)
        return nil;
    QVariant element;
    QMetaObject::invokeMethod(rootItem, "elementAt", Q_RETURN_ARG(QVariant, element), Q_ARG(QVariant, double(point.x)), Q_ARG(QVariant, double(point.y)));
    QString name = element.toString();
    return name.isEmpty() ? nil : name.toNSString();
}

- (NSDictionary *)palette
{
    return OGMaterialObjectFromVariant(QVariant(_player->palette()));
}

- (void)setCoverImage:(UIImage *)image
{
    NSUInteger generation = ++_coverGeneration;
    if (image == nil)
    {
        _player->setCover(QImage());
        _player->setCoverSeed(0, false);
        return;
    }

    CGSize screenSize = [UIScreen mainScreen].bounds.size;
    CGFloat pixelLimit = MIN(OGMaterialPlayerCoverPixelLimit, MIN(screenSize.width, screenSize.height) * [UIScreen mainScreen].scale);
    CGFloat scale = image.scale > 0.0f ? image.scale : 1.0f;
    CGFloat longestSide = MAX(image.size.width, image.size.height) * scale;
    QSize requestedSize;
    if (longestSide > pixelLimit)
    {
        if (image.size.width >= image.size.height)
            requestedSize = QSize(int(pixelLimit), 0);
        else
            requestedSize = QSize(0, int(pixelLimit));
    }
    QRgb fallback = _player->state()->value(QStringLiteral("fallbackSeed")).value<QColor>().rgba();
    OGMaterialPlayerView *playerView = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^
    {
        @autoreleasepool {
            QImage cover = OGMaterialImageFromUIImage(image, requestedSize);
            QRgb seed = fallback;
            bool found = OGMaterialPlayerSeedFromImage(cover, &seed);
            dispatch_async(dispatch_get_main_queue(), ^
            {
                if (playerView->_coverGeneration != generation)
                    return;
                playerView->_player->setCover(cover);
                playerView->_player->setCoverSeed(seed, found);
            });
        }
    });
}

@end
