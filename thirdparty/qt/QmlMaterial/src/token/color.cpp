#include "qml_material/token/color.hpp"

#include <QtGui/QGuiApplication>
#include <QStyleHints>

#include "qml_material/core/helper.hpp"
#include "qml_material/util/qml_util.hpp"

using namespace qcm;
using namespace qml_material;

namespace
{
constexpr QRgb BASE_COLOR { qRgb(190, 231, 253) };

struct RoleField {
    const char* name;
    QRgb MdScheme::* field;
};

constexpr RoleField ROLE_FIELDS[] = {
    { "primary", &MdScheme::primary },
    { "on_primary", &MdScheme::on_primary },
    { "primary_container", &MdScheme::primary_container },
    { "on_primary_container", &MdScheme::on_primary_container },
    { "primary_fixed", &MdScheme::primary_fixed },
    { "primary_fixed_dim", &MdScheme::primary_fixed_dim },
    { "on_primary_fixed", &MdScheme::on_primary_fixed },
    { "on_primary_fixed_variant", &MdScheme::on_primary_fixed_variant },
    { "secondary", &MdScheme::secondary },
    { "on_secondary", &MdScheme::on_secondary },
    { "secondary_container", &MdScheme::secondary_container },
    { "on_secondary_container", &MdScheme::on_secondary_container },
    { "secondary_fixed", &MdScheme::secondary_fixed },
    { "secondary_fixed_dim", &MdScheme::secondary_fixed_dim },
    { "on_secondary_fixed", &MdScheme::on_secondary_fixed },
    { "on_secondary_fixed_variant", &MdScheme::on_secondary_fixed_variant },
    { "tertiary", &MdScheme::tertiary },
    { "on_tertiary", &MdScheme::on_tertiary },
    { "tertiary_container", &MdScheme::tertiary_container },
    { "on_tertiary_container", &MdScheme::on_tertiary_container },
    { "tertiary_fixed", &MdScheme::tertiary_fixed },
    { "tertiary_fixed_dim", &MdScheme::tertiary_fixed_dim },
    { "on_tertiary_fixed", &MdScheme::on_tertiary_fixed },
    { "on_tertiary_fixed_variant", &MdScheme::on_tertiary_fixed_variant },
    { "error", &MdScheme::error },
    { "on_error", &MdScheme::on_error },
    { "error_container", &MdScheme::error_container },
    { "on_error_container", &MdScheme::on_error_container },
    { "background", &MdScheme::background },
    { "on_background", &MdScheme::on_background },
    { "surface", &MdScheme::surface },
    { "on_surface", &MdScheme::on_surface },
    { "surface_variant", &MdScheme::surface_variant },
    { "on_surface_variant", &MdScheme::on_surface_variant },
    { "outline", &MdScheme::outline },
    { "outline_variant", &MdScheme::outline_variant },
    { "shadow", &MdScheme::shadow },
    { "scrim", &MdScheme::scrim },
    { "inverse_surface", &MdScheme::inverse_surface },
    { "inverse_on_surface", &MdScheme::inverse_on_surface },
    { "inverse_primary", &MdScheme::inverse_primary },
    { "surface_1", &MdScheme::surface_1 },
    { "surface_2", &MdScheme::surface_2 },
    { "surface_3", &MdScheme::surface_3 },
    { "surface_4", &MdScheme::surface_4 },
    { "surface_5", &MdScheme::surface_5 },
    { "surface_dim", &MdScheme::surface_dim },
    { "surface_bright", &MdScheme::surface_bright },
    { "surface_container", &MdScheme::surface_container },
    { "surface_container_low", &MdScheme::surface_container_low },
    { "surface_container_lowest", &MdScheme::surface_container_lowest },
    { "surface_container_high", &MdScheme::surface_container_high },
    { "surface_container_highest", &MdScheme::surface_container_highest },
};

void applyRoles(MdScheme& scheme, const QVariantMap& roles) {
    for (const auto& role : ROLE_FIELDS) {
        const auto it = roles.constFind(QLatin1StringView(role.name));
        if (it == roles.cend()) continue;
        const auto color = it->value<QColor>();
        if (color.isValid()) scheme.*role.field = color.rgb();
    }
}
} // namespace

MdColorMgr::MdColorMgr(QObject* parent)
    : QObject(parent),
      m_accent_color(BASE_COLOR),
      m_mode(sysColorScheme()),
      m_last_mode(m_mode),
      m_scheme_type(Enum::PaletteType::PaletteNeutral),
      m_use_sys_color_scheme(true),
      m_use_sys_accent_color(false),
      m_update_depth(0),
      m_update_pending(false) {
    genScheme();
    connect(this, &Self::modeChanged, this, &Self::genScheme);
    connect(this, &Self::accentColorChanged, this, &Self::genScheme);
    connect(this, &Self::paletteTypeChanged, this, &Self::genScheme);
    connect(this, &Self::rolesChanged, this, &Self::genScheme);

    sysNotifyInit(*this);

    connect(this, &Self::useSysColorSMChanged, this, &Self::refrehFromSystem);
    connect(this, &Self::useSysAccentColorChanged, this, &Self::refrehFromSystem);
}

