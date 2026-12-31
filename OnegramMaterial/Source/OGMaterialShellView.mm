#import "OGMaterialShellView.h"

#include "OGMaterialConversion.h"
#include "OGMaterialEngine.h"
#include "OGMaterialListModel.h"
#include "OGMaterialShell.h"

#include <QtGui/QColor>
#include <QtGui/QGuiApplication>
#include <QtGui/QInputMethod>
#include <QtGui/QWindow>
#include <QtQml/QQmlEngine>
#include <QtQml/QQmlError>
#include <QtQuick/QQuickView>

@implementation OGMaterialShellView
{
    OGMaterialShell *_shell;
    QWindow *_hostWindow;
    QQuickView *_quickView;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    return [self initWithFrame:frame component:@"Shell" lists:nil];
}

- (instancetype)initWithFrame:(CGRect)frame component:(NSString *)component lists:(NSDictionary *)lists
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.opaque = YES;
        self.backgroundColor = [UIColor blackColor];
        self.autoresizesSubviews = YES;

        OGMaterialLog("shell.begin");
        OGMaterialEngine *engine = OGMaterialEngine::instance();

        _shell = new OGMaterialShell();
        for (id name in lists)
        {
            id roles = [lists objectForKey:name];
            if ([name isKindOfClass:[NSString class]] && [roles isKindOfClass:[NSArray class]])
                _shell->addList(QString::fromNSString(name), OGMaterialVariantFromObject(roles).toStringList());
        }
        __unsafe_unretained OGMaterialShellView *shellView = self;
        QObject::connect(_shell, &OGMaterialShell::actionTriggered, _shell, [shellView](const QString &action, const QVariantMap &payload)
        {
            NSDictionary *nativePayload = OGMaterialObjectFromVariant(QVariant(payload));
            [shellView.delegate materialShell:shellView performAction:action.toNSString() payload:nativePayload != nil ? nativePayload : @{}];
        });

        QObject::connect(_shell, &OGMaterialShell::movingChanged, _shell, [](bool moving)
        {
            OGMaterialEngine::instance()->setContentMoving(moving);
        });

        _hostWindow = OGMaterialEngine::hostWindowForView(self);
        OGMaterialLog("window.wrapped");
        _quickView = new QQuickView(engine->qmlEngine(), _hostWindow);
        OGMaterialLog("view.created");
        QObject::connect(_quickView, &QQuickWindow::sceneGraphInitialized, _shell, []
        {
            OGMaterialLog("scenegraph.initialized");
        }, Qt::DirectConnection);
        QObject::connect(_quickView, &QQuickWindow::sceneGraphError, _shell, [](QQuickWindow::SceneGraphError, const QString &message)
        {
            NSLog(@"MATERIAL scenegraph.error %@", message.toNSString());
        });
        QObject::connect(_quickView, &QQuickWindow::frameSwapped, _shell, []
        {
            OGMaterialLog("frame.first");
        }, Qt::ConnectionType(Qt::DirectConnection | Qt::SingleShotConnection));
        if (component.length == 0 || [component isEqualToString:@"Shell"])
        {
            QObject::connect(_quickView, &QQuickWindow::frameSwapped, _shell, []
            {
                dispatch_async(dispatch_get_main_queue(), ^
                {
                    OGMaterialEngine::instance()->prepareComponent(QString::fromNSString(OGMaterialPageChat));
                    OGMaterialEngine::instance()->prepareComponent(QString::fromNSString(OGMaterialPageForm));
                });
            }, Qt::ConnectionType(Qt::DirectConnection | Qt::SingleShotConnection));
        }
        _quickView->setResizeMode(QQuickView::SizeRootObjectToView);
        _quickView->setColor(Qt::black);
        _quickView->setInitialProperties({ { QStringLiteral("shell"), QVariant::fromValue<QObject *>(_shell) } });
        _quickView->loadFromModule(QStringLiteral("Onegram.Material"), QString::fromNSString(component.length != 0 ? component : @"Shell"));
        for (const QQmlError &error : _quickView->errors())
            NSLog(@"MATERIAL qml.error %@", error.toString().toNSString());
        OGMaterialLog(_quickView->status() == QQuickView::Ready ? "qml.ready" : "qml.failed");
        [self updateQuickViewGeometry];

        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(releaseGraphicsResources) name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    OGMaterialEngine::dispose(_quickView, _hostWindow, _shell);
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
    if (_quickView == nullptr)
        return;
    _quickView->releaseResources();
    _quickView->engine()->collectGarbage();
}

- (BOOL)endEditing:(BOOL)force
{
    if (_quickView != nullptr && QGuiApplication::focusWindow() == _quickView)
        QGuiApplication::inputMethod()->hide();
    return [super endEditing:force];
}

- (void)willMoveToWindow:(UIWindow *)newWindow
{
    [super willMoveToWindow:newWindow];
    if (newWindow == nil)
        [self endEditing:YES];
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    _shell->setStateValue(QStringLiteral("active"), self.window != nil);
    if (self.window == nil)
        _shell->setMoving(false);
    OGMaterialEngine::setViewVisible(_quickView, self.window != nil);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    [self updateQuickViewGeometry];
}

- (void)setSurfaceColor:(UIColor *)color
{
    if (color == nil)
        return;
    self.backgroundColor = color;
    _quickView->setColor(OGMaterialVariantFromObject(color).value<QColor>());
}

- (void)setRows:(NSArray *)rows forList:(NSString *)list
{
    OGMaterialListModel *model = _shell->listNamed(QString::fromNSString(list));
    if (model != nullptr)
        model->setRows(OGMaterialVariantFromObject(rows).toList());
}

- (void)setStateValue:(id)value forKey:(NSString *)key
{
    if (key.length == 0)
        return;
    if ([key isEqualToString:OGMaterialStateTheme])
        [self setSurfaceColor:[value objectForKey:OGMaterialThemeBackground]];
    _shell->setStateValue(QString::fromNSString(key), OGMaterialVariantFromObject(value));
}

@end
