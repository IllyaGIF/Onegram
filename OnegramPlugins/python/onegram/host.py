import os

KERNEL = os.uname().sysname
DARWIN = KERNEL == 'Darwin'
LINUX = KERNEL == 'Linux'