Enum::ThemeMode MdColorMgr::sysColorScheme() const { return ::sysColorScheme(); }
QColor          MdColorMgr::sysAccentColor() const { return ::sysAccentColor(); }

Enum::ThemeMode MdColorMgr::mode() const { return m_mode; }
void            MdColorMgr::setMode(Enum::ThemeMode v) {
    if (std::exchange(m_mode, v) != v) {
        Q_EMIT modeChanged(m_mode);
    }
}

QColor MdColorMgr::accentColor() const { return m_accent_color; }

bool MdColorMgr::useSysColorSM() const { return m_use_sys_color_scheme; };
bool MdColorMgr::useSysAccentColor() const { return m_use_sys_accent_color; };
auto MdColorMgr::paletteType() const -> Enum::PaletteType { return m_scheme_type; }
void MdColorMgr::setPaletteType(Enum::PaletteType t) {
    if (std::exchange(m_scheme_type, t) != t) {
        paletteTypeChanged();
    }
}

void MdColorMgr::setAccentColor(QColor v) {
    if (std::exchange(m_accent_color, v) != v) {
        Q_EMIT accentColorChanged(m_accent_color);
    }
}

void MdColorMgr::setUseSysColorSM(bool v) {
    if (std::exchange(m_use_sys_color_scheme, v) != v) {
        Q_EMIT useSysColorSMChanged();
    }
}

void MdColorMgr::setUseSysAccentColor(bool v) {
    if (std::exchange(m_use_sys_accent_color, v) != v) {
        Q_EMIT useSysAccentColorChanged();
    }
}

const QVariantMap& MdColorMgr::roles() const { return m_roles; }
void               MdColorMgr::setRoles(const QVariantMap& v) {
    if (m_roles != v) {
        m_roles = v;
        Q_EMIT rolesChanged();
    }
}

void MdColorMgr::beginUpdate() { ++m_update_depth; }

void MdColorMgr::endUpdate() {
    if (m_update_depth == 0 || --m_update_depth > 0) return;
    if (std::exchange(m_update_pending, false)) genScheme();
}

QColor MdColorMgr::getOn(QColor in) const {
    const auto& s = m_scheme.value();
    const QRgb  v = in.rgb();

    if (v == s.primary) return s.on_primary;
    if (v == s.primary_container) return s.on_primary_container;
    if (v == s.primary_fixed || v == s.primary_fixed_dim) return s.on_primary_fixed;
    if (v == s.secondary) return s.on_secondary;
    if (v == s.secondary_container) return s.on_secondary_container;
    if (v == s.secondary_fixed || v == s.secondary_fixed_dim) return s.on_secondary_fixed;
    if (v == s.tertiary) return s.on_tertiary;
    if (v == s.tertiary_container) return s.on_tertiary_container;
    if (v == s.tertiary_fixed || v == s.tertiary_fixed_dim) return s.on_tertiary_fixed;
    if (v == s.error) return s.on_error;
    if (v == s.error_container) return s.on_error_container;
    if (v == s.inverse_surface || v == s.inverse_primary) return s.inverse_on_surface;
    if (v == s.surface_variant) return s.on_surface_variant;
    if (v == s.background) return s.on_background;

    // surface / surface_container_* / surface_1..5 all share on_surface
    return s.on_surface;
}

void MdColorMgr::genSchemeImpl(Enum::ThemeMode mode) {
    if (m_update_depth > 0) {
        m_update_pending = true;
        return;
    }
    auto scheme = mode == Enum::ThemeMode::Light
                      ? material_light_color_scheme(m_accent_color.rgb(), paletteType())
                      : material_dark_color_scheme(m_accent_color.rgb(), paletteType());
    applyRoles(scheme, m_roles);
    m_last_mode = mode;
    const QPointer<MdColorMgr> guard(this);
    m_scheme = std::move(scheme);
    if (guard) Q_EMIT schemeChanged();
}

void MdColorMgr::genScheme() {
    auto m = useSysColorSM() ? sysColorScheme() : mode();
    genSchemeImpl(m);
}

void MdColorMgr::refrehFromSystem() {
    if (useSysColorSM()) {
        genSchemeImpl(sysColorScheme());
    } else {
        if (m_last_mode != mode()) {
            genScheme();
        }
    }

    if (useSysAccentColor()) {
        setAccentColor(sysAccentColor());
    }
}

void MdColorMgr::selectFromImage(const QImage& image) {
    auto color = color_from_image(image);
    setUseSysAccentColor(false);
    setAccentColor(color);
}

#include <qml_material/token/moc_color.cpp>
