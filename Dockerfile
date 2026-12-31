# Gra online na własnym serwerze: strona z grą i program, który prowadzi grę
# cały czas, także gdy hosta nie ma. Uruchamia je compose.yaml.
# Opis: godot_project/README.md, "Gra online" -> "Własny serwer ze stroną".
#
# Sam serwer gry, bez strony (gracze łączą się zainstalowaną grą):
#   docker build -t polska-serwer .
#   docker run -d --name polska --restart unless-stopped --init \
#       -p 24680:24680 -v polska-dane:/data polska-serwer

# Python rozpakowuje archiwa, więc nie trzeba niczego instalować.
FROM python:3.12-slim-bookworm AS build
ADD https://github.com/godotengine/godot/releases/download/4.2.2-stable/Godot_v4.2.2-stable_linux.x86_64.zip /tmp/godot.zip
RUN python -m zipfile -e /tmp/godot.zip /tmp \
	&& mv /tmp/Godot_v4.2.2-stable_linux.x86_64 /usr/local/bin/godot \
	&& chmod +x /usr/local/bin/godot
COPY godot_project /game
# Import grafik i dźwięków (folder .godot nie jest w repozytorium).
RUN godot --headless --path /game --editor --quit-after 500 && test -d /game/.godot/imported

# --- Strona z grą ----------------------------------------------------------------
FROM python:3.12-slim-bookworm AS szablon
COPY serwer/szablon_web.py /tmp/
RUN python /tmp/szablon_web.py 4.2.2 /szablon

FROM build AS eksport
COPY --from=szablon /szablon /root/.local/share/godot/export_templates/4.2.2.stable
# Pliki skompresowane z góry: zamiast 55 MB gracz pobiera ok. 26 MB.
RUN mkdir /strona \
	&& godot --headless --path /game --export-release "Strona serwera" /strona/index.html \
	&& test -s /strona/index.pck && test -s /strona/index.wasm \
	&& gzip -k -9 /strona/*.js /strona/*.wasm /strona/*.pck /strona/*.html

FROM caddy:2-alpine AS strona
COPY serwer/Caddyfile /etc/caddy/Caddyfile
COPY --from=eksport /strona /srv

# --- Program prowadzący grę (ostatni, więc buduje się domyślnie) ---------------------
FROM debian:12-slim AS serwer
COPY --from=build /usr/local/bin/godot /usr/local/bin/godot
COPY --from=build /game /game
# Zapisy gry (user://) trafiają na dysk podpięty pod /data.
ENV XDG_DATA_HOME=/data
EXPOSE 24680
ENTRYPOINT ["godot", "--headless", "--path", "/game", "--", "--server"]
