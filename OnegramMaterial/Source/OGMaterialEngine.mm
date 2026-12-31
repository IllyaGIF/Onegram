#include "OGMaterialEngine.h"
#include "OGMaterialFrameClock.h"
#include "OGMaterialImageProvider.h"
#include "OGMaterialPlayerCovers.h"

#import <CoreText/CoreText.h>
#import <UIKit/UIKit.h>

#include <QtCore/QFile>
#include <QtCore/QLoggingCategory>
#include <QtGui/QFont>
#include <QtGui/QFontDatabase>
#include <QtGui/QGuiApplication>
#include <QtQml/QQmlComponent>
#include <QtQml/QQmlEngine>
#include <QtQuick/QQuickView>
#include <QtQuick/QQuickWindow>
#include <QtQuick/QSGRendererInterface>

#include <cstdlib>

void qml_register_types_Onegram_Material();

static id<OGMaterialImageSource> OGMaterialCurrentImageSource = nil;
static OGMaterialEngine *OGMaterialSharedEngine = nullptr;

static double OGMaterialMilliseconds()
{
    static const CFAbsoluteTime start = CFAbsoluteTimeGetCurrent();
    return (CFAbsoluteTimeGetCurrent() - start) * 1000.0;
}

void OGMaterialLog(const char *stage)
{
    NSLog(@"MATERIAL %.0f %s", OGMaterialMilliseconds(), stage);
}

static void OGMaterialMessageHandler(QtMsgType type, const QMessageLogContext &, const QString &message)
{
    static const char *const names[] = { "debug", "warning", "critical", "fatal", "info" };
    const char *name = type >= QtDebugMsg && type <= QtInfoMsg ? names[type] : "message";
    @autoreleasepool {
        NSLog(@"MATERIAL %.0f qt.%s %@", OGMaterialMilliseconds(), name, message.toNSString());
    }
}

static void OGMaterialSetDefaultEnvironment(const char *name, const char *value)
{
    if (std::getenv(name) == nullptr)
        setenv(name, value, 1);
}

static const char *const OGMaterialFontFaces[] = { "Regular", "Medium", "Bold" };

void OGMaterialEngine::prepareTextRendering()
{
    for (const char *face : OGMaterialFontFaces) {
        QFile file(QStringLiteral(":/Onegram/Material/Fonts/Roboto-%1.ttf").arg(QLatin1StringView(face)));
        if (!file.open(QIODevice::ReadOnly))
            continue;
        const QByteArray data = file.readAll();
        CFDataRef fontData = CFDataCreate(kCFAllocatorDefault, reinterpret_cast<const UInt8 *>(data.constData()), CFIndex(data.size()));
        CGDataProviderRef provider = CGDataProviderCreateWithCFData(fontData);
        CGFontRef graphicsFont = provider != nullptr ? CGFontCreateWithDataProvider(provider) : nullptr;
        if (graphicsFont != nullptr) {
            CTFontRef font = CTFontCreateWithGraphicsFont(graphicsFont, 15.0, nullptr, nullptr);
            CTFontDescriptorRef descriptor = CTFontCopyFontDescriptor(font);
            for (CFStringRef attributeName : { kCTFontTraitsAttribute, kCTFontFamilyNameAttribute, kCTFontStyleNameAttribute, kCTFontLanguagesAttribute }) {
                CFTypeRef attribute = CTFontDescriptorCopyAttribute(descriptor, attributeName);
                if (attribute != nullptr)
                    CFRelease(attribute);
            }
            UniChar character = 'A';
            CGGlyph glyph = 0;
            if (CTFontGetGlyphsForCharacters(font, &character, &glyph, 1)) {
                CGPathRef path = CTFontCreatePathForGlyph(font, glyph, nullptr);
                if (path != nullptr)
                    CGPathRelease(path);
            }
            CFRelease(descriptor);
            CFRelease(font);
            CGFontRelease(graphicsFont);
        }
        if (provider != nullptr)
            CGDataProviderRelease(provider);
        CFRelease(fontData);
    }
}

OGMaterialEngine *OGMaterialEngine::instance()
{
    if (OGMaterialSharedEngine == nullptr)
        OGMaterialSharedEngine = new OGMaterialEngine();
    return OGMaterialSharedEngine;
}

