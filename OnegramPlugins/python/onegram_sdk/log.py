from onegram_sdk import _core

__all__ = ('Logger', 'get_logger', 'debug', 'info', 'warning', 'error', 'exception')


class Logger:
    def __init__(self, record):
        self._record = record

    def debug(self, message, *args):
        self._record.logger.debug(message, *args)

    def info(self, message, *args):
        self._record.logger.info(message, *args)

    def warning(self, message, *args):
        self._record.logger.warning(message, *args)

    def error(self, message, *args):
        self._record.logger.error(message, *args)

    def exception(self, message, *args):
        self._record.logger.exception(message, *args)


def get_logger():
    return Logger(_core.current_plugin())


def debug(message, *args):
    get_logger().debug(message, *args)


def info(message, *args):
    get_logger().info(message, *args)


def warning(message, *args):
    get_logger().warning(message, *args)


def error(message, *args):
    get_logger().error(message, *args)


def exception(message, *args):
    get_logger().exception(message, *args)
