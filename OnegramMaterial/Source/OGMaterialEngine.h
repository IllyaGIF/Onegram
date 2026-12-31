#pragma once

#import <UIKit/UIKit.h>

#include <QtCore/QHash>
#include <QtCore/QString>

@protocol OGMaterialImageSource;

class OGMaterialFrameClock;
class QObject;
class QQmlComponent;
class QQmlEngine;
class QQuickView;
class QWindow;

void OGMaterialLog(const char *stage);

class OGMaterialEngine
{
public:
    static OGMaterialEngine *instance();
    static void prepareTextRendering();

    QQmlEngine *qmlEngine() const;
    void prepareComponent(const QString &name, void (^completion)(void) = nil);
    void setContentMoving(bool moving);

    static QWindow *hostWindowForView(UIView *view);
    static void setViewVisible(QQuickView *view, bool visible);
    static void dispose(QQuickView *view, QWindow *hostWindow, QObject *model);

    static void setImageSource(id<OGMaterialImageSource> imageSource);
    static id<OGMaterialImageSource> imageSource();

private:
    OGMaterialEngine();

    QQmlEngine *m_engine;
    OGMaterialFrameClock *m_frameClock;
    QHash<QString, QQmlComponent *> m_preparedComponents;
};
