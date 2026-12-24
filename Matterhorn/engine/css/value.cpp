#include "css/value.h"

namespace mh::css {

namespace {

struct UnitName {
    const char* name;
    Unit unit;
};

const UnitName kUnits[] = {
    { "px", Unit::Px },
    { "em", Unit::Em },
    { "rem", Unit::Rem },
    { "ex", Unit::Ex },
    { "rex", Unit::Rex },
    { "ch", Unit::Ch },
    { "rch", Unit::Rch },
    { "cap", Unit::Cap },
    { "rcap", Unit::Rcap },
    { "ic", Unit::Ic },
    { "ric", Unit::Ric },
    { "lh", Unit::Lh },
    { "rlh", Unit::Rlh },
    { "vw", Unit::Vw },
    { "vh", Unit::Vh },
    { "vmin", Unit::Vmin },
    { "vmax", Unit::Vmax },
    { "vi", Unit::Vi },
    { "vb", Unit::Vb },
    { "svw", Unit::Vw },
    { "svh", Unit::Vh },
    { "svmin", Unit::Vmin },
    { "svmax", Unit::Vmax },
    { "svi", Unit::Vi },
    { "svb", Unit::Vb },
    { "lvw", Unit::Vw },
    { "lvh", Unit::Vh },
    { "lvmin", Unit::Vmin },
    { "lvmax", Unit::Vmax },
    { "lvi", Unit::Vi },
    { "lvb", Unit::Vb },
    { "dvw", Unit::Vw },
    { "dvh", Unit::Vh },
    { "dvmin", Unit::Vmin },
    { "dvmax", Unit::Vmax },
    { "dvi", Unit::Vi },
    { "dvb", Unit::Vb },
    { "cqw", Unit::Cqw },
    { "cqh", Unit::Cqh },
    { "cqi", Unit::Cqi },
    { "cqb", Unit::Cqb },
    { "cqmin", Unit::Cqmin },
    { "cqmax", Unit::Cqmax },
    { "cm", Unit::Cm },
    { "mm", Unit::Mm },
    { "q", Unit::Q },
    { "in", Unit::In },
    { "pt", Unit::Pt },
    { "pc", Unit::Pc },
    { "deg", Unit::Deg },
    { "grad", Unit::Grad },
    { "rad", Unit::Rad },
    { "turn", Unit::Turn },
    { "s", Unit::S },
    { "ms", Unit::Ms },
    { "hz", Unit::Hz },
    { "khz", Unit::Khz },
    { "dpi", Unit::Dpi },
    { "dpcm", Unit::Dpcm },
    { "dppx", Unit::Dppx },
    { "x", Unit::Dppx },
    { "fr", Unit::Fr },
};

}

UnitCategory unitCategory(Unit unit)
{
    switch (unit) {
    case Unit::Number:
        return UnitCategory::Number;
    case Unit::Percent:
        return UnitCategory::Percent;
    case Unit::Deg:
    case Unit::Grad:
    case Unit::Rad:
    case Unit::Turn:
        return UnitCategory::Angle;
    case Unit::S:
    case Unit::Ms:
        return UnitCategory::Time;
    case Unit::Hz:
    case Unit::Khz:
        return UnitCategory::Frequency;
    case Unit::Dpi:
    case Unit::Dpcm:
    case Unit::Dppx:
        return UnitCategory::Resolution;
    case Unit::Fr:
        return UnitCategory::Flex;
    default:
        return UnitCategory::Length;
    }
}

bool lookupUnit(StringView name, Unit& unit)
{
    for (const UnitName& entry : kUnits) {
        if (name.equalsIgnoringAsciiCase(StringView::fromCString(entry.name))) {
            unit = entry.unit;
            return true;
        }
    }
    return false;
}

StringView unitName(Unit unit)
{
    if (unit == Unit::Percent)
        return StringView("%");
    for (const UnitName& entry : kUnits) {
        if (entry.unit == unit)
            return StringView::fromCString(entry.name);
    }
    return StringView();
}

bool isAbsoluteLengthUnit(Unit unit)
{
    switch (unit) {
    case Unit::Px:
    case Unit::Cm:
    case Unit::Mm:
    case Unit::Q:
    case Unit::In:
    case Unit::Pt:
    case Unit::Pc:
        return true;
    default:
        return false;
    }
}

double absoluteLengthToPixels(double value, Unit unit)
{
    switch (unit) {
    case Unit::Px:
        return value;
    case Unit::Cm:
        return value * 96.0 / 2.54;
    case Unit::Mm:
        return value * 96.0 / 25.4;
    case Unit::Q:
        return value * 96.0 / 101.6;
    case Unit::In:
        return value * 96.0;
    case Unit::Pt:
        return value * 96.0 / 72.0;
    case Unit::Pc:
        return value * 16.0;
    default:
        return value;
    }
}

double canonicalAngle(double value, Unit unit)
{
    switch (unit) {
    case Unit::Grad:
        return value * 0.9;
    case Unit::Rad:
        return value * 57.29577951308232;
    case Unit::Turn:
        return value * 360.0;
    default:
        return value;
    }
}

double canonicalTime(double value, Unit unit)
{
    return unit == Unit::S ? value * 1000.0 : value;
}

}
