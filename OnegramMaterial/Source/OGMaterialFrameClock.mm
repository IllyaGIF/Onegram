#include "OGMaterialFrameClock.h"

#include <cmath>

static const int OGMaterialMovingIncubationMilliseconds = 3;
static const int OGMaterialRestingIncubationMilliseconds = 8;

@interface OGMaterialFrameLinkTarget : NSObject
{
@public
    OGMaterialFrameClock *_clock;
}

- (void)displayLinkFired:(CADisplayLink *)link;

@end

@implementation OGMaterialFrameLinkTarget

- (void)displayLinkFired:(CADisplayLink *)link
{
    _clock->displayFrame(link.timestamp + link.duration);
}

@end

OGMaterialFrameClock::OGMaterialFrameClock(QObject *parent)
    : QAnimationDriver(parent)
    , m_target([[OGMaterialFrameLinkTarget alloc] init])
    , m_link(nil)
    , m_startTime(0.0)
    , m_elapsed(0)
    , m_contentMoving(false)
{
    m_target->_clock = this;
    m_link = [CADisplayLink displayLinkWithTarget:m_target selector:@selector(displayLinkFired:)];
    m_link.paused = YES;
    [m_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

OGMaterialFrameClock::~OGMaterialFrameClock()
{
    [m_link invalidate];
}

qint64 OGMaterialFrameClock::elapsed() const
{
    return isRunning() ? m_elapsed : 0;
}

void OGMaterialFrameClock::start()
{
    m_startTime = CACurrentMediaTime();
    m_elapsed = 0;
    QAnimationDriver::start();
    updateLink();
}

void OGMaterialFrameClock::stop()
{
    QAnimationDriver::stop();
    updateLink();
}

void OGMaterialFrameClock::incubatingObjectCountChanged(int)
{
    updateLink();
}

void OGMaterialFrameClock::displayFrame(CFTimeInterval presentationTime)
{
    if (isRunning())
    {
        m_elapsed = qMax(m_elapsed, qint64(std::lround((presentationTime - m_startTime) * 1000.0)));
        advance();
    }
    if (incubatingObjectCount() > 0)
        incubateFor(isRunning() || m_contentMoving ? OGMaterialMovingIncubationMilliseconds : OGMaterialRestingIncubationMilliseconds);
    updateLink();
}

void OGMaterialFrameClock::setContentMoving(bool moving)
{
    m_contentMoving = moving;
}

void OGMaterialFrameClock::updateLink()
{
    m_link.paused = !isRunning() && incubatingObjectCount() == 0;
}
