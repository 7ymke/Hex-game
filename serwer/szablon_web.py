"""Pobiera z oficjalnego wydania Godota sam szablon eksportu do przeglądarki.

Użycie (woła to Dockerfile): python szablon_web.py WERSJA KATALOG
Paczka ze wszystkimi szablonami ma 0,9 GB, a potrzebny jest jeden plik, więc
czytamy z niej tylko potrzebne kawałki (nagłówek HTTP Range)."""
import io
import os
import sys
import time
import urllib.request
import zipfile

URL = "https://github.com/godotengine/godot/releases/download/{0}-stable/Godot_v{0}-stable_export_templates.tpz"


class RemoteFile(io.RawIOBase):
    def __init__(self, url):
        self.url, self.at = url, 0
        with self.get(0, 0) as reply:
            self.size = int(reply.headers["Content-Range"].split("/")[1])

    def get(self, first, last):
        for attempt in range(5):
            try:
                reply = urllib.request.urlopen(
                    urllib.request.Request(self.url, headers={"Range": f"bytes={first}-{last}"}), timeout=60
                )
                if reply.status != 206:
                    raise OSError("serwer nie wysyła pliku w kawałkach")
                return reply
            except OSError as error:
                if attempt == 4:
                    raise
                print("ponawiam:", error)
                time.sleep(2 ** attempt)

    def readable(self):
        return True

    def seekable(self):
        return True

    def tell(self):
        return self.at

    def seek(self, offset, whence=io.SEEK_SET):
        self.at = offset + {io.SEEK_SET: 0, io.SEEK_CUR: self.at, io.SEEK_END: self.size}[whence]
        return self.at

    def readinto(self, buffer):
        length = min(len(buffer), self.size - self.at)
        if length <= 0:
            return 0
        with self.get(self.at, self.at + length - 1) as reply:
            data = reply.read()
        buffer[:len(data)] = data
        self.at += len(data)
        return len(data)


version, folder = sys.argv[1:3]
os.makedirs(folder, exist_ok=True)
with zipfile.ZipFile(io.BufferedReader(RemoteFile(URL.format(version)), 4 << 20)) as package:
    for name in ("version.txt", "web_release.zip"):
        with open(os.path.join(folder, name), "wb") as target:
            target.write(package.read("templates/" + name))      # suma kontrolna sprawdzana przy czytaniu
        print(name, os.path.getsize(os.path.join(folder, name)))
