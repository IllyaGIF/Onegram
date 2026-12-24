import bisect
import weakref

from onegram import jvm
from onegram.emulation.android_view import MarginLayoutParams, MeasureSpec, MotionEvent, ViewGroup
from onegram.jvm import JavaObject, java_class, java_interface, signature

def _call_listener(listener, method, *arguments):
    if listener is None:
        return None
    return listener(*arguments) if callable(listener) else getattr(listener, method)(*arguments)


@java_class('androidx.recyclerview.widget.RecyclerView$ViewHolder')
class ViewHolder(JavaObject):
    __java_instance_fields__ = {'itemView': 'android.view.View', 'mPosition': 'int', 'mItemViewType': 'int'}

    def __init__(self, item_view):
        self.itemView = item_view
        self.mPosition = -1
        self.mItemViewType = 0
        self.mItemId = -1

    def getAdapterPosition(self):
        return self.mPosition

    def getBindingAdapterPosition(self):
        return self.mPosition

    def getLayoutPosition(self):
        return self.mPosition

    def getAbsoluteAdapterPosition(self):
        return self.mPosition

    def getItemViewType(self):
        return self.mItemViewType

    def getItemId(self):
        return self.mItemId


@java_class('androidx.recyclerview.widget.RecyclerView$AdapterDataObserver')
class AdapterDataObserver(JavaObject):
    def onChanged(self):
        pass

    def onItemRangeChanged(self, start, count, payload=None):
        self.onChanged()

    def onItemRangeInserted(self, start, count):
        self.onChanged()

    def onItemRangeRemoved(self, start, count):
        self.onChanged()

    def onItemRangeMoved(self, start, end, count):
        self.onChanged()


@java_class('androidx.recyclerview.widget.RecyclerView$Adapter')
class Adapter(JavaObject):
    def __init__(self):
        self._observers = []
        self._stable_ids = False

    def getItemViewType(self, position):
        return 0

    def getItemId(self, position):
        return -1

    def setHasStableIds(self, value):
        self._stable_ids = bool(value)

    def hasStableIds(self):
        return self._stable_ids

    def registerAdapterDataObserver(self, observer):
        if observer not in self._observers:
            self._observers.append(observer)

    def unregisterAdapterDataObserver(self, observer):
        if observer in self._observers:
            self._observers.remove(observer)

    def hasObservers(self):
        return bool(self._observers)

    def notifyDataSetChanged(self):
        for observer in tuple(self._observers):
            observer.onChanged()

    def notifyItemChanged(self, position, payload=None):
        self.notifyItemRangeChanged(position, 1, payload)

    def notifyItemRangeChanged(self, start, count, payload=None):
        for observer in tuple(self._observers):
            observer.onItemRangeChanged(start, count, payload)

    def notifyItemInserted(self, position):
        self.notifyItemRangeInserted(position, 1)

    def notifyItemRangeInserted(self, start, count):
        for observer in tuple(self._observers):
            observer.onItemRangeInserted(start, count)

    def notifyItemRemoved(self, position):
        self.notifyItemRangeRemoved(position, 1)

    def notifyItemRangeRemoved(self, start, count):
        for observer in tuple(self._observers):
            observer.onItemRangeRemoved(start, count)

    def notifyItemMoved(self, start, end):
        for observer in tuple(self._observers):
            observer.onItemRangeMoved(start, end, 1)

    def createViewHolder(self, parent, view_type):
        holder = self.onCreateViewHolder(parent, view_type)
        holder.mItemViewType = int(view_type)
        return holder

    def bindViewHolder(self, holder, position):
        holder.mPosition = int(position)
        holder.mItemId = self.getItemId(position)
        self.onBindViewHolder(holder, position)


@java_interface('androidx.recyclerview.widget.RecyclerView$OnChildAttachStateChangeListener')
class OnChildAttachStateChangeListener(JavaObject):
    def onChildViewAttachedToWindow(self, view):
        pass

    def onChildViewDetachedFromWindow(self, view):
        pass


@java_interface('androidx.recyclerview.widget.RecyclerView$OnItemTouchListener')
class OnItemTouchListener(JavaObject):
    def onInterceptTouchEvent(self, recycler, event):
        raise NotImplementedError

    def onTouchEvent(self, recycler, event):
        raise NotImplementedError

    def onRequestDisallowInterceptTouchEvent(self, disallow):
        raise NotImplementedError


