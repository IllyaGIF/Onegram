#pragma once

#include <QtCore/QObject>
#include <QtCore/QVariantMap>
#include <QtGui/QImage>
#include <QtQml/QQmlPropertyMap>
#include <QtQml/qqmlregistration.h>

class OGMaterialPlayer : public QObject
{
    Q_OBJECT
    QML_NAMED_ELEMENT(MaterialPlayer)
    QML_UNCREATABLE("Created by the host application")
    Q_PROPERTY(QQmlPropertyMap *state READ state CONSTANT FINAL)
    Q_PROPERTY(QString cover READ cover NOTIFY coverChanged FINAL)
    Q_PROPERTY(QVariantMap palette READ palette NOTIFY paletteChanged FINAL)

public:
    explicit OGMaterialPlayer(QObject *parent = nullptr);
    ~OGMaterialPlayer() override;

    QQmlPropertyMap *state() const;
    QString cover() const;
    QVariantMap palette() const;

    void setStateValue(const QString &key, const QVariant &value);
    void setCover(const QImage &image);
    void setCoverSeed(QRgb seed, bool hasSeed);

    Q_INVOKABLE void trigger(const QString &action, const QVariantMap &payload = QVariantMap());

Q_SIGNALS:
    void actionTriggered(const QString &action, const QVariantMap &payload);
    void coverChanged();
    void paletteChanged();

private:
    bool usesCoverSeed() const;
    void updatePalette();

    QQmlPropertyMap *m_state;
    QString m_cover;
    QVariantMap m_palette;
    QRgb m_coverSeed;
    bool m_hasCoverSeed;
};
