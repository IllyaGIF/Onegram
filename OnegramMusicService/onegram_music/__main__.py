import argparse
import logging
import signal
import sys
import threading

from .catalog import Catalog, Crawler
from .config import ConfigError, load_config
from .http_api import MusicHTTPServer
from .signing import SigningKey, describe_public_key
from .store import BlobCache, Store

log = logging.getLogger("onegram_music")


def run(config):
    config.data_dir.mkdir(parents=True, exist_ok=True)
    signing_key = SigningKey.load(config.signing_key_path)
    store = Store(config.database_path)
    catalog = Catalog(store, BlobCache(store, config.info_dir, "info", config.info_cache_bytes),
                      BlobCache(store, config.cover_dir, "cover", config.cover_cache_bytes))
    server = MusicHTTPServer((config.http_host, config.http_port), catalog, signing_key)
    stop = threading.Event()
    workers = Crawler(catalog, config.metadata_workers, stop).threads()

    def shutdown(signum, frame):
        stop.set()
        threading.Thread(target=server.shutdown, daemon=True).start()

    signal.signal(signal.SIGTERM, shutdown)
    signal.signal(signal.SIGINT, shutdown)
    for worker in workers:
        worker.start()
    log.info("serving on %s:%d with %d metadata workers", config.http_host, config.http_port, config.metadata_workers)
    server.serve_forever()
    catalog.close()
    store.close()


def main(argv=None):
    parser = argparse.ArgumentParser(prog="onegram_music")
    parser.add_argument("command", choices=("serve", "generate-key", "public-key"), nargs="?", default="serve")
    parser.add_argument("--key", help="path of the Ed25519 signing key")
    arguments = parser.parse_args(argv)
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")
    if arguments.command in ("generate-key", "public-key"):
        if not arguments.key:
            parser.error("--key is required")
        key = SigningKey.generate(arguments.key) if arguments.command == "generate-key" else SigningKey.load(arguments.key)
        print(describe_public_key(key))
        return 0
    try:
        run(load_config())
    except ConfigError as error:
        log.error("%s", error)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