@java_class('androidx.recyclerview.widget.RecyclerView$SimpleOnItemTouchListener')
class SimpleOnItemTouchListener(OnItemTouchListener):
    def onInterceptTouchEvent(self, recycler, event):
        return False

    def onTouchEvent(self, recycler, event):
        return None

    def onRequestDisallowInterceptTouchEvent(self, disallow):
        return None


@java_class('androidx.recyclerview.widget.RecyclerView$OnScrollListener')
class OnScrollListener(JavaObject):
    def onScrolled(self, recycler, dx, dy):
        pass

    def onScrollStateChanged(self, recycler, state):
        pass


@java_class('androidx.recyclerview.widget.RecyclerView$LayoutManager')
class LayoutManager(JavaObject):
    def __init__(self):
        self._recycler = None

    def _view(self):
        return self._recycler() if self._recycler is not None else None

    def getItemCount(self):
        view = self._view()
        adapter = view.getAdapter() if view is not None else None
        return adapter.getItemCount() if adapter is not None else 0

    def findViewByPosition(self, position):
        view = self._view()
        holder = view.findViewHolderForAdapterPosition(position) if view is not None else None
        return holder.itemView if holder is not None else None

    def scrollToPosition(self, position):
        view = self._view()
        if view is not None:
            view.scrollToPosition(position)

    def startSmoothScroll(self, scroller):
        from onegram.emulation.java_lang import IllegalArgumentException
        if scroller is None:
            raise IllegalArgumentException('SmoothScroller is null')
        view = self._view()
        if view is not None:
            scroller.start(view, self)


@java_class('androidx.recyclerview.widget.RecyclerView$SmoothScroller')
class SmoothScroller(JavaObject):
    def __init__(self):
        self._target = -1
        self._recycler = None
        self._manager = None

    def setTargetPosition(self, position):
        self._target = int(position)

    def getTargetPosition(self):
        return self._target

    def isRunning(self):
        return self._recycler is not None

    def start(self, recycler, manager):
        from onegram.emulation.java_lang import IllegalArgumentException
        if self._target < 0:
            raise IllegalArgumentException('SmoothScroller requires a target position')
        self._recycler = weakref.ref(recycler)
        self._manager = manager
        recycler.smoothScrollToPosition(self._target)

    def stop(self):
        self._recycler = None
        self._manager = None


@java_class('androidx.recyclerview.widget.LinearSmoothScroller')
class LinearSmoothScroller(SmoothScroller):
    def __init__(self, context):
        SmoothScroller.__init__(self)
        self.context = context

    def calculateSpeedPerPixel(self, metrics):
        dpi = float(getattr(metrics, 'densityDpi', 160) or 160)
        return 25.0 / dpi

    def calculateTimeForScrolling(self, distance):
        from onegram.emulation.android_content import Resources
        metrics = Resources.getSystem().getDisplayMetrics()
        return min(2000, int(abs(int(distance)) * self.calculateSpeedPerPixel(metrics) + 0.999))


@java_class('androidx.recyclerview.widget.LinearLayoutManager')
class LinearLayoutManager(LayoutManager):
    VERTICAL = 1
    HORIZONTAL = 0

    def __init__(self, context, orientation=1, reverse=False):
        LayoutManager.__init__(self)
        self.orientation = int(orientation)
        self.reverseLayout = bool(reverse)

    def findFirstVisibleItemPosition(self):
        view = self._view()
        return view._visible_positions()[0] if view is not None and view._visible_positions() else -1

    def findLastVisibleItemPosition(self):
        view = self._view()
        return view._visible_positions()[-1] if view is not None and view._visible_positions() else -1

    def findViewByPosition(self, position):
        view = self._view()
        holder = view.findViewHolderForAdapterPosition(position) if view is not None else None
        return holder.itemView if holder is not None else None

    def scrollToPositionWithOffset(self, position, offset):
        view = self._view()
        if view is not None:
            view._scroll_to_position(position, offset)

    def scrollToPosition(self, position):
        self.scrollToPositionWithOffset(position, 0)


