#pragma once

#import <QuartzCore/QuartzCore.h>

#include <QtCore/QAnimationDriver>
#include <QtQml/QQmlIncubationController>

@class OGMaterialFrameLinkTarget;

class OGMaterialFrameClock : public QAnimationDriver, public QQmlIncubationController
{
public:
    explicit OGMaterialFrameClock(QObject *parent);
    ~OGMaterialFrameClock() override;

    qint64 elapsed() const override;
    void displayFrame(CFTimeInterval presentationTime);
    void setContentMoving(bool moving);

protected:
    void start() override;
    void stop() override;
    void incubatingObjectCountChanged(int count) override;

private:
    void updateLink();

    OGMaterialFrameLinkTarget *m_target;
    CADisplayLink *m_link;
    CFTimeInterval m_startTime;
    qint64 m_elapsed;
    bool m_contentMoving;
};
