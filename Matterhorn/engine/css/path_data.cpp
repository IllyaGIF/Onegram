#include "css/path_data.h"

namespace mh::css {

namespace {

bool isPathWhitespace(char c)
{
    return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f';
}

bool isCommand(char c)
{
    switch (c) {
    case 'M':
    case 'm':
    case 'L':
    case 'l':
    case 'H':
    case 'h':
    case 'V':
    case 'v':
    case 'C':
    case 'c':
    case 'S':
    case 's':
    case 'Q':
    case 'q':
    case 'T':
    case 't':
    case 'A':
    case 'a':
    case 'Z':
    case 'z':
        return true;
    default:
        return false;
    }
}

}

PathDataParser::PathDataParser(StringView data)
    : m_data(data)
{
}

void PathDataParser::skipWhitespace()
{
    while (m_position < m_data.length() && isPathWhitespace(m_data[m_position]))
        ++m_position;
}

bool PathDataParser::skipSeparators()
{
    skipWhitespace();
    if (m_position < m_data.length() && m_data[m_position] == ',') {
        ++m_position;
        skipWhitespace();
        return true;
    }
    return false;
}

bool PathDataParser::number(double& value)
{
    usize index = m_position;
    usize length = m_data.length();
    double sign = 1;
    if (index < length && (m_data[index] == '+' || m_data[index] == '-')) {
        sign = m_data[index] == '-' ? -1 : 1;
        ++index;
    }
    double integer = 0;
    bool digits = false;
    while (index < length && isAsciiDigit(m_data[index])) {
        integer = integer * 10 + (m_data[index] - '0');
        ++index;
        digits = true;
    }
    double fraction = 0;
    if (index < length && m_data[index] == '.') {
        ++index;
        double scale = 0.1;
        bool fractionDigits = false;
        while (index < length && isAsciiDigit(m_data[index])) {
            fraction += (m_data[index] - '0') * scale;
            scale *= 0.1;
            ++index;
            fractionDigits = true;
        }
        if (!fractionDigits)
            return false;
        digits = true;
    }
    if (!digits)
        return false;
    double result = integer + fraction;
    if (index < length && (m_data[index] == 'e' || m_data[index] == 'E')) {
        usize exponentStart = index + 1;
        usize cursor = exponentStart;
        double exponentSign = 1;
        if (cursor < length && (m_data[cursor] == '+' || m_data[cursor] == '-')) {
            exponentSign = m_data[cursor] == '-' ? -1 : 1;
            ++cursor;
        }
        if (cursor < length && isAsciiDigit(m_data[cursor])) {
            int exponent = 0;
            while (cursor < length && isAsciiDigit(m_data[cursor])) {
                if (exponent < 400)
                    exponent = exponent * 10 + (m_data[cursor] - '0');
                ++cursor;
            }
            double factor = 1;
            double base = 10;
            int power = exponent;
            while (power) {
                if (power & 1)
                    factor *= base;
                base *= base;
                power >>= 1;
            }
            result = exponentSign < 0 ? result / factor : result * factor;
            index = cursor;
        }
    }
    value = sign * result;
    m_position = index;
    return true;
}

bool PathDataParser::flag(double& value)
{
    if (m_position >= m_data.length())
        return false;
    char c = m_data[m_position];
    if (c != '0' && c != '1')
        return false;
    value = c - '0';
    ++m_position;
    return true;
}

bool PathDataParser::next(PathSegment& segment)
{
    if (m_failed)
        return false;
    skipWhitespace();
    if (m_position >= m_data.length())
        return false;
    char c = m_data[m_position];
    bool explicitCommand = isCommand(c);
    if (explicitCommand) {
        ++m_position;
        m_command = c;
    } else {
        if (!m_command || m_command == 'Z' || m_command == 'z') {
            m_failed = true;
            return false;
        }
        if (m_command == 'M')
            m_command = 'L';
        else if (m_command == 'm')
            m_command = 'l';
    }
    if (!m_started && m_command != 'M' && m_command != 'm') {
        m_failed = true;
        return false;
    }
    m_started = true;
    char upper = static_cast<char>(m_command & ~0x20);
    bool relative = m_command != upper;
    double baseX = relative ? m_currentX : 0;
    double baseY = relative ? m_currentY : 0;
    double arguments[7];
    u32 count = 0;
    switch (upper) {
    case 'Z':
        count = 0;
        break;
    case 'H':
    case 'V':
        count = 1;
        break;
    case 'M':
    case 'L':
    case 'T':
        count = 2;
        break;
    case 'S':
    case 'Q':
        count = 4;
        break;
    case 'C':
        count = 6;
        break;
    case 'A':
        count = 7;
        break;
    default:
        m_failed = true;
        return false;
    }
    skipWhitespace();
    for (u32 index = 0; index < count; ++index) {
        if (index)
            skipSeparators();
        bool parsed = upper == 'A' && (index == 3 || index == 4) ? flag(arguments[index]) : number(arguments[index]);
        if (!parsed) {
            m_failed = true;
            return false;
        }
    }
    if (count)
        skipSeparators();
    for (float& value : segment.values)
        value = 0;
    char previous = static_cast<char>(m_previous & ~0x20);
    switch (upper) {
    case 'Z':
        segment.command = PathCommand::Close;
        m_currentX = m_startX;
        m_currentY = m_startY;
        break;
    case 'M':
        segment.command = PathCommand::MoveTo;
        m_currentX = baseX + arguments[0];
        m_currentY = baseY + arguments[1];
        m_startX = m_currentX;
        m_startY = m_currentY;
        segment.values[0] = static_cast<float>(m_currentX);
        segment.values[1] = static_cast<float>(m_currentY);
        break;
    case 'L':
    case 'H':
    case 'V':
        segment.command = PathCommand::LineTo;
        if (upper == 'L') {
            m_currentX = baseX + arguments[0];
            m_currentY = baseY + arguments[1];
        } else if (upper == 'H') {
            m_currentX = baseX + arguments[0];
        } else {
            m_currentY = baseY + arguments[0];
        }
        segment.values[0] = static_cast<float>(m_currentX);
        segment.values[1] = static_cast<float>(m_currentY);
        break;
    case 'C':
    case 'S': {
        segment.command = PathCommand::CubicTo;
        double x1;
        double y1;
        u32 offset = 0;
        if (upper == 'C') {
            x1 = baseX + arguments[0];
            y1 = baseY + arguments[1];
            offset = 2;
        } else if (previous == 'C' || previous == 'S') {
            x1 = 2 * m_currentX - m_controlX;
            y1 = 2 * m_currentY - m_controlY;
        } else {
            x1 = m_currentX;
            y1 = m_currentY;
        }
        double x2 = baseX + arguments[offset];
        double y2 = baseY + arguments[offset + 1];
        double x = baseX + arguments[offset + 2];
        double y = baseY + arguments[offset + 3];
        segment.values[0] = static_cast<float>(x1);
        segment.values[1] = static_cast<float>(y1);
        segment.values[2] = static_cast<float>(x2);
        segment.values[3] = static_cast<float>(y2);
        segment.values[4] = static_cast<float>(x);
        segment.values[5] = static_cast<float>(y);
        m_controlX = x2;
        m_controlY = y2;
        m_currentX = x;
        m_currentY = y;
        break;
    }
    case 'Q':
    case 'T': {
        segment.command = PathCommand::QuadTo;
        double x1;
        double y1;
        u32 offset = 0;
        if (upper == 'Q') {
            x1 = baseX + arguments[0];
            y1 = baseY + arguments[1];
            offset = 2;
        } else if (previous == 'Q' || previous == 'T') {
            x1 = 2 * m_currentX - m_controlX;
            y1 = 2 * m_currentY - m_controlY;
        } else {
            x1 = m_currentX;
            y1 = m_currentY;
        }
        double x = baseX + arguments[offset];
        double y = baseY + arguments[offset + 1];
        segment.values[0] = static_cast<float>(x1);
        segment.values[1] = static_cast<float>(y1);
        segment.values[2] = static_cast<float>(x);
        segment.values[3] = static_cast<float>(y);
        m_controlX = x1;
        m_controlY = y1;
        m_currentX = x;
        m_currentY = y;
        break;
    }
    case 'A':
        segment.command = PathCommand::ArcTo;
        for (u32 index = 0; index < 5; ++index)
            segment.values[index] = static_cast<float>(arguments[index]);
        m_currentX = baseX + arguments[5];
        m_currentY = baseY + arguments[6];
        segment.values[5] = static_cast<float>(m_currentX);
        segment.values[6] = static_cast<float>(m_currentY);
        break;
    default:
        break;
    }
    m_previous = m_command;
    return true;
}

bool validatePathData(StringView data)
{
    PathDataParser parser(data);
    PathSegment segment;
    u32 count = 0;
    while (parser.next(segment))
        ++count;
    return !parser.failed() && count > 0;
}

}