@java_class('androidx.recyclerview.widget.GridLayoutManager$SpanSizeLookup')
class SpanSizeLookup(JavaObject):
    def getSpanSize(self, position):
        raise NotImplementedError

    def getSpanIndex(self, position, span_count):
        index = 0
        for current in range(int(position) + 1):
            size = int(self.getSpanSize(current))
            if index + size > span_count:
                index = 0
            if current == position:
                return index
            index += size
        return index

    def invalidateSpanIndexCache(self):
        return None

    def setSpanIndexCacheEnabled(self, value):
        self._cache_enabled = bool(value)

    def isSpanIndexCacheEnabled(self):
        return bool(self.__dict__.get('_cache_enabled', False))


@java_class('androidx.recyclerview.widget.GridLayoutManager$DefaultSpanSizeLookup')
class DefaultSpanSizeLookup(SpanSizeLookup):
    def getSpanSize(self, position):
        return 1

    def getSpanIndex(self, position, span_count):
        return int(position) % int(span_count)


@java_class('androidx.recyclerview.widget.GridLayoutManager')
class GridLayoutManager(LinearLayoutManager):
    DEFAULT_SPAN_COUNT = -1
    SpanSizeLookup = SpanSizeLookup
    DefaultSpanSizeLookup = DefaultSpanSizeLookup

    def __init__(self, context, span_count, orientation=1, reverse=False):
        LinearLayoutManager.__init__(self, context, orientation, reverse)
        self._span_count = 0
        self._span_lookup = DefaultSpanSizeLookup()
        self.setSpanCount(span_count)

    def _relayout(self):
        view = self._view()
        if view is not None:
            view._dirty = True
            view.requestLayout()

    def setSpanCount(self, span_count):
        span_count = int(span_count)
        if span_count < 1:
            raise jvm.python_class('java.lang.IllegalArgumentException')('Span count should be at least 1. Provided %d' % span_count)
        if span_count != self._span_count:
            self._span_count = span_count
            self._relayout()

    def getSpanCount(self):
        return self._span_count

    def setSpanSizeLookup(self, lookup):
        self._span_lookup = lookup
        self._relayout()

    def getSpanSizeLookup(self):
        return self._span_lookup

    def _lines(self, count):
        lines = []
        index = self._span_count
        for position in range(count):
            size = max(1, min(self._span_count, int(self._span_lookup.getSpanSize(position))))
            if index + size > self._span_count:
                lines.append([])
                index = 0
            lines[-1].append((position, index, size))
            index += size
        return lines


class _Observer(AdapterDataObserver):
    def __init__(self, recycler):
        self._recycler = weakref.ref(recycler)

    def onChanged(self):
        view = self._recycler()
        if view is not None:
            view._dirty = True
            view.requestLayout()
            view.invalidate()


@java_class('androidx.recyclerview.widget.RecyclerView$RecycledViewPool')
class RecycledViewPool(JavaObject):
    def __init__(self):
        self._scrap = {}
        self._max = {}

    def clear(self):
        self._scrap.clear()

    def setMaxRecycledViews(self, view_type, maximum):
        self._max[int(view_type)] = max(0, int(maximum))
        del self._scrap.setdefault(int(view_type), [])[self._max[int(view_type)]:]

    def getRecycledViewCount(self, view_type):
        return len(self._scrap.get(int(view_type), ()))

    def getRecycledView(self, view_type):
        bucket = self._scrap.get(int(view_type))
        return bucket.pop() if bucket else None

    def putRecycledView(self, holder):
        view_type = holder.getItemViewType()
        bucket = self._scrap.setdefault(view_type, [])
        if len(bucket) < self._max.get(view_type, 5):
            holder.mPosition = -1
            bucket.append(holder)


class _HeightIndex:
    def __init__(self, count, estimate):
        self.values = [estimate] * count
        self.tree = [0] + [estimate * (index & -index) for index in range(1, count + 1)]

    def prefix(self, end):
        result = 0
        while end > 0:
            result += self.tree[end]
            end -= end & -end
        return result

    def update(self, position, value):
        difference = value - self.values[position]
        self.values[position] = value
        index = position + 1
        while index < len(self.tree):
            self.tree[index] += difference
            index += index & -index

    def position(self, offset):
        index = 0
        bit = 1 << (len(self.values).bit_length() - 1) if self.values else 0
        while bit:
            following = index + bit
            if following < len(self.tree) and self.tree[following] <= offset:
                index = following
                offset -= self.tree[following]
            bit >>= 1
        return min(index, max(0, len(self.values) - 1))


