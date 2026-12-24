import os
from dataclasses import dataclass
from pathlib import Path


class ConfigError(Exception):
    pass


@dataclass(frozen=True)
class Config:
    http_host: str
    http_port: int
    data_dir: Path
    signing_key_path: Path
    metadata_workers: int
    info_cache_bytes: int
    cover_cache_bytes: int

    @property
    def database_path(self):
        return self.data_dir / "music.sqlite3"

    @property
    def info_dir(self):
        return self.data_dir / "info"

    @property
    def cover_dir(self):
        return self.data_dir / "covers"


def _number(environ, name, default, minimum):
    try:
        value = int(environ.get(name, str(default)))
    except ValueError:
        raise ConfigError("%s must be a number" % name)
    if value < minimum:
        raise ConfigError("%s must be at least %d" % (name, minimum))
    return value


def load_config(environ=None):
    environ = os.environ if environ is None else environ
    data_dir = Path(environ.get("ONEGRAM_MUSIC_DATA_DIR", "/var/lib/onegram-music"))
    return Config(
        http_host=environ.get("ONEGRAM_MUSIC_HTTP_HOST", "0.0.0.0"),
        http_port=_number(environ, "ONEGRAM_MUSIC_HTTP_PORT", 8091, 1),
        data_dir=data_dir,
        signing_key_path=Path(environ.get("ONEGRAM_MUSIC_SIGNING_KEY", str(data_dir / "signing.pem"))),
        metadata_workers=_number(environ, "ONEGRAM_MUSIC_METADATA_WORKERS", 8, 1),
        info_cache_bytes=_number(environ, "ONEGRAM_MUSIC_INFO_CACHE_MB", 3072, 16) * 1024 * 1024,
        cover_cache_bytes=_number(environ, "ONEGRAM_MUSIC_COVER_CACHE_MB", 1024, 16) * 1024 * 1024,
    )
