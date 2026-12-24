#include "OGMaterialImageProvider.h"
#include "OGMaterialConversion.h"
#include "OGMaterialEngine.h"

#import "OGMaterial.h"

#include <QtCore/QMutex>
#include <QtCore/QMutexLocker>

#include <memory>

namespace {

class OGMaterialImageResponse;

struct OGMaterialImageRequestState
{
    QMutex mutex;
    OGMaterialImageResponse *response = nullptr;
    bool finished = false;
    bool cancelled = false;
    id<OGMaterialImageSource> source = nil;
    id token = nil;
};

void OGMaterialReleaseImageRequest(const std::shared_ptr<OGMaterialImageRequestState> &state, bool cancel)
{
    id<OGMaterialImageSource> source = state->source;
    id token = state->token;
    state->source = nil;
    state->token = nil;
    if (cancel && source != nil && token != nil)
        [source materialCancelImageRequest:token];
}

class OGMaterialImageResponse : public QQuickImageResponse
{
public:
    OGMaterialImageResponse()
        : m_state(std::make_shared<OGMaterialImageRequestState>())
    {
        m_state->response = this;
    }

    ~OGMaterialImageResponse() override
    {
        QMutexLocker locker(&m_state->mutex);
        m_state->response = nullptr;
    }

    std::shared_ptr<OGMaterialImageRequestState> state() const
    {
        return m_state;
    }

    QQuickTextureFactory *textureFactory() const override
    {
        QMutexLocker locker(&m_state->mutex);
        return QQuickTextureFactory::textureFactoryForImage(m_image);
    }

    QString errorString() const override
    {
        QMutexLocker locker(&m_state->mutex);
        return m_error;
    }

    void cancel() override
    {
        std::shared_ptr<OGMaterialImageRequestState> state = m_state;
        {
            QMutexLocker locker(&state->mutex);
            if (state->finished)
                return;
            state->cancelled = true;
        }
        dispatch_async(dispatch_get_main_queue(), ^
        {
            OGMaterialReleaseImageRequest(state, true);
        });
        finish(state, QImage(), QStringLiteral("Cancelled"));
    }

    static void finish(const std::shared_ptr<OGMaterialImageRequestState> &state, const QImage &image, const QString &error)
    {
        QMutexLocker locker(&state->mutex);
        if (state->finished || state->response == nullptr)
            return;
        state->finished = true;
        state->response->m_image = image;
        state->response->m_error = image.isNull() && error.isEmpty() ? QStringLiteral("Image unavailable") : error;
        Q_EMIT state->response->finished();
    }

private:
    std::shared_ptr<OGMaterialImageRequestState> m_state;
    QImage m_image;
    QString m_error;
};

dispatch_queue_t OGMaterialImageConversionQueue()
{
    static dispatch_queue_t queue = nullptr;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        queue = dispatch_queue_create("dev.IllyaGIF.Onegram.material-images", nullptr);
    });
    return queue;
}

QString OGMaterialImageUri(const QString &identifier)
{
    const qsizetype separator = identifier.indexOf(QLatin1Char('/'));
    if (separator <= 0)
        return QString();
    return QString::fromUtf8(QByteArray::fromBase64(identifier.mid(separator + 1).toLatin1()));
}

bool OGMaterialPhotoCorners(const QString &identifier, OGMaterialImageCorners *corners)
{
    const QStringList parts = identifier.section(QLatin1Char('/'), 0, 0).split(QLatin1Char('-'));
    if (parts.size() != 5 || parts.first() != QLatin1String("photo"))
        return false;
    corners->topLeft = parts.at(1).toInt();
    corners->topRight = parts.at(2).toInt();
    corners->bottomRight = parts.at(3).toInt();
    corners->bottomLeft = parts.at(4).toInt();
    return true;
}

bool OGMaterialImageRequestActive(const std::shared_ptr<OGMaterialImageRequestState> &state)
{
    QMutexLocker locker(&state->mutex);
    return !state->cancelled && !state->finished && state->response != nullptr;
}

}

QQuickImageResponse *OGMaterialImageProvider::requestImageResponse(const QString &identifier, const QSize &requestedSize)
{
    OGMaterialImageResponse *response = new OGMaterialImageResponse();
    std::shared_ptr<OGMaterialImageRequestState> state = response->state();
    const QString uri = OGMaterialImageUri(identifier);
    if (uri.isEmpty())
    {
        OGMaterialImageResponse::finish(state, QImage(), QStringLiteral("Invalid image identifier"));
        return response;
    }

    const QSize size = requestedSize;
    OGMaterialImageCorners corners;
    const bool photo = OGMaterialPhotoCorners(identifier, &corners);
    dispatch_async(dispatch_get_main_queue(), ^
    {
        if (!OGMaterialImageRequestActive(state))
            return;

        id<OGMaterialImageSource> source = OGMaterialEngine::imageSource();
        if (source == nil)
        {
            OGMaterialImageResponse::finish(state, QImage(), QStringLiteral("No image source"));
            return;
        }

        __block bool completed = false;
        id token = [source materialImageForUri:uri.toNSString() size:CGSizeMake(size.width(), size.height()) completion:^(UIImage *image)
        {
            completed = true;
            OGMaterialReleaseImageRequest(state, false);
            dispatch_async(OGMaterialImageConversionQueue(), ^
            {
                if (!OGMaterialImageRequestActive(state))
                    return;
                @autoreleasepool {
                    OGMaterialImageResponse::finish(state, photo ? OGMaterialPhotoFromUIImage(image, size, corners) : OGMaterialImageFromUIImage(image, size), QString());
                }
            });
        }];

        if (completed || token == nil)
            return;
        if (!OGMaterialImageRequestActive(state))
        {
            [source materialCancelImageRequest:token];
            return;
        }
        state->source = source;
        state->token = token;
    });
    return response;
}
