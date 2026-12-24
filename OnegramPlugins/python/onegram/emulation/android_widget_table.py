from onegram import jvm
from onegram.emulation.android_view import MeasureSpec, View, ViewGroup
from onegram.emulation.android_widget import LinearLayout
from onegram.jvm import java_class


@java_class('android.widget.TableRow$LayoutParams')
class TableRowLayoutParams(LinearLayout.LayoutParams):
    def __init__(self, width=-1, height=-2, weight=0.0):
        source = width
        LinearLayout.LayoutParams.__init__(self, width, height, weight)
        self.column = getattr(source, 'column', -1)
        self.span = getattr(source, 'span', 1)


@java_class('android.widget.TableRow')
class TableRow(LinearLayout):
    LayoutParams = TableRowLayoutParams

    def generateDefaultLayoutParams(self):
        return TableRowLayoutParams()

    def checkLayoutParams(self, params):
        return isinstance(params, TableRowLayoutParams)

    def generateLayoutParams(self, params):
        return TableRowLayoutParams(params)

    def getVirtualChildAt(self, index):
        return self.getChildAt(index)

    def getVirtualChildCount(self):
        return self.getChildCount()

    def _columns(self):
        column = 0
        for child in self._children:
            if child.getVisibility() == View.GONE:
                continue
            params = child.getLayoutParams()
            column = params.column if params.column >= 0 else column
            span = max(1, int(params.span))
            yield column, span, child, params
            column += span

    def _place(self, widths, height_spec):
        height = 0
        for column, span, child, params in self._columns():
            width = max(0, sum(widths[column:column + span]) - params.leftMargin - params.rightMargin)
            child.measure(MeasureSpec.makeMeasureSpec(width, MeasureSpec.EXACTLY),
                          ViewGroup.getChildMeasureSpec(height_spec, params.topMargin + params.bottomMargin, params.height if params.height >= 0 else -2))
            height = max(height, child.getMeasuredHeight() + params.topMargin + params.bottomMargin)
        for column, span, child, params in self._columns():
            if params.height == -1:
                child.measure(MeasureSpec.makeMeasureSpec(child.getMeasuredWidth(), MeasureSpec.EXACTLY),
                              MeasureSpec.makeMeasureSpec(max(0, height - params.topMargin - params.bottomMargin), MeasureSpec.EXACTLY))
        height += self.getPaddingTop() + self.getPaddingBottom()
        self.setMeasuredDimension(sum(widths), height)
        self._column_widths = widths
        return height

    def onMeasure(self, width_spec, height_spec):
        widths = self.__dict__.get('_column_widths')
        if widths is not None and isinstance(self.getParent(), TableLayout):
            self._place(widths, height_spec)
        else:
            LinearLayout.onMeasure(self, width_spec, height_spec)

    def onLayout(self, changed, left, top, right, bottom):
        widths = self.__dict__.get('_column_widths')
        if widths is None:
            LinearLayout.onLayout(self, changed, left, top, right, bottom)
            return
        for column, span, child, params in self._columns():
            x = sum(widths[:column]) + params.leftMargin
            y = self.getPaddingTop() + params.topMargin
            child.layout(x, y, x + child.getMeasuredWidth(), y + child.getMeasuredHeight())


@java_class('android.widget.TableLayout')
class TableLayout(LinearLayout):
    LayoutParams = jvm.register(type('LayoutParams', (LinearLayout.LayoutParams,), {'__module__': 'android.widget.TableLayout'}), 'android.widget.TableLayout$LayoutParams')

    def __init__(self, context=None, attributes=None):
        LinearLayout.__init__(self, context, attributes)
        self.setOrientation(LinearLayout.VERTICAL)
        self._stretch = set()
        self._shrink = set()
        self._stretch_all = False
        self._shrink_all = False

    def setColumnStretchable(self, column, value):
        (self._stretch.add if value else self._stretch.discard)(int(column))
        self.requestLayout()

    def isColumnStretchable(self, column):
        return self._stretch_all or int(column) in self._stretch

    def setColumnShrinkable(self, column, value):
        (self._shrink.add if value else self._shrink.discard)(int(column))
        self.requestLayout()

    def isColumnShrinkable(self, column):
        return self._shrink_all or int(column) in self._shrink

    def setStretchAllColumns(self, value):
        self._stretch_all = bool(value)
        self.requestLayout()

    def setShrinkAllColumns(self, value):
        self._shrink_all = bool(value)
        self.requestLayout()

    def _rows(self):
        return [child for child in self._children if isinstance(child, TableRow) and child.getVisibility() != View.GONE]

    def _measure_columns(self, available, exact):
        widths = []
        for row in self._rows():
            for column, span, child, params in row._columns():
                widths.extend([0] * (column + span - len(widths)))
                if span != 1:
                    continue
                child.measure(ViewGroup.getChildMeasureSpec(MeasureSpec.makeMeasureSpec(available, MeasureSpec.AT_MOST), 0, params.width if params.width > 0 else -2),
                              MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED))
                widths[column] = max(widths[column], child.getMeasuredWidth() + params.leftMargin + params.rightMargin)
        difference = available - sum(widths)
        columns = [index for index in range(len(widths)) if self.isColumnStretchable(index)] if difference > 0 and exact else \
            [index for index in range(len(widths)) if self.isColumnShrinkable(index) or self.isColumnStretchable(index)] if difference < 0 else []
        for position, index in enumerate(columns):
            share = int(difference / (len(columns) - position))
            updated = max(0, widths[index] + share)
            difference -= updated - widths[index]
            widths[index] = updated
        return widths

    def onMeasure(self, width_spec, height_spec):
        available = max(0, MeasureSpec.getSize(width_spec) - self.getPaddingLeft() - self.getPaddingRight())
        widths = self._measure_columns(available, MeasureSpec.getMode(width_spec) == MeasureSpec.EXACTLY)
        for row in self._rows():
            row._column_widths = widths
            row.requestLayout()
        LinearLayout.onMeasure(self, width_spec, height_spec)
