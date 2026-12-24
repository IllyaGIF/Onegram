MILLIS_PER_SECOND = 1000
MILLIS_PER_MINUTE = 60000
MILLIS_PER_HOUR = 3600000
MILLIS_PER_DAY = 86400000
GREGORIAN_CUTOVER = -12219292800000
_EPOCH_JDN = 2440588


def _normalized(year, month):
    year += (month - 1) // 12
    month = (month - 1) % 12 + 1
    return year, month


def gregorian_days(year, month, day):
    year, month = _normalized(year, month)
    shift = (14 - month) // 12
    years = year + 4800 - shift
    months = month + 12 * shift - 3
    jdn = day + (153 * months + 2) // 5 + 365 * years + years // 4 - years // 100 + years // 400 - 32045
    return jdn - _EPOCH_JDN


def julian_days(year, month, day):
    year, month = _normalized(year, month)
    shift = (14 - month) // 12
    years = year + 4800 - shift
    months = month + 12 * shift - 3
    jdn = day + (153 * months + 2) // 5 + 365 * years + years // 4 - 32083
    return jdn - _EPOCH_JDN


def gregorian_date(days):
    a = days + _EPOCH_JDN + 32044
    b = (4 * a + 3) // 146097
    c = a - 146097 * b // 4
    d = (4 * c + 3) // 1461
    e = c - 1461 * d // 4
    m = (5 * e + 2) // 153
    return 100 * b + d - 4800 + m // 10, m + 3 - 12 * (m // 10), e - (153 * m + 2) // 5 + 1


def julian_date(days):
    c = days + _EPOCH_JDN + 32082
    d = (4 * c + 3) // 1461
    e = c - 1461 * d // 4
    m = (5 * e + 2) // 153
    return d - 4800 + m // 10, m + 3 - 12 * (m // 10), e - (153 * m + 2) // 5 + 1


def is_gregorian_leap(year):
    return year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)


def is_julian_leap(year):
    return year % 4 == 0


def day_of_week(days):
    return (days + 4) % 7 + 1


def civil_days(year, month, day, cutover=GREGORIAN_CUTOVER):
    days = gregorian_days(year, month, day)
    if days * MILLIS_PER_DAY < cutover:
        return julian_days(year, month, day)
    return days


def civil_date(days, cutover=GREGORIAN_CUTOVER):
    if days * MILLIS_PER_DAY < cutover:
        return julian_date(days)
    return gregorian_date(days)


def split_millis(millis):
    days, remainder = divmod(millis, MILLIS_PER_DAY)
    hours, remainder = divmod(remainder, MILLIS_PER_HOUR)
    minutes, remainder = divmod(remainder, MILLIS_PER_MINUTE)
    seconds, milliseconds = divmod(remainder, MILLIS_PER_SECOND)
    return days, hours, minutes, seconds, milliseconds


def local_to_utc(zone, local_millis):
    guess = local_millis - zone.getRawOffset()
    offset = zone.getOffset(guess)
    result = local_millis - offset
    adjusted = zone.getOffset(result)
    if adjusted != offset:
        result = local_millis - adjusted
    return result
