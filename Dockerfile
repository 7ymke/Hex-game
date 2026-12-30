# Serwer gry online: trzyma grę cały czas, także gdy hosta nie ma.
# Opis: godot_project/README.md, "Gra online" -> "Osobny serwer".
#
#   docker build -t polska-serwer .
#   docker run -d --name polska --restart unless-stopped --init \
#       -p 24680:24680 -v polska-dane:/data polska-serwer

# Python tylko po to, żeby rozpakować archiwum bez instalowania czegokolwiek.
FROM python:3.12-slim-bookworm AS build
ADD https://github.com/godotengine/godot/releases/download/4.2.2-stable/Godot_v4.2.2-stable_linux.x86_64.zip /tmp/godot.zip
RUN python -m zipfile -e /tmp/godot.zip /tmp \
	&& mv /tmp/Godot_v4.2.2-stable_linux.x86_64 /usr/local/bin/godot \
	&& chmod +x /usr/local/bin/godot
COPY godot_project /game
# Import grafik i dźwięków (folder .godot nie jest w repozytorium).
RUN godot --headless --path /game --editor --quit-after 500 && test -d /game/.godot/imported

FROM debian:12-slim
COPY --from=build /usr/local/bin/godot /usr/local/bin/godot
COPY --from=build /game /game
# Zapisy gry (user://) trafiają na dysk podpięty pod /data.
ENV XDG_DATA_HOME=/data
EXPOSE 24680
ENTRYPOINT ["godot", "--headless", "--path", "/game", "--", "--server"]