@java_class('androidx.recyclerview.widget.RecyclerView')
class RecyclerView(ViewGroup):
    NO_POSITION = -1
    NO_ID = -1
    VERTICAL = 1
    HORIZONTAL = 0
    SCROLL_STATE_IDLE = 0
    SCROLL_STATE_DRAGGING = 1
    SCROLL_STATE_SETTLING = 2

    def __init__(self, context, *arguments):
        ViewGroup.__init__(self, context)
        self._adapter = None
        self._layout_manager = None
        self._observer = _Observer(self)
        self._holders = []
        self._pool = RecycledViewPool()
        self._height_index = _HeightIndex(0, 1)
        self._lines = None
        self._line_starts = ()
        self._filling = False
        self._cache_size = 2
        self._viewport_width = 0
        self._viewport_height = 0
        self._scroll_listeners = []
        self._child_attach_listeners = []
        self._item_touch_listeners = []
        self._intercepting_touch_listener = None
        self._dirty = True
        self._extent = 0
        self._scroll_state = 0
        self._scroll_animator = None
        self._touch_y = 0.0
        self._down_y = 0.0
        self.setWillNotDraw(False)
        self.setClipToPadding(True)

    def requestLayout(self):
        if not self._filling:
            ViewGroup.requestLayout(self)

    def setRecycledViewPool(self, pool):
        self._pool = pool

    def getRecycledViewPool(self):
        return self._pool

    def setItemViewCacheSize(self, size):
        self._cache_size = max(0, int(size))

    def generateDefaultLayoutParams(self):
        return MarginLayoutParams(-1, -2)

    def setAdapter(self, adapter):
        if self._adapter is not None:
            self._adapter.unregisterAdapterDataObserver(self._observer)
        self._adapter = adapter
        if adapter is not None:
            adapter.registerAdapterDataObserver(self._observer)
        self._dirty = True
        self.requestLayout()

    def getAdapter(self):
        return self._adapter

    def setLayoutManager(self, manager):
        if self._layout_manager is not None:
            self._layout_manager._recycler = None
        self._layout_manager = manager
        if manager is not None:
            manager._recycler = weakref.ref(self)
        self._dirty = True
        self.requestLayout()

    def getLayoutManager(self):
        return self._layout_manager

    def _recycle(self, holder):
        self.removeViewInLayout(holder.itemView)
        for listener in tuple(self._child_attach_listeners):
            listener.onChildViewDetachedFromWindow(holder.itemView)
        self._pool.putRecycledView(holder)

    def _prepare_holder(self, holder):
        return holder

    def _rebuild(self):
        if not self._dirty:
            return
        for holder in self._holders:
            self._recycle(holder)
        self._holders.clear()
        from onegram.emulation.telegram_messenger import AndroidUtilities
        count = self._adapter.getItemCount() if self._adapter is not None else 0
        self._lines = self._layout_manager._lines(count) if isinstance(self._layout_manager, GridLayoutManager) else None
        self._line_starts = [line[0][0] for line in self._lines] if self._lines is not None else ()
        self._height_index = _HeightIndex(count if self._lines is None else len(self._lines), max(1, AndroidUtilities.dp(64)))
        self._dirty = False

    def _line_of(self, position):
        return position if self._lines is None else max(0, bisect.bisect_right(self._line_starts, position) - 1)

    def _line_cells(self, line):
        return ((line, 0, 1),) if self._lines is None else self._lines[line]

    def _obtain(self, position):
        view_type = self._adapter.getItemViewType(position)
        holder = self._pool.getRecycledView(view_type)
        if holder is None:
            holder = self._adapter.createViewHolder(self, view_type)
        self._adapter.bindViewHolder(holder, position)
        self._prepare_holder(holder)
        child = holder.itemView
        self.addViewInLayout(child, -1, child.getLayoutParams() or self.generateDefaultLayoutParams(), True)
        for listener in tuple(self._child_attach_listeners):
            listener.onChildViewAttachedToWindow(child)
        return holder

    def _fill(self, width, height, measure_existing=False):
        if self._filling:
            return
        self._filling = True
        try:
            self._rebuild()
            count = len(self._height_index.values)
            if not count:
                self._extent = self.getPaddingTop() + self.getPaddingBottom()
                return
            offset = max(0, self.getScrollY() - self.getPaddingTop())
            first = max(0, self._height_index.position(offset) - self._cache_size)
            end_offset = max(0, self.getScrollY() + height - self.getPaddingTop())
            last = min(count, self._height_index.position(end_offset) + self._cache_size + 1)
            existing = {holder.mPosition: holder for holder in self._holders}
            for position, holder in list(existing.items()):
                if not first <= self._line_of(position) < last:
                    self._recycle(holder)
                    del existing[position]
            result = []
            line = first
            child_width = max(0, width - self.getPaddingLeft() - self.getPaddingRight())
            spans = 1 if self._lines is None else self._layout_manager.getSpanCount()
            while line < count and (line < last or self._height_index.prefix(line) < end_offset):
                placed = []
                measured = False
                for position, index, size in self._line_cells(line):
                    holder = existing.get(position)
                    created = holder is None
                    if created:
                        holder = self._obtain(position)
                    child = holder.itemView
                    left, right = child_width * index // spans, child_width * (index + size) // spans
                    if created or measure_existing or child.isLayoutRequested():
                        child_height = child.getLayoutParams().height
                        child.measure(MeasureSpec.makeMeasureSpec(right - left, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(max(0, child_height), MeasureSpec.EXACTLY if child_height >= 0 else MeasureSpec.UNSPECIFIED))
                        measured = True
                    placed.append((holder, left, right))
                if measured:
                    self._height_index.update(line, max(1, max(holder.itemView.getMeasuredHeight() for holder, _, _ in placed)))
                y = self.getPaddingTop() + self._height_index.prefix(line)
                for holder, left, right in placed:
                    child = holder.itemView
                    child.layout(self.getPaddingLeft() + left, y, self.getPaddingLeft() + right, y + child.getMeasuredHeight())
                    result.append(holder)
                line += 1
            self._holders = result
            self._extent = self.getPaddingTop() + self._height_index.prefix(count) + self.getPaddingBottom()
        finally:
            self._filling = False

    def onMeasure(self, width_spec, height_spec):
        width = MeasureSpec.getSize(width_spec)
        mode = MeasureSpec.getMode(height_spec)
        height = MeasureSpec.getSize(height_spec)
        self._viewport_width, self._viewport_height = width, height
        self._fill(width, height, True)
        desired = self._extent
        self.setMeasuredDimension(width, height if mode == MeasureSpec.EXACTLY else min(desired, height) if mode == MeasureSpec.AT_MOST else desired)

    def onLayout(self, changed, left, top, right, bottom):
        self._fill(right - left, bottom - top)

    def scrollTo(self, x, y):
        old = self.getScrollY()
        y = max(0, min(int(y), max(0, self._extent - self.getHeight())))
        ViewGroup.scrollTo(self, 0, y)
        self._fill(self.getWidth(), self.getHeight())
        if old != y:
            for listener in tuple(self._scroll_listeners):
                listener.onScrolled(self, 0, y - old)
            self.invalidate()

    def scrollBy(self, dx, dy):
        self.scrollTo(0, self.getScrollY() + int(dy))

    def stopScroll(self):
        animator = self._scroll_animator
        self._scroll_animator = None
        if animator is not None:
            animator.cancel()
        self._set_scroll_state(self.SCROLL_STATE_IDLE)

    def smoothScrollBy(self, dx, dy, *arguments):
        from onegram.emulation.android_animation import AnimatorListenerAdapter, ValueAnimator
        self.stopScroll()
        destination = max(0, min(self.getScrollY() + int(dy), max(0, self._extent - self.getHeight())))
        if destination == self.getScrollY():
            return
        view = self
        class Listener(AnimatorListenerAdapter):
            def onAnimationEnd(self, animation, *values):
                if view._scroll_animator is animation:
                    view._scroll_animator = None
                    view._set_scroll_state(view.SCROLL_STATE_IDLE)
        animator = ValueAnimator.ofInt(self.getScrollY(), destination)
        duration = next((value for value in arguments if isinstance(value, int) and not isinstance(value, bool) and value > 0), 250)
        animator.setDuration(duration)
        animator.addUpdateListener(lambda animation: self.scrollTo(0, animation.getAnimatedValue()))
        animator.addListener(Listener())
        self._scroll_animator = animator
        self._set_scroll_state(self.SCROLL_STATE_SETTLING)
        animator.start()

    def _scroll_to_position(self, position, offset):
        position = self._line_of(max(0, min(int(position), self._adapter.getItemCount() - 1 if self._adapter is not None else 0)))
        self.scrollTo(0, self._height_index.prefix(position) - int(offset))

    def scrollToPosition(self, position):
        self._scroll_to_position(position, 0)

    def smoothScrollToPosition(self, position):
        position = self._line_of(max(0, min(int(position), self._adapter.getItemCount() - 1 if self._adapter is not None else 0)))
        self.smoothScrollBy(0, self._height_index.prefix(position) - self.getScrollY())

    def findViewHolderForAdapterPosition(self, position):
        return next((holder for holder in self._holders if holder.mPosition == int(position)), None)

    def getChildViewHolder(self, child):
        return next((holder for holder in self._holders if holder.itemView is child), None)

    def getChildAdapterPosition(self, child):
        holder = self.getChildViewHolder(child)
        return holder.mPosition if holder is not None else -1

    def getChildLayoutPosition(self, child):
        return self.getChildAdapterPosition(child)

    def _visible_positions(self):
        y = self.getScrollY()
        return [holder.mPosition for holder in self._holders if holder.itemView.getBottom() > y and holder.itemView.getTop() < y + self.getHeight()]

    def findChildViewUnder(self, x, y):
        y += self.getScrollY()
        return next((holder.itemView for holder in reversed(self._holders) if holder.itemView.getLeft() <= x < holder.itemView.getRight() and holder.itemView.getTop() <= y < holder.itemView.getBottom()), None)

    def addOnScrollListener(self, listener):
        self._scroll_listeners.append(listener)

    def removeOnScrollListener(self, listener):
        if listener in self._scroll_listeners:
            self._scroll_listeners.remove(listener)

    def setOnScrollListener(self, listener):
        self._scroll_listeners = [listener] if listener is not None else []

    def addOnChildAttachStateChangeListener(self, listener):
        self._child_attach_listeners.append(listener)

    def removeOnChildAttachStateChangeListener(self, listener):
        if listener in self._child_attach_listeners:
            self._child_attach_listeners.remove(listener)

    def addOnItemTouchListener(self, listener):
        self._item_touch_listeners.append(listener)

    def removeOnItemTouchListener(self, listener):
        if listener in self._item_touch_listeners:
            self._item_touch_listeners.remove(listener)
        if self._intercepting_touch_listener is listener:
            self._intercepting_touch_listener = None

    def _find_intercepting_touch_listener(self, event):
        for listener in tuple(self._item_touch_listeners):
            if listener.onInterceptTouchEvent(self, event) and event.getActionMasked() != MotionEvent.ACTION_CANCEL:
                self._intercepting_touch_listener = listener
                return True
        return False

    def _dispatch_to_touch_listeners(self, event):
        action = event.getActionMasked()
        listener = self._intercepting_touch_listener
        if listener is None:
            return action != MotionEvent.ACTION_DOWN and self._find_intercepting_touch_listener(event)
        listener.onTouchEvent(self, event)
        if action in (MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL):
            self._intercepting_touch_listener = None
        return True

    def requestDisallowInterceptTouchEvent(self, disallow):
        for listener in tuple(self._item_touch_listeners):
            listener.onRequestDisallowInterceptTouchEvent(bool(disallow))
        ViewGroup.requestDisallowInterceptTouchEvent(self, disallow)

    def getScrollState(self):
        return self._scroll_state

    def _set_scroll_state(self, state):
        if state != self._scroll_state:
            self._scroll_state = state
            for listener in tuple(self._scroll_listeners):
                listener.onScrollStateChanged(self, state)

    def canScrollVertically(self, direction):
        return self.getScrollY() > 0 if direction < 0 else self.getScrollY() < self._extent - self.getHeight()

    def onInterceptTouchEvent(self, event):
        self._intercepting_touch_listener = None
        if self._find_intercepting_touch_listener(event):
            self._set_scroll_state(self.SCROLL_STATE_IDLE)
            return True
        action = event.getActionMasked()
        if action == MotionEvent.ACTION_DOWN:
            self.stopScroll()
            self._down_y = self._touch_y = event.getY()
        elif action == MotionEvent.ACTION_MOVE and abs(event.getY() - self._down_y) > 8:
            self._set_scroll_state(self.SCROLL_STATE_DRAGGING)
            return True
        return False

    def onTouchEvent(self, event):
        if self._dispatch_to_touch_listeners(event):
            self._set_scroll_state(self.SCROLL_STATE_IDLE)
            return True
        action = event.getActionMasked()
        if action == MotionEvent.ACTION_DOWN:
            self._down_y = self._touch_y = event.getY()
        elif action == MotionEvent.ACTION_MOVE:
            self.scrollBy(0, round(self._touch_y - event.getY()))
            self._touch_y = event.getY()
            self._set_scroll_state(self.SCROLL_STATE_DRAGGING)
        elif action in (MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL):
            self._set_scroll_state(self.SCROLL_STATE_IDLE)
        return True

    def onDetachedFromWindow(self):
        self.stopScroll()
        ViewGroup.onDetachedFromWindow(self)

    def invalidateItemDecorations(self):
        self.requestLayout()
        self.invalidate()


@java_class('org.telegram.ui.Components.RecyclerListView$Holder')
class Holder(ViewHolder):
    @signature('android.view.View')
    def __init__(self, item_view):
        ViewHolder.__init__(self, item_view)


@java_class('org.telegram.ui.Components.RecyclerListView$SelectionAdapter')
class SelectionAdapter(Adapter):
    def isEnabled(self, holder):
        return True

    def getSelectionBottomPadding(self, view):
        return 0


@java_interface('org.telegram.ui.Components.RecyclerListView$OnItemClickListener')
class OnItemClickListener(JavaObject):
    def onItemClick(self, view, position):
        pass


@java_interface('org.telegram.ui.Components.RecyclerListView$OnItemLongClickListener')
class OnItemLongClickListener(JavaObject):
    def onItemClick(self, view, position):
        raise NotImplementedError


@java_interface('org.telegram.ui.Components.RecyclerListView$OnItemLongClickListenerExtended')
class OnItemLongClickListenerExtended(OnItemLongClickListener):
    def onItemClick(self, view, position, x, y):
        raise NotImplementedError

    def onMove(self, dx, dy):
        raise NotImplementedError

    def onLongClickRelease(self):
        raise NotImplementedError


@java_class('org.telegram.ui.Components.RecyclerListView')
class RecyclerListView(RecyclerView):
    def __init__(self, context, resources_provider=None):
        RecyclerView.__init__(self, context)
        self.resourcesProvider = resources_provider
        self._item_click = None
        self._item_long_click = None
        self._extended_pressed = False
        self._last_touch_x = 0.0
        self._last_touch_y = 0.0
        self.drawSectionBackground = None

    def setOnItemClickListener(self, listener):
        self._item_click = listener

    def setOnItemLongClickListener(self, listener):
        self._item_long_click = listener

    def _perform_long_click(self, holder):
        listener = self._item_long_click
        if listener is None:
            return False
        extended = hasattr(listener, 'onMove') and hasattr(listener, 'onLongClickRelease')
        if extended:
            accepted = bool(_call_listener(listener, 'onItemClick', holder.itemView, holder.mPosition, self._last_touch_x, self._last_touch_y))
            self._extended_pressed = accepted
            return accepted
        return bool(_call_listener(listener, 'onItemClick', holder.itemView, holder.mPosition))

    def getOnItemClickListener(self):
        return self._item_click

    def setAdapter(self, adapter):
        RecyclerView.setAdapter(self, adapter)

    def _prepare_holder(self, holder):
        enabled = not isinstance(self._adapter, SelectionAdapter) or self._adapter.isEnabled(holder)
        holder.itemView.setOnClickListener((lambda view: self.performItemClick(holder.itemView, holder.mPosition)) if enabled else None)
        holder.itemView.setOnLongClickListener((lambda view: self._perform_long_click(holder)) if enabled else None)
        return holder

    @signature('android.view.View', 'int', returns='boolean')
    def performItemClick(self, view, position):
        holder = self.getChildViewHolder(view)
        if self._item_click is None or holder is None or isinstance(self._adapter, SelectionAdapter) and not self._adapter.isEnabled(holder):
            return False
        _call_listener(self._item_click, 'onItemClick', view, int(position))
        return True

    def getThemedColor(self, key):
        from onegram.emulation.telegram_theme import Theme
        return Theme.getColor(key, self.resourcesProvider)

    @signature('android.graphics.Canvas')
    def drawSectionsBackgrounds(self, canvas):
        if self.drawSectionBackground is None:
            return
        from onegram.emulation.android_graphics_rect import RectF
        for holder in self._holders:
            child = holder.itemView
            if self.drawSectionBackground(child):
                rect = RectF(float(child.getLeft()), float(child.getTop()), float(child.getRight()), float(child.getBottom()))
                self.drawBackgroundRect(canvas, rect, 0.0, 0.0, child.getAlpha())

    @signature('android.graphics.Canvas', 'android.graphics.RectF', 'float', 'float', 'float')
    def drawBackgroundRect(self, canvas, rect, top_radius, bottom_radius, alpha):
        from onegram.emulation.android_graphics_geometry import Path
        from onegram.emulation.android_graphics_paint import Paint
        from onegram.emulation.telegram_theme import Theme
        paint = Paint(Paint.ANTI_ALIAS_FLAG)
        paint.setColor(self.getThemedColor(Theme.key_windowBackgroundWhite))
        paint.setAlpha(round(255 * alpha))
        if top_radius == bottom_radius:
            canvas.drawRoundRect(rect, top_radius, top_radius, paint)
        else:
            path = Path()
            path.addRoundRect(rect, [top_radius] * 4 + [bottom_radius] * 4, Path.Direction.CW)
            canvas.drawPath(path, paint)

    def onDraw(self, canvas):
        self.drawSectionsBackgrounds(canvas)
        RecyclerView.onDraw(self, canvas)

    def dispatchDraw(self, canvas):
        RecyclerView.dispatchDraw(self, canvas)

    @signature('android.graphics.Canvas', 'android.view.View', 'long', returns='boolean')
    def drawChild(self, canvas, child, drawing_time):
        return RecyclerView.drawChild(self, canvas, child, drawing_time)

    def onInterceptTouchEvent(self, event):
        return RecyclerView.onInterceptTouchEvent(self, event)

    def onTouchEvent(self, event):
        action = event.getAction() & 255
        x, y = event.getX(), event.getY()
        if self._extended_pressed and self._item_long_click is not None:
            if action == MotionEvent.ACTION_MOVE:
                _call_listener(self._item_long_click, 'onMove', x - self._last_touch_x, y - self._last_touch_y)
            elif action in (MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL):
                _call_listener(self._item_long_click, 'onLongClickRelease')
                self._extended_pressed = False
        self._last_touch_x, self._last_touch_y = x, y
        return RecyclerView.onTouchEvent(self, event)


RecyclerView.ViewHolder = ViewHolder
RecyclerView.Adapter = Adapter
RecyclerView.AdapterDataObserver = AdapterDataObserver
RecyclerView.OnScrollListener = OnScrollListener
RecyclerView.OnItemTouchListener = OnItemTouchListener
RecyclerView.SimpleOnItemTouchListener = SimpleOnItemTouchListener
RecyclerView.OnChildAttachStateChangeListener = OnChildAttachStateChangeListener
RecyclerListView.Holder = Holder
RecyclerListView.SelectionAdapter = SelectionAdapter
RecyclerListView.OnItemClickListener = OnItemClickListener
RecyclerListView.OnItemLongClickListener = OnItemLongClickListener
RecyclerListView.OnItemLongClickListenerExtended = OnItemLongClickListenerExtended

RecyclerView.RecycledViewPool = RecycledViewPool




@java_class('androidx.recyclerview.widget.RecyclerView$LayoutParams')
class RecyclerViewLayoutParams(MarginLayoutParams):
    def __init__(self, width, height=None):
        if height is None and isinstance(width, MarginLayoutParams):
            source = width
            width, height = source.width, source.height
        MarginLayoutParams.__init__(self, int(width), int(height))
        self.mViewHolder = None
        self.mInsetsDirty = True
        self.mPendingInvalidate = False

    def setMargins(self, left, top, right, bottom):
        self.leftMargin, self.topMargin = map(int, (left, top))
        self.rightMargin, self.bottomMargin = map(int, (right, bottom))

    def getViewLayoutPosition(self):
        return self.mViewHolder.getLayoutPosition() if self.mViewHolder is not None else -1

    def getViewAdapterPosition(self):
        return self.mViewHolder.getAdapterPosition() if self.mViewHolder is not None else -1

    def isItemRemoved(self):
        return bool(self.mViewHolder is not None and getattr(self.mViewHolder, 'mRemoved', False))

    def isItemChanged(self):
        return bool(self.mViewHolder is not None and getattr(self.mViewHolder, 'mChanged', False))
