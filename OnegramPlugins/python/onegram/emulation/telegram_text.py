from onegram.emulation.android_text import CharacterStyle, ClickableSpan, SpannableStringBuilder, Spanned, TypefaceSpan

FLAG_TAG_BR = 1
FLAG_TAG_BOLD = 2
FLAG_TAG_URL = 8
TYPE_LINK = 0
TYPE_BOLD = 1
TYPE_LINKBOLD = 2
TYPE_UNDERLINE = 3
TYPE_LINK_NBSP = 4


def _bold():
    from onegram.emulation.telegram_messenger import AndroidUtilities
    return AndroidUtilities.bold()


def _run(runnable):
    if runnable is None:
        return
    handler = getattr(runnable, 'run', None)
    if handler is not None:
        handler()
    else:
        runnable()


def replace_tags(text, flags=FLAG_TAG_BR | FLAG_TAG_BOLD | FLAG_TAG_URL):
    if isinstance(text, SpannableStringBuilder):
        return _replace_spannable(text)
    value = str(text)
    if flags & FLAG_TAG_BR:
        value = value.replace('<br>', '\n').replace('<br/>', '\n')
    bolds = []
    if flags & FLAG_TAG_BOLD:
        while True:
            start = value.find('<b>')
            if start < 0:
                break
            value = value[:start] + value[start + 3:]
            end = value.find('</b>')
            if end < 0:
                end = value.find('<b>')
            if end < 0:
                break
            value = value[:end] + value[end + 4:]
            bolds.append((start, end))
    if flags & (FLAG_TAG_BOLD | FLAG_TAG_URL):
        while True:
            start = value.find('**')
            if start < 0:
                break
            value = value[:start] + value[start + 2:]
            end = value.find('**')
            if end < 0:
                break
            value = value[:end] + value[end + 2:]
            bolds.append((start, end))
    builder = SpannableStringBuilder(value)
    for start, end in bolds:
        builder.setSpan(TypefaceSpan(_bold()), start, end, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
    return builder


def _replace_spannable(builder):
    while True:
        text = builder.toString()
        start = text.find('**')
        if start < 0:
            break
        builder.replace(start, start + 2, '')
        end = builder.toString().find('**')
        if end < 0:
            break
        builder.replace(end, end + 2, '')
        builder.setSpan(TypefaceSpan(_bold()), start, end, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
    return builder


class _TagSpan(ClickableSpan):
    def __init__(self, color_key, kind, runnable, provider):
        self._color_key = color_key
        self._kind = kind
        self._runnable = runnable
        self._provider = provider

    def updateDrawState(self, paint):
        from onegram.emulation.telegram_theme import Theme
        paint.setUnderlineText(self._kind == TYPE_UNDERLINE)
        if self._color_key is not None and self._color_key >= 0:
            paint.setColor(Theme.getColor(self._color_key, self._provider))
        if self._kind == TYPE_LINKBOLD:
            paint.setTypeface(_bold())

    def onClick(self, view):
        _run(self._runnable)

    def color_key(self):
        return self._color_key


class _BoldStyle(CharacterStyle):
    def __init__(self, color_key, provider):
        self._color_key = color_key
        self._provider = provider

    def updateDrawState(self, paint):
        from onegram.emulation.telegram_theme import Theme
        paint.setTypeface(_bold())
        if self._color_key is not None and self._color_key >= 0:
            paint.setColor(Theme.getColor(self._color_key, self._provider))


def replace_single_tag(text, *arguments):
    color_key = -1
    kind = TYPE_LINK
    runnable = None
    provider = None
    values = list(arguments)
    if values and (callable(values[0]) or hasattr(values[0], 'run')) and not isinstance(values[0], int):
        runnable = values.pop(0)
    else:
        if values and isinstance(values[0], int):
            color_key = values.pop(0)
        if values and isinstance(values[0], int):
            kind = values.pop(0)
        if values and (callable(values[0]) or hasattr(values[0], 'run')):
            runnable = values.pop(0)
        if values:
            provider = values.pop(0)
    value = str(text)
    start = value.find('**')
    end = value.find('**', start + 1) if start >= 0 else -1
    value = value.replace('**', '')
    index = -1
    length = 0
    if start >= 0 and end >= 0 and end - start > 2:
        length = end - start - 2
        index = start
    builder = SpannableStringBuilder(value)
    if index >= 0:
        if kind == TYPE_LINK_NBSP:
            segment = value[index:index + length].replace(' ', ' ')
            builder.replace(index, index + length, segment)
        if kind in (TYPE_LINK, TYPE_LINK_NBSP, TYPE_LINKBOLD, TYPE_UNDERLINE):
            builder.setSpan(_TagSpan(color_key, kind, runnable, provider), index, index + length, 0)
        else:
            builder.setSpan(_BoldStyle(color_key, provider), index, index + length, 0)
    return builder


def replace_single_link(text, color, *arguments):
    runnable = None
    for argument in arguments:
        if callable(argument) or hasattr(argument, 'run'):
            runnable = argument
    value = str(text)
    start = value.find('**')
    end = value.find('**', start + 1) if start >= 0 else -1
    value = value.replace('**', '')
    builder = SpannableStringBuilder(value)
    if start >= 0 and end >= 0 and end - start > 2:
        length = end - start - 2
        span = _ColorLinkSpan(color, runnable)
        builder.setSpan(span, start, start + length, 0)
    return builder


class _ColorLinkSpan(ClickableSpan):
    def __init__(self, color, runnable):
        self._color = color
        self._runnable = runnable

    def updateDrawState(self, paint):
        paint.setUnderlineText(False)
        if self._color is not None:
            paint.setColor(int(self._color))

    def onClick(self, view):
        _run(self._runnable)


def replace_char_sequence(what, source, replacement, every=False):
    builder = source if isinstance(source, SpannableStringBuilder) else SpannableStringBuilder(source)
    needle = str(what)
    position = 0
    while True:
        index = builder.toString().find(needle, position)
        if index < 0:
            break
        builder.replace(index, index + len(needle), replacement)
        position = index + len(str(replacement))
        if not every:
            break
    return builder