OGMaterialEngine::OGMaterialEngine()
    : m_engine(nullptr)
    , m_frameClock(nullptr)
{
    OGMaterialLog("engine.begin");
    qInstallMessageHandler(OGMaterialMessageHandler);

    OGMaterialSetDefaultEnvironment("QSG_RENDER_LOOP", "basic");
    QQuickWindow::setGraphicsApi(QSGRendererInterface::OpenGL);
    QLoggingCategory::setFilterRules(QStringLiteral("*.debug=false"));

    static int argc = 1;
    static char applicationName[] = "Onegram";
    static char *argv[] = { applicationName, nullptr };

    QGuiApplication::setApplicationName(QStringLiteral("Onegram"));
    QGuiApplication *application = new QGuiApplication(argc, argv);
    OGMaterialLog("application.created");
    m_frameClock = new OGMaterialFrameClock(application);
    m_frameClock->install();
    for (const char *face : OGMaterialFontFaces) {
        QFontDatabase::addApplicationFont(QStringLiteral(":/Onegram/Material/Fonts/Roboto-%1.ttf").arg(QLatin1StringView(face)));
        OGMaterialLog(face);
    }
    QGuiApplication::setFont(QFont(QStringLiteral("Roboto")));
    OGMaterialLog("fonts.loaded");
    QQuickWindow::setDefaultAlphaBuffer(false);
    QQuickWindow::setTextRenderType(QQuickWindow::NativeTextRendering);
    QGuiApplication::setQuitOnLastWindowClosed(false);

    qml_register_types_Onegram_Material();

    m_engine = new QQmlEngine(application);
    m_engine->setIncubationController(m_frameClock);
    m_engine->addImportPath(QStringLiteral("qrc:/"));
    m_engine->setPluginPathList(QStringList());
    m_engine->addImageProvider(QStringLiteral("onegram"), new OGMaterialImageProvider());
    m_engine->addImageProvider(OGMaterialPlayerCovers::providerName(), new OGMaterialPlayerCovers());
    OGMaterialLog("engine.created");
}

QQmlEngine *OGMaterialEngine::qmlEngine() const
{
    return m_engine;
}

void OGMaterialEngine::setContentMoving(bool moving)
{
    m_frameClock->setContentMoving(moving);
}

void OGMaterialEngine::prepareComponent(const QString &name, void (^completion)(void))
{
    QQmlComponent *component = m_preparedComponents.value(name);
    if (component == nullptr) {
        component = new QQmlComponent(m_engine, m_engine);
        m_preparedComponents.insert(name, component);
        component->loadFromModule(QStringLiteral("Onegram.Material"), name, QQmlComponent::Asynchronous);
    }
    if (completion == nil)
        return;
    void (^finished)(void) = [completion copy];
    if (!component->isLoading()) {
        dispatch_async(dispatch_get_main_queue(), finished);
        return;
    }
    QObject *observer = new QObject(component);
    QObject::connect(component, &QQmlComponent::statusChanged, observer, [observer, finished](QQmlComponent::Status status)
    {
        if (status == QQmlComponent::Loading)
            return;
        observer->deleteLater();
        dispatch_async(dispatch_get_main_queue(), finished);
    });
}

QWindow *OGMaterialEngine::hostWindowForView(UIView *view)
{
    UIView *hostView = [[UIView alloc] initWithFrame:view.bounds];
    hostView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    hostView.autoresizesSubviews = YES;
    [view addSubview:hostView];
    return QWindow::fromWinId(reinterpret_cast<WId>((__bridge void *)hostView));
}

void OGMaterialEngine::setViewVisible(QQuickView *view, bool visible)
{
    if (view == nullptr || view->isVisible() == visible)
        return;
    view->setVisible(visible);
}

void OGMaterialEngine::dispose(QQuickView *view, QWindow *hostWindow, QObject *model)
{
    if (model != nullptr)
        model->disconnect();
    dispatch_async(dispatch_get_main_queue(), ^
    {
        delete view;
        delete hostWindow;
        delete model;
    });
}

void OGMaterialEngine::setImageSource(id<OGMaterialImageSource> imageSource)
{
    OGMaterialCurrentImageSource = imageSource;
}

id<OGMaterialImageSource> OGMaterialEngine::imageSource()
{
    return OGMaterialCurrentImageSource;
}
