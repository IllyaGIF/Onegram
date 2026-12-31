#pragma once

#include "base/string_view.h"
#include "base/vector.h"
#include "paint/canvas_stroke.h"

#include "js/js.h"

namespace mh::script {

class CanvasPath {
public:
    enum class Verb : u32 { Reset, Move, Line, Quadratic, Cubic, Close, Rectangle, Ellipse, TangentArc, Count };
    enum class Rule : u32 { NonZero, EvenOdd, Rectangle, Count };

    using Shape = Vector<double, Pool::Raster>;

    struct Stroke {
        paint::CanvasStroke pen;
        double dashOffset;
        Span<const double> dash;
        bool transformed;
    };

    static js::ClassId registerClass(js::Runtime*);
    static js::Value create(js::Context*, js::ClassId);
    static CanvasPath* from(js::Value object, js::ClassId);

    struct Circle {
        double x;
        double y;
        double radius;
    };

    struct Extent {
        double left;
        double top;
        double right;
        double bottom;
    };

    static bool preservesCircles(const double* matrix);
    static const double* singleRectangle(Span<const double> commands);
    static const double* singleLine(Span<const double> commands);
    static bool extent(Span<const double> commands, Extent& output);
    static bool singleCircle(Span<const double> commands, Circle& circle);

    usize append(Span<const double> commands);
    void append(const CanvasPath& path, const double* matrix);
    void append(StringView pathData);
    void assign(Span<const double> commands);
    Span<const double> commands() const { return m_commands.span(); }
    void pack(Rule, Shape& output);
    void packStroke(const Stroke&, Shape& output);

private:
    class PenSpace;

    void appendLines(const PenSpace&, Shape& output) const;

    struct Ellipse {
        double x;
        double y;
        double radiusX;
        double radiusY;
        double rotation;
        double start;
        double end;
        bool reverse;
    };

    struct Subpath {
        usize start;
        usize count;
        bool closed;
    };

    void flatten();
    void run(Span<const double> commands);
    void begin();
    void continueSubpath();
    void addPoint(double x, double y);
    void addCurve(const double* controls, int count);
    void addRectangle(const double* corners);
    void addEllipse(const Ellipse&, const double* matrix);
    void addTangentArc(const double* numbers);
    void record(Verb, const double* numbers);
    void recordArc(const float* values, double fromX, double fromY);
    void recordSubpathStart(Verb first, const double* numbers);

    Shape m_commands;
    usize m_flattened { 0 };
    Shape m_points;
    Vector<Subpath, Pool::Raster> m_subpaths;
};

}
