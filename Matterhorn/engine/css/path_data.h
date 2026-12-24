#pragma once

#include "base/string_view.h"

namespace mh::css {

enum class PathCommand : u8 {
    MoveTo,
    LineTo,
    CubicTo,
    QuadTo,
    ArcTo,
    Close,
};

struct PathSegment {
    float values[7];
    PathCommand command;
};

class PathDataParser {
public:
    explicit PathDataParser(StringView data);

    bool next(PathSegment& segment);
    bool failed() const { return m_failed; }

private:
    bool number(double& value);
    bool flag(double& value);
    bool skipSeparators();
    void skipWhitespace();

    StringView m_data;
    usize m_position { 0 };
    char m_command { 0 };
    bool m_started { false };
    bool m_failed { false };
    double m_currentX { 0 };
    double m_currentY { 0 };
    double m_startX { 0 };
    double m_startY { 0 };
    double m_controlX { 0 };
    double m_controlY { 0 };
    char m_previous { 0 };
};

bool validatePathData(StringView data);

}
