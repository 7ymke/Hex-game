# Heksagonalna Strategia Ekonomiczna — Polska

Godot 4.2.2. Zaimplementowane: **Fazy 0-9** z `Plan_Implementacji_Godot.md`
(fundament, import mapy, wizualizacja, mgła wojny, ludzik i ruch, akcje na
polu, pełna struktura tur wielu graczy, prestiż jako centralna waluta, Karta
Miasta, przejęcie terytorium PvP) **plus dalsze funkcje ponad plan**: ekran
główny (Nowa gra/Wczytaj grę/Zakończ grę) z pełnym systemem zapisu/wczytania
gry (autosave po każdej rundzie), ekran wyboru miast, trasa wielorundowa z
podglądem/potwierdzeniem, Drzewko Umiejętności (9 upgrade'ów, w tym
"Infrastruktura drogowa"), Pakt o nieagresji (dyplomacja), sezonowa szata
mapy + ambientowa pogoda, UI skalujące się z oknem, i
**pełna oprawa graficzna**: ciągły krajobraz z modeli 3D w czterech porach roku,
prawdziwa mapa Polski z obiektami, chmury jako mgła wojny; **gracze
komputerowi**, bonusy za obiekty na mapie, dźwięki z muzyką i samouczek.
Grać można na trzy sposoby: samemu przeciwko komputerom, na jednym ekranie
(**hotseat**, do 6 graczy) albo **online** (Faza 10) - każdy na swoim
komputerze i ze swoim miastem, a rundy kończy host. Patrz "Gra online" niżej.

Wszystkie liczby do tweakowania balansu (prędkość ludzika, wygląd zaznaczenia,
punkty ruchu, progi/kary lasu i stref chronionych, koszt przejęcia
terytorium...) mieszkają w jednym pliku: `scripts/game_balance.gd`.

UI skaluje się z oknem (`project.godot` -> `[display]`: `window/stretch/mode
= "canvas_items"`, `window/stretch/aspect = "expand"`, bazowa rozdzielczość
1600×900) - zmiana rozmiaru okna skaluje całą scenę (mapę i UI) proporcjonalnie
zamiast przycinać ją czarnymi pasami albo zostawiać UI w stałym rozmiarze
pikselowym w rogu ekranu.

Uwaga stylistyczna: kod celowo NIE używa operatora `:=` (type inference) -
tylko zwykłego `=` - bo w niektórych konfiguracjach Godota 4.2.2 potrafi on
sypać błędami parsera. Trzymaj się tej konwencji w nowym kodzie.

## Jak to uruchomić

1. Otwórz folder `godot_project/` w Godot 4.2.2 (Import → wskaż `project.godot`).
2. Naciśnij **F5** (Run Project) — scena `scenes/main_menu.tscn` jest
   ustawiona jako główna, więc powinna wystartować od razu.
3. **Ekran główny**: "Nowa gra" (przechodzi do ekranu wyboru miast),
   "Wczytaj grę" (wyszarzony, dopóki nie ma żadnego zapisu na dysku, w
   przeciwnym razie prowadzi do listy WSZYSTKICH zapisanych rozgrywek -
   `scenes/load_game_screen.tscn`, patrz "Decyzje projektowe" niżej) i
   "Zakończ grę". Zapis powstaje AUTOMATYCZNIE po każdym "Zakończ rundę" -
   każda rozgrywka ma WŁASNY plik (`user://saves/<id>.json`), więc kilka
   różnych gier można trzymać naraz i wczytać dowolną z listy; nie ma
   osobnego przycisku "Zapisz" w rozgrywce.
4. **Ekran "Kto gra?"** (po "Nowa gra"): karta per miasto (Wrocław `H18`,
   Szczecin `B7`, Warszawa `R13`, Kraków `O22`, Gdańsk `L3`, Poznań `H12`,
   lista w `scripts/player_setup.gd` -> `PlayerSetup.LIST`). Na początku
   nikt nie gra. Klik w kartę = tym miastem gra człowiek (złota), zaznaczone
   pudełeczko "Gra komputer" = gra nim komputer, a miasta bez jednego i
   drugiego nie ma w grze. Potrzebny jest co najmniej jeden człowiek. Wybór
   trafia do autoloadu `GameSetup` (`playing_city_ids`, `computer_player_ids`), który
   `game_map_controller._setup_players()` odczytuje przy starcie
   `scenes/main.tscn`. Uruchomienie `main.tscn` bezpośrednio (F6 w edytorze)
   daje sześciu ludzi. W pierwszej rundzie prowadzi samouczek; można go
   pominąć i wywołać ponownie z "Ustawień" (zębatka w grze).
5. Każdy gracz zaczyna w innym mieście startowym — widzi tylko
   odkryty przez siebie fragment mapy (osobna mgła wojny per gracz). Siatka
   jest **flat-top** (płaski bok na górze/dole heksa) i pokrywa całą Polskę
   (484 heksy), a nieodkryte pola zasłaniają chmury.
6. **HUD**: górny pasek - runda i pora roku, wszystkie surowce z przychodem na
   rundę (klik = rynek), prestiż, pieniądze. Prawy pasek - miasto aktywnego
   gracza, zabytki do kupienia, akcje na wybranym polu, zmiana gracza (gdy
   gra więcej niż jeden człowiek), ustawienia dźwięku i "Zakończ rundę"
   (najpierw ruszają się komputery, potem rozlicza się runda). **Kamera**: rolka przybliża do kursora (w górę = bliżej),
   przeciąganie prawym/środkowym przyciskiem albo WASD/strzałki przesuwa.
7. **Sterowanie** (dotyczy aktualnie kontrolowanego gracza — patrz etykieta
   "Kontrolujesz" w lewym górnym rogu):
   - **Lewy klik na własnego ludzika** → zaznacza go: lekko się powiększa i
     podświetla pierścieniem (rozmiar/kolor/grubość tweakowalne w
     `GameBalance.UNIT_SELECTED_SCALE` / `_HIGHLIGHT_COLOR` / `_WIDTH`),
     albo odznacza, jeśli już był zaznaczony. Zaznaczenie służy WYŁĄCZNIE do
     wydawania rozkazów ruchu.
   - **Lewy klik na dowolny inny heks**, mając ludzika zaznaczonego → NIE
     rusza go od razu (update) - liczy trasę z pathfindingu i pokazuje jej
     **podgląd** na mapie (żółta linia + kropki na kolejnych polach). Dopiero
     **Potwierdź trasę** w nowym panelu "Trasa ludzika" (prawy dolny róg)
     faktycznie rusza ludzika, krok po kroku, zużywając punkty ruchu WG
     KOSZTU TERENU (płynny, animowany ruch - konfigurowalna prędkość
     `GameBalance.UNIT_MOVE_SPEED_PX_PER_SEC`). Jeśli trasa jest dłuższa
     niż starczy jednorazowego zapasu MP, wykonana zostaje jej część, a
     reszta zostaje zapamiętana (linia zmienia kolor na pomarańczowy) i
     **kontynuowana automatycznie po każdym kolejnym "Zakończ rundę"**, aż do
     celu - bez ponownego klikania trasy. Panel pokazuje długość/koszt trasy
     (albo postęp trasy w toku) i ma przycisk **Anuluj** (podgląd - przed
     potwierdzeniem, albo całą trwającą trasę - po). Punkty ruchu (MP) należą
     do ludzika, nie do gracza - każdy ludzik ma własną pulę. Heks zajęty
     aktualnie przez ludzika PRZECIWNIKA jest nieprzejezdny - ani jako
     przystanek, ani jako tranzyt trasy (sekcja 3 GDD, "funkcja obronna") -
     sprawdzane zarówno przy planowaniu podglądu, jak i przy KAŻDYM kroku
     trwającej trasy (mogła czekać kilka rund, sytuacja mogła się zmienić).
     **Dokładna liczba rund** (nowość) - panel "Trasa ludzika" nie pokazuje
     już binarnego "starczy w tej rundzie"/"potrwa kilka rund", tylko
     WYLICZONĄ liczbę rund (`_route_rounds_needed()`: ta runda, jeśli
     starczy aktualnych MP, inaczej ta runda plus tyle kolejnych PEŁNYCH rund
     - każda dająca `movement_points_max` świeżych punktów - ile trzeba na
     resztę kosztu), z poprawną polską odmianą ("1 rundę", "3 rundy",
     "5 rund" - `_format_rounds()`). **Trasa przelicza się na nowo po każdej
     rundzie** (nowość) - `_continue_all_queued_routes()` woła
     `_recompute_route()` dla każdej trwającej trasy PRZED próbą jej
     kontynuacji, świeżymi blokadami (pozycjami wrogich ludzików) - jeśli
     przeciwnik w międzyczasie zmienił pozycję (zablokował dotychczasową
     ścieżkę albo odsłonił wcześniej niedostępny cel), trasa się na to
     automatycznie dostosowuje, bez ręcznej interwencji gracza. **Można
     zaznaczyć jako cel trasy pole, na którym aktualnie stoi wrogi ludzik**
     (nowość) - normalnie nieosiągalne, ale zamiast odmówić trasy w ogóle,
     `_find_path_toward()` liczy ścieżkę do NAJBLIŻSZEGO osiągalnego sąsiada
     tego pola; ludzik dojdzie tam i CZEKA (panel pokazuje "Ludzik czeka na
     miejscu..."), aż gracz anuluje trasę albo przeciwnik się przesunie
     (wykryte automatycznie przy kolejnym przeliczeniu rundy, patrz wyżej) -
     prawdziwy cel trasy trzyma `Unit.route_destination`, osobno od
     praktycznego `queued_route`, które może kończyć się wcześniej.
   - **Lewy klik na heks bez zaznaczonego ludzika** → tylko zaznacza to pole
     (żółta obwódka) do inspekcji/akcji - NIE przesuwa nikogo.
   - **Prawy przycisk myszy + przeciąganie** → przesuwanie widoku kamery.
   - **Scroll** → zoom.
   - Najedź myszą na heks, żeby zobaczyć w górnym lewym rogu, co o nim wiadomo
     (nic / tylko typ terenu / pełne dane) — zgodnie z trójpoziomową mgłą
     wojny. **Panel po kliknięciu (lewy dolny róg) pokazuje dokładnie tyle
     samo** — dopóki pole jest "unexplored" widać wyłącznie jego ID (np.
     `A13`), bez typu terenu ani niczego innego; od "seen" dochodzi typ
     terenu i koszt ruchu; pełne dane (etykieta, właściciel, budynek, poziom
     zasobu) dopiero po "annexed" (patrz `_refresh_action_panel()` w
     `game_map_controller.gd`). Przyciski akcji same w sobie NIE są tak
     bramkowane — działają na prawdziwym stanie pola niezależnie od mgły
     (np. żeby przejęcie terenu przeciwnika było w ogóle możliwe), tylko
     opis tekstowy chroni informację o tym, co się na nim znajduje.
   - **Kolor drużyny wokół pola** — każdy heks, który został przez kogoś
     zaanektowany, ma dookoła grubszą kolorową obwódkę w barwie właściciela
     (ten sam kolor co jego pionek), widoczną od razu, jak tylko pole
     przestaje być "unexplored" — ten sam próg co widoczność ludzika
     przeciwnika (patrz niżej), więc terytorium wroga, które już
     zwiadowałeś, jest widoczne na mapie bez klikania w każde pole z osobna.
     Rysowana w `hex_map_view.gd` pod zwykłą/żółtą obwódką zaznaczenia, więc
     obie są widoczne naraz.
   - Panel w lewym dolnym rogu pokazuje ZAZNACZONE pole i udostępnia akcje:
     - **Napraw budynek** (na pustym polu uprawnym: **Zbuduj gospodarstwo**),
       **Wydobądź drewno** — działają na dowolnym
       zaznaczonym, już zaanektowanym WŁASNYM polu, z DOWOLNEJ odległości,
       bez potrzeby stania na nim ani obok niego. Naprawa na terenie
       chronionym nalicza karę prestiżową (sekcja niżej) - sama aneksacja
       strefy chronionej już nie karze.
     - **Karta Miasta** — osobny ekran: lista budynków charakterystycznych
       dla miasta aktywnego gracza, każdy z kosztem w zasobach i wartością
       prestiżową po odblokowaniu (sekcja 7 GDD).
     - **Drzewko Umiejętności** (nowość) — osobny ekran, analogiczny do Karty
       Miasta, ale WSPÓLNY dla wszystkich miast: 9 permanentnych upgrade'ów
       płatnych surowcami z mapy (patrz sekcja niżej).
     - **Dyplomacja** (nowość, przycisk 🤝) — osobny ekran: lista pozostałych
       graczy, DWUETAPOWY pakt o nieagresji - "Zaproponuj pakt" (samo wysłanie
       niczego nie kosztuje i niczego jeszcze nie blokuje) → drugi gracz musi
       "Akceptuj" (dopiero WTEDY pakt zaczyna obowiązywać) albo "Odrzuć" -
       "Zerwij pakt" działa tylko na już zaakceptowanym pakcie (patrz "Decyzje
       projektowe" niżej).
   - **Zaanektuj i Przejmij teren gracza żyją TYLKO w panelu "Trasa ludzika"**
     (update - oba usunięte z panelu akcji po lewej, żeby obie akcje
     wymagające fizycznej obecności ludzika miały miejsce wyłącznie w UI
     samego ludzika, nie ogólnego panelu pola). Wzajemnie się wykluczają,
     zależnie od tego, kto jest właścicielem zaznaczonego pola: **Zaanektuj**
     dla pola niczyjego, **Przejmij teren gracza** dla pola innego gracza -
     oba działają TYLKO gdy jeden z twoich ludzików stoi dokładnie na tym
     polu i kosztują tyle samo punktów ruchu (`GameBalance.ANNEX_MP_COST`).
     **Aneksacja wymaga też sąsiedztwa** (nowość) - da się zaanektować TYLKO
     pole graniczące z polem, które już posiadasz (terytorium rośnie spójnie,
     nie "skacze" po mapie) - `GameManager.has_adjacent_owned_hex()`, ten sam
     warunek gasi przycisk w UI i blokuje samo działanie. Jedyny wyjątek to
     startowa stolica gracza, aneksowana automatycznie na starcie gry (nie
     ma jeszcze czego sąsiadować).
     **Przejęcie terenu gracza** (update, sekcja 5 GDD) wymaga teraz - tak
     jak aneksacja - fizycznej obecności (poprzednio działało z dowolnej
     odległości) i **nie da się przejąć stolicy** żadnego gracza (chroniona
     na stałe, `HexData.is_capital`); dymek po najechaniu na przycisk pokazuje,
     że kosztuje to MP (znaną z góry liczbę) oraz "nieznaną liczbę prestiżu" -
     dokładna kwota zależy od prestiżu przeciwnika, którego gra celowo nie
     ujawnia w UI. Zawsze da się spróbować, nawet z niewystarczającym
     prestiżem:
     - **Wystarczający prestiż** (ściśle większy niż obrońcy) → sukces:
       przejmujesz pole, TY płacisz prestiż (kwota liczona jako % prestiżu
       obrońcy, ale zdejmowana z TWOJEGO konta) - obrońca nie traci NIC
       (update: patrz "Decyzje projektowe" niżej).
     - **Niewystarczający prestiż** → nieudana próba: obrońca NIE TRACI NIC,
       ale ty tracisz prestiż proporcjonalnie do przewagi obrońcy (im
       bardziej nierówna próba, tym droższa porażka) - MP i tak zostaje
       wydane, bo próba faktycznie zaszła.
     - Gracz z odblokowanym skillem "Umocnienia" jest droższy do zaatakowania
       - napastnik płaci o 50% więcej prestiżu za udane przejęcie jego pola
       (patrz "Drzewko Umiejętności" niżej).
     Panel ma też przełącznik **Anektuj napotkane pola** - gdy włączony na
     danym ludziku, automatycznie aneksuje KAŻDE niczyje pole (i sąsiadujące
     z już posiadanym - powyższy warunek dotyczy też auto-aneksacji), przez
     które ten ludzik przejdzie podczas wykonywania trasy (także
     wielorundowej), bez ręcznego klikania po każdym kroku. **Aneksacja pola,
     na którym ludzik AKTUALNIE stoi, ma pierwszeństwo nad dalszym ruchem**
     (update) - jeśli akurat brakuje MP na aneksację, ludzik NIE idzie dalej
     pomijając to pole, tylko czeka na nim, aż starczy MP (w kolejnej
     rundzie). Ludzik NIE marnuje jednak przy tym ruchu, na który akurat MU
     starcza - wejście na pole i jego aneksacja są osobnymi krokami: gdy
     starcza MP na oba, dzieją się jedno po drugim w TEJ SAMEJ rundzie (jak
     dotąd); gdy starcza tylko na wejście, ludzik i tak robi ten krok, a samą
     aneksację dokańcza na początku kolejnej rundy - zamiast bezczynnie stać
     w miejscu przez całą rundę tylko dlatego, że nie starczyłoby na oba
     naraz (MP, których by tak czy inaczej nie zużył, i tak przepadają na
     koniec rundy). Pole, które i tak nie kwalifikuje się do aneksacji (np.
     nie sąsiaduje jeszcze z niczym posiadanym), nie wstrzymuje trasy - nie
     ma na co czekać, więc ludzik po prostu przez nie przechodzi.
     (Auto-aneksja dotyczy tylko NICZYJICH pól - przejęcie terenu gracza
     zawsze wymaga ręcznego kliknięcia, ze względu na jego karny charakter
     przy porażce.) **Podgląd kosztu trasy uwzględnia auto-aneksację**
     (nowość) - jeśli przełącznik jest włączony, "koszt X MP" pokazywany przy
     podglądzie trasy dolicza też koszt aneksacji każdego obecnie niczyjego
     pola na niej, więc trasa z włączonym auto-anektowaniem wychodzi (trafnie)
     droższa i liczba rund pokazana w panelu (patrz wyżej) rośnie odpowiednio.
   - **Rozwijana lista graczy** ("Zmiana gracza") — wybierz z listy KONKRETNEGO
     gracza, na którego chcesz przełączyć kontrolę (nie ma już cyklicznego
     "następny gracz"). Nie kończy niczyjej tury, nie wpływa na rundę.
   - **Zakończ rundę** — przelicza rundę (regeneracja lasu, dochód, odnowienie
     MP wszystkich ludzików wszystkich graczy) w dowolnym momencie, NIE
     zmieniając, który gracz jest akurat kontrolowany. Kontrola gracza i
     przeliczenie rundy to dwie całkowicie niezależne rzeczy (sekcja 8 GDD
     dopuszcza "na przemian LUB jednocześnie").
8. Dla testu niższego poziomu (bez UI/kamery/grafiki) nadal działa
   `scenes/main_test.tscn` (F6 na tej scenie) — smoke test Fazy 0-1 (dane,
   aneksacja, wydobycie lasu, tura) **plus** Faz 6-9 (drugi gracz, blokada
   ruchu przez `HexPathfinder`, przejęcie terytorium, kara za strefę
   chronioną, odblokowanie budynku Karty Miasta) — wszystko jako czytelne
   logi w konsoli, bo w tym trybie nie ma węzłów `Unit`/kamery do klikania.

## Gra online

Każdy potrzebuje tej samej wersji gry. Rundę zawsze zmienia host, bez czekania
na czyjąkolwiek gotowość. Są dwa sposoby:

- **u hosta** - gra trwa, dopóki host ma ją włączoną (kroki niżej),
- **na osobnym serwerze** - gra trwa cały czas i każdy wchodzi, kiedy chce,
  także gdy hosta nie ma (patrz "Osobny serwer"). Ten sam serwer może też
  wystawiać stronę, na której się gra (patrz "Własny serwer ze stroną").

1. **Host**: "Gra online" → "Nowa gra" (albo "Wczytaj zapis"). W poczekalni
   jest adres z przyciskiem "Kopiuj" - wyślij go znajomym.
2. **Goście**: "Gra online" → wklej adres → "Dołącz".
3. Każdy klika wolne miasto. Kto pierwszy, ten lepszy; do startu można zmienić
   na inne wolne. Przy wolnych miastach host może zaznaczyć "Gra komputer";
   pozostałych nie ma w grze.
4. Host klika "Rozpocznij grę". Wszyscy grają jednocześnie, każdy widzi tylko
   swoją mapę. "Zakończ rundę" ma **tylko host** i klika, kiedy chce.

Kto straci połączenie, dołącza ponownie tym samym adresem i wraca do swojego
miasta; do tego czasu gra nim komputer. Spóźniony gracz może wejść w trakcie
gry: przejąć miasto komputera albo zacząć od nowa w takim, którego dotąd nie
było w grze (chyba że jego pole ktoś już zajął). Zapis powstaje tylko u hosta.

**Czat.** W poczekalni jest obok miast, a w grze pod przyciskiem w lewym górnym
rogu (albo Enter; Esc zamyka). Widzą go wszyscy w grze. Osiem emotek wysyła się
jednym kliknięciem i pokazują się też nad miastem autora, jeśli je odkryłeś.

**Połączenie przez internet.** Gra używa portu **TCP 24680** (gdy jest zajęty,
bierze następny i dopisuje go do adresu). Host przy zakładaniu gry prosi router
o otwarcie tego portu (UPnP) i zamyka go po wyjściu. Jeśli poczekalnia napisze,
że się nie udało, zostają trzy sposoby:

- ręczne przekierowanie portu TCP 24680 na komputer hosta w ustawieniach
  routera (nie zadziała, gdy operator nie daje publicznego adresu),
- wspólna sieć VPN, np. Tailscale albo Radmin VPN - goście wpisują adres hosta
  z tej sieci,
- tunel, np. `cloudflared tunnel --url http://localhost:24680` - goście wklejają
  otrzymany adres `https://...`.

Zapora systemu może przy pierwszym hostowaniu zapytać o zgodę na połączenia.

### Osobny serwer

Ten sam program uruchomiony bez okna na komputerze, który działa cały czas.
Pierwsza osoba, która dołączy, zostaje hostem - więc wejdź na niego przed
wysłaniem adresu znajomym. Wszyscy, także host, łączą się przez "Gra online" →
"Dołącz do gry".

- Miasto nieobecnego gracza **zostaje jego** - nie gra nim komputer. Można
  wyjść, wrócić za dwa dni i grać dalej, a zaplanowana trasa ludzika idzie w tym
  czasie co rundę.
- Host zmienia rundę, gdy wejdzie. Dopóki tego nie zrobi, trwa ta sama runda.
- Host może zwolnić miasto kogoś, kto przestał grać (okno dyplomacji), i zacząć
  na serwerze nową grę (ustawienia).
- Serwer poznaje graczy po komputerze lub przeglądarce. Kto je zmieni, wejdzie
  do swojego miasta po zwolnieniu go przez hosta. Gdy zmieni je host, uruchom
  serwer raz z opcją `--new-host`: hostem zostanie następna osoba, która wejdzie.
- Gra zapisuje się 2 sekundy po ruchu, więc restart serwera nic nie psuje.

### Własny serwer ze stroną

Jeden komputer wystawia stronę z grą i prowadzi grę online. Gracze otwierają
adres w przeglądarce, klikają "Gra online" → "Dołącz" i niczego nie instalują ani
nie wpisują. Gra lokalna też działa na stronie.

**Co jest potrzebne:** serwer VPS z Linuksem i Dockerem (do budowania ok. 2 GB
pamięci, sama gra zużywa ok. 300 MB) oraz domena albo subdomena, której rekord A
wskazuje na ten serwer. Zwykły hosting stron (sam FTP i PHP) nie wystarczy, bo nie
pozwala uruchomić programu. W zaporze muszą być otwarte porty 80 i 443.

W głównym folderze repozytorium na serwerze:

```
echo "DOMENA=gra.przyklad.pl" > .env     # adres strony, bez https://
docker compose up -d --build             # pierwszy raz trwa kilka minut
docker compose logs gra                  # "Serwer: działa na porcie TCP 24680"
```

Certyfikat HTTPS zdobywa i odnawia sam serwer strony (Caddy). **Wejdź do gry jako
pierwszy**, zanim wyślesz adres znajomym: pierwsza osoba zostaje hostem.

- **Aktualizacja gry:** `git pull`, a potem `docker compose up -d --build`. Trwająca
  gra zostaje, gracze odświeżają stronę.
- **Host zmienił komputer:** `docker compose stop gra`, potem
  `docker compose run --rm gra --new-host`, po napisie "Serwer: działa" Ctrl+C
  i `docker compose up -d`. Hostem zostanie następna osoba, która wejdzie.
- **Zapisy gry** są w wolumenie Dockera `polska_dane`. Nie używaj
  `docker compose down -v`, bo je usuwa.
- **Na serwerze działa już inna strona** (porty 80 i 443 zajęte): wpisz do `.env`
  trzy linie `DOMENA=:80`, `PORT_HTTP=127.0.0.1:8080` i `PORT_HTTPS=127.0.0.1:8443`,
  a w dotychczasowym serwerze WWW przekaż całą subdomenę gry na
  `http://127.0.0.1:8080`, razem z WebSocketami (nginx: `proxy_http_version 1.1` oraz
  nagłówki `Upgrade` i `Connection "upgrade"`). HTTPS zapewnia wtedy on. Gra musi
  mieć własną (sub)domenę, nie podfolder.

Kto ma zainstalowaną grę, też może dołączyć: wpisuje adres `https://gra.przyklad.pl`.

### Sam serwer gry, bez strony

**Uruchomienie w Dockerze** (własny serwer VPS albo komputer z Linuksem), w
głównym folderze repozytorium:

```
docker build -t polska-serwer .
docker run -d --name polska --restart unless-stopped --init \
    -p 24680:24680 -v polska-dane:/data polska-serwer
docker logs polska
```

**Bez Dockera**, np. na starym komputerze w domu:
`godot --headless --path godot_project -- --server` (najpierw raz otwórz projekt
w edytorze) albo wyeksportowana gra: `Polska.exe --headless -- --server`. Port
zmienia `--port=N`. Do domu trzeba wpuścić graczy z internetu tak samo, jak u
hosta (patrz "Połączenie przez internet").

**Hosting, który buduje z `Dockerfile`** potrzebuje: 512 MB pamięci (serwer
zużywa ok. 200 MB), trwałego dysku podpiętego pod `/data` i portu 24680 (albo
zmiennej `PORT`). Bez trwałego dysku gra zniknie przy każdym restarcie, więc
darmowe plany, które dysku nie dają, się nie nadają. Jeśli hosting daje adres
`https://...`, wpisujcie w grze właśnie jego.

**Eksport.** `export_presets.cfg` ma gotowe "Windows" i "Web" (Project →
Export; Godot poprosi o pobranie szablonów 4.2.2). "Strona serwera" to "Web",
który sam łączy się z adresem swojej strony - używa go `../Dockerfile`. W przeglądarce można grać
lokalnie i **dołączać** do gry online, ale nie da się jej założyć u siebie, bo
strona nie może przyjmować połączeń. Z osobnym serwerem wystarczy przeglądarka
każdemu, także hostowi. Strona pod `https://` połączy się tylko z adresem
`https://`/`wss://`, czyli host potrzebuje wtedy tunelu. Serwer strony musi
wysyłać nagłówki `Cross-Origin-Opener-Policy: same-origin` i
`Cross-Origin-Embedder-Policy: require-corp` (na itch.io to opcja
"SharedArrayBuffer support").

## Co jest w środku

```
godot_project/
├── project.godot            # main_scene = scenes/main_menu.tscn, autoloady
├── autoloads/
│   ├── map_data.gd           # wczytuje data/map_data.json, sąsiedzi, dołącza
│   │                          # REALNE budynki z pola "building" w JSON
│   ├── game_manager.gd       # gracze, aneksacja, naprawa, wydobycie lasu,
│   │                          # przejęcia, kara za strefy chronione, Karta Miasta
│   ├── turn_manager.gd       # kolejność graczy, przeliczenie rundy
│   ├── market_manager.gd     # symulacja cen rynku surowców + kupno/sprzedaż
│   │                          # (patrz "Rynek surowców" wyżej)
│   ├── random_event_manager.gd  # losowe wydarzenia (patrz "Wydarzenia
│   │                              # losowe" niżej)
│   ├── game_setup.gd         # GameSetup: kto prowadzi które miasto,
│   │                          # przekazany do game_map_controller.gd
│   ├── save_manager.gd       # SaveManager: zapis/wczytanie gry - jeden plik
│   │                          # PER ROZGRYWKA (user://saves/<id>.json),
│   │                          # list_saves() do ekranu wczytywania - patrz
│   │                          # "Decyzje projektowe"
│   ├── diplomacy_manager.gd  # DiplomacyManager: Pakt o nieagresji (patrz
│   │                          # "Decyzje projektowe")
│   ├── audio_manager.gd      # AudioManager: efekty, wiatr, muzyka, głośność
│   └── online_manager.gd     # OnlineManager: hostowanie, dołączanie, kto ma
│                              # które miasto, adres i router (UPnP)
├── resources/
│   ├── hex_data.gd              # class_name HexData (Resource)
│   ├── building.gd               # class_name Building (Resource)
│   ├── player_data.gd            # class_name PlayerData (Resource) - kolor
│   │                              # drużyny + akumulatory efektów skilli
│   ├── skill_data.gd             # class_name SkillData (Resource) - węzeł
│   │                              # drzewka umiejętności
│   └── city_buildings_data.gd    # statyczne dane Karty Miasta per miasto startowe
├── scripts/
│   ├── game_server.gd           # GameServer: osobny serwer gry online
│   │                              # (`-- --server`, ../Dockerfile,
│   │                              # ../compose.yaml, ../serwer/)
│   ├── game_balance.gd          # WSZYSTKIE stałe balansu w jednym miejscu -
│   │                              # tu tweakuj prędkość ludzika, MP, wygląd
│   │                              # zaznaczenia...
│   ├── player_setup.gd          # PlayerSetup.LIST - lista miast/graczy,
│   │                              # współdzielona przez start_screen.gd i
│   │                              # game_map_controller.gd
│   ├── plural.gd                # Plural: odmiana po liczbie (1 rundę, 2 rundy, 5 rund)
│   ├── user_settings.gd         # UserSettings: user://settings.cfg (głośność,
│   │                              # obejrzany samouczek) - osobno od zapisu gry
│   ├── skill_tree_data.gd       # SkillTreeData.get_skills() - 9 upgrade'ów
│   │                              # drzewka umiejętności
│   ├── market_balance.gd        # MarketBalance - parametry symulacji cen
│   │                              # rynku (P_eq/k/V_R per surowiec + globalne)
│   ├── hex_grid_utils.gd        # matematyka siatki - offset "even-q", flat-top
│   └── hex_pathfinder.gd        # A* (AStar2D) po heksach, wg kosztu terenu,
│                                  # z opcjonalną listą heksów wykluczonych (blokada PvP)
├── scenes/
│   ├── main_menu.tscn / main_menu.gd  # ekran główny (main_scene) - Nowa
│   │                              # gra/Wczytaj grę/Zakończ grę
│   ├── load_game_screen.tscn / load_game_screen.gd  # lista WSZYSTKICH
│   │                              # zapisanych rozgrywek (SaveManager.list_saves())
│   │                              # do wyboru, "Wstecz" wraca do main_menu.tscn
│   ├── start_screen.tscn / start_screen.gd  # ekran "Kto gra?" - które miasta
│   │                              # prowadzą ludzie, które komputer, a których
│   │                              # nie ma w grze,
│   │                              # "Wstecz" wraca do main_menu.tscn
│   ├── online_screen.tscn / online_screen.gd  # "Gra online": załóż / dołącz
│   ├── online_lobby.tscn / online_lobby.gd    # poczekalnia z wyborem miast
│   ├── online_session.gd         # OnlineSession: przesyłanie widoku gry gościom
│   ├── chat_box.gd               # ChatBox: rozmowa, emotki i pole do pisania
│   ├── game_chat.gd              # GameChat: czat na mapie (przycisk, dymki)
│   ├── emote_bubble.gd           # EmoteBubble: emotka nad miastem
│   ├── player_actions.gd         # PlayerActions: jedyna droga każdej akcji
│   │                              # gracza - lokalnego i online
│   ├── settings_panel.tscn / settings_panel.gd  # okno "Ustawienia" (menu i gra)
│   ├── computer_player.gd        # ComputerPlayer: cała tura gracza komputerowego
│   ├── tutorial.gd               # Tutorial: dymki pierwszej rundy
│   ├── main.tscn                # scena grywalna (Fazy 2-9) - kamera, mapa,
│   │                              # ludzik (+ do 6 tworzonych w kodzie), UI,
│   │                              # Karta Miasta, Drzewko Umiejętności
│   ├── game_map_controller.gd   # orchestracja: ruch/trasy, mgła, akcje na
│   │                              # polu, wybór gracza, PvP, Karta Miasta,
│   │                              # Drzewko Umiejętności, tury komputerów,
│   │                              # _load_saved_game() (SaveManager)
│   ├── hex_map_view.gd          # mapa: plansza, rzeki, granice państw graczy,
│   │                              # klikanie/hover; składa poniższe warstwy
│   ├── terrain_view.gd          # TerrainView: ciągłe podłoże całej mapy
│   │                              # (+ ui/terrain.gdshader), barwy pór roku
│   ├── terrain_props.gd         # TerrainProps: drzewa, góry, miasta, budynki
│   │                              # rozsiane przez granice heksów
│   ├── sheep_view.gd            # SheepView: owce skaczące po pastwiskach
│   ├── ship_view.gd             # ShipView: statki na Bałtyku i jeziorach
│   ├── rain_view.gd             # RainView: wiosenne deszcze i kółka na ziemi
│   ├── bird_view.gd             # BirdView: mewy, bociany, gęsi i gawrony
│   ├── hex_map_overlay.gd       # HexMapOverlay: to, co się rusza albo leży NA
│   │                              # kafelkach - zaznaczenie, trasa, ogień,
│   │                              # nazwy, znaczniki surowca/naprawy
│   ├── fog_of_war_view.gd       # FogOfWarView: chmury nad nieodkrytym (maska
│   │                              # + ui/fog_of_war.gdshader)
│   ├── camera_controller.gd     # zoom do kursora (rolka), pan (PPM/WASD)
│   ├── unit.gd                   # wizualny pionek gracza: płynny ruch (Tween),
│   │                              # własne MP, zaznaczenie (skala + podświetlenie),
│   │                              # zatwierdzona trasa wielorundowa (queued_route)
│   │                              # - jeden na gracza na start, ale
│   │                              # player_units w kontrolerze to już
│   │                              # Array[Unit] per gracz (skill "Drugi ludzik"
│   │                              # dodaje kolejnego bez zmian w reszcie logiki),
│   │                              # add_to_group("units") - patrz SaveManager
│   ├── notifications_panel.gd    # UI panelu powiadomień (kropka "i" w pasku
│   │                              # bocznym) - patrz "Wydarzenia losowe" niżej
│   ├── skill_tree_panel.gd       # UI Drzewka Umiejętności - radialny graf,
│   │                              # prawie cały ekran, najwyższa warstwa UI,
│   │                              # jedno współdzielone okienko szczegółów
│   ├── skill_graph_view.gd       # rysuje węzeł centralny + linie do węzłów
│   │                              # (Drzewko Umiejętności) + pan/zoom myszką
│   ├── skill_node_dot.gd         # pojedynczy węzeł drzewka - heks z ikoną i
│   │                              # nazwą, kolor wg stanu
│   ├── market_panel.gd           # UI strony rynku jednego surowca - wykres,
│   │                              # kupno/sprzedaż (patrz "Rynek surowców" wyżej)
│   ├── diplomacy_panel.gd        # UI Paktu o nieagresji - lista pozostałych
│   │                              # graczy, zawrzyj/zerwij pakt (patrz
│   │                              # "Decyzje projektowe")
│   └── main_test.tscn / main_test.gd   # smoke test Fazy 0-1 + Faz 6-9 (bez grafiki)
├── theme/
│   ├── ui_theme.tres           # WYGLĄD całego UI w jednym miejscu (panele,
│   │                             # przyciski, etykiety) - edytowalne wizualnie
│   │                             # w Godot Theme Editor, podpięte do main.tscn
│   └── palette.gd               # class_name Palette - nazwane stałe kolorów
│                                 # z makiety UI (jedno źródło prawdy)
├── ui/
│   ├── hex_shape.gd             # class_name HexShape - rysuje/rasteryzuje
│   │                             # heksagon (zaokrąglone rogi) dla odznak/
│   │                             # ikon/pipsów UI
│   ├── unit_card.gd             # class_name UnitCard - pływająca, przeciągalna
│   │                             # karta ludzika nad mapą
│   ├── price_chart_view.gd      # class_name PriceChartView - ręcznie rysowany
│   │                             # wykres liniowy ceny (Rynek surowców)
│   ├── game_icons.gd            # class_name GameIcons - wszystkie ikony +
│   │                             # rząd kosztów "ikona + liczba"
│   ├── panel_motion.gd          # wspólna animacja otwierania okien
│   ├── menu_background.gd       # tło ekranów przed grą
│   ├── tile_atlas.gd            # GENEROWANY przez tools/art/pack.py
│   ├── *.gdshader               # podłoże mapy, kołysanie drzew, mgła wojny,
│   │                             # cienie chmur i promienie słońca
│   └── ambient_weather_view.gd  # class_name AmbientWeatherView - ręcznie
│                                 # rysowane cząsteczki (śnieg/żar/liście)
├── assets/
│   ├── audio/                   # efekty, wiatr i muzyka (syntezowane)
│   ├── map/                     # atlas modeli + plansza (renderowane), jeziora, rzeźba
│   ├── icons/                   # ikony surowców (rysowane), pionek, icons/ui/ -
│   │                             # Tabler Icons (MIT, licencja obok),
│   │                             # icons/emotes/ - emotki czatu (własne)
│   ├── ui/                      # tekstury drewna/pergaminu/przycisków
│   ├── menu/title.webp          # diorama z ekranu głównego
│   └── fonts/                   # Nunito (tekst) i Paytone One (nagłówki), OFL
├── data/map_data.json         # wygenerowane przez tools/generate_map.py
├── tools/
│   ├── generate_map.py          # mapa z prawdziwej geografii (lista obiektów!)
│   ├── grid.py                  # siatka pól wspólna dla generatorów
│   ├── trace_regions.py         # krainy, jeziora i rzeki z map zpe.gov.pl
│   ├── rivers.py                # poprawki rzek: ujścia, jeziorka w korytach
│   ├── geography/               # wynik trace_regions.py + spis krain
│   ├── convert_kml_to_json.py   # dawny konwerter KML - już nieużywany
│   ├── audio/make_audio.py      # generator wszystkich dźwięków i muzyki
│   └── art/                     # generator całej grafiki (Blender/Python)
└── icon.svg
```

Mapę i grafikę można odtworzyć albo zmienić skryptami z `tools/` (gra ich nie
używa - to narzędzia deweloperskie):

```
npm pack world-atlas@2            # countries-10m.json (Natural Earth)
pip install numpy scipy pillow bpy
python tools/generate_map.py countries-10m.json .      # data/map_data.json, jeziora, rzeźba
python tools/trace_regions.py mezo.png makro.png .     # tylko gdy zmieniasz krainy/rzeki
python tools/art/make_backdrop.py countries-10m.json czcionka.ttf .
python tools/art/render_tiles.py kafelki/ [regex] [i/n]  # PNG modeli
python tools/art/render_props.py pionek/               # pionek
python tools/art/draw_icons.py .                       # ikony surowców (Chromium)
python tools/art/pack.py kafelki/ pionek/ .            # atlas + pionek
python tools/art/draw_birds.py .                       # ptaki
python tools/art/make_ui.py .                          # tekstury interfejsu
python tools/art/render_menu.py tlo.png                # tło menu
python tools/audio/make_audio.py assets/audio          # dźwięki i muzyka (ffmpeg)
```

### Budynki - "znajdź i napraw" (sekcja 2.3/3 GDD)

(Opis pochodzi z czasów konwertera KML; format pola `building` jest ten sam w
obecnym `tools/generate_map.py`.) Konwerter rozpoznawał w etykietach KML realne obiekty gospodarcze (gazoport,
huta, fabryka, zakłady, elektrownia, rafineria, kopalnia, stocznia, złoża...)
i zapisuje je jako pole `"building"` przy każdym heksie w `map_data.json` -
`{"name": "<etykieta z KML>", "produces_resource": "<zasób albo none>"}`.
KAŻDY heks z rozpoznanym zasobem (włącznie ze zwykłym "obszar rolniczy" ->
food, sekcja 6 GDD: "każdy posiadany heks z zasobem daje stały dochód")
dostaje budynek; heksy z etykietą wskazującą na obiekt przemysłowy, ale bez
dopasowanego surowca (np. "LG chem - fabryka baterii") też dostają budynek -
da się go znaleźć/naprawić, tylko na razie nic nie produkuje (otwarte
pytanie GDD o przetwarzaniu surowiec→produkt, sekcja 6/11).

`map_data.gd` (`_attach_building`) czyta to pole wprost - koniec z placeholderowym
"COPPER (placeholder)"; budynek na mapie ma teraz swoją prawdziwą nazwę z KML
(np. "Huta miedzi Głogów KGHM"). Wszystkie budynki startują
niedziałające (`building_damaged = true`): obiekty z mapy trzeba zaanektować i
naprawić, a gospodarstwo zbudować od zera, żeby zaczęły generować surowiec (`GameBalance.BUILDING_RESOURCE_INCOME_PER_TURN` na rundę).

### Pory roku (nowość) - wpływają na rolnictwo

Cztery pory roku w cyklu, wyliczane WPROST z numeru rundy - `#Runda mod 4`
(`TurnManager.get_current_season()`) - bez żadnego osobnego pola stanu, więc
pora roku nigdy nie może się rozjechać z faktycznym numerem rundy. Kolejność
(`GameBalance.Season`: `WINTER = 0, SPRING = 1, SUMMER = 2, AUTUMN = 3`)
dobrana tak, żeby runda 1 (start gry) wypadała na Wiosnę - naturalny "początek
roku". Widoczna w UI obok numeru rundy (etykieta prestiżu/rundy w lewym górnym
rogu) i w komunikacie po każdym "Zakończ rundę".

Na razie pora roku wpływa TYLKO na rolnictwo (pola typu
`HexData.TerrainType.AGRICULTURAL`, `HexData.is_agricultural()`) - reszta
gospodarki (las, przemysł) nie jest sezonowa. `TurnManager._process_resource_income()`
mnoży zwykły `BUILDING_RESOURCE_INCOME_PER_TURN` z pól rolniczych przez
`GameBalance.SEASON_FOOD_MULTIPLIER` bieżącej pory roku (tej z KOŃCZĄCEJ się
rundy, nie nowej - `round_number` jest inkrementowane dopiero po przeliczeniu
dochodu w `end_round()`):

| Pora roku | Mnożnik dochodu z pól rolniczych |
|---|---|
| Zima (WINTER) | ×0 - "martwy sezon", pola leżą odłogiem |
| Wiosna (SPRING) | ×0,5 - zasiewy, niska wydajność |
| Lato (SUMMER) | ×1 - wzrost, zwykła/pełna wydajność |
| Jesień (AUTUMN) | ×2 - żniwa, szczyt plonów |

To czysty mnożnik dochodu - nie dotyka `resource_level`/regeneracji (te
mechanizmy są specyficzne dla lasu, sekcja 6.1 GDD) ani kosztu ruchu po polu
rolniczym (bez zmian, wciąż z `HexData.MOVEMENT_COST`). Wartości mnożników to
placeholdery do dostrojenia podczas testów balansu, tak jak reszta stałych w
`GameBalance` (sekcja 11 GDD).

### Rynek surowców (nowość) - kupno/sprzedaż z symulowaną ceną

Na życzenie: "Chcę aby dało się kliknąć tam gdzie wyświetlany jest zasób aby
otworzyć stronę rynku tego zasobu - widać na niej wykres ceny w ostatnich
rundach oraz jest możliwość kupna i sprzedaży", zaimplementowane wg
przesłanego dokumentu "Model Ekonomii Rynku" (wzór, parametry i wyniki
weryfikacji symulacją - patrz sekcje 1-7 tamtego dokumentu). Kliknięcie
dowolnej "kropki surowca" w pasku górnym otwiera jego stronę rynku (nowy
`MarketPanel`, ten sam wzorzec co Karta Miasta/Drzewko Umiejętności - jeden
współdzielony panel, `open_for_resource()` przełącza, który surowiec akurat
pokazuje) - wykres ceny z ostatnich rund, aktualna cena kupna/sprzedaży, i
przyciski Kup/Sprzedaj.

**Nowa waluta "Pieniądze"** (`PlayerData.money`, start: 200) - dokument
zakłada, że każdy surowiec ma cenę w jakiejś wspólnej jednostce, a gra
wcześniej nie miała żadnej waluty (tylko same surowce i Prestiż, który już
ma inne znaczenie: reputacja, wydawana na przejęcia terenu/odblokowania
budynków). Zapytany wprost, użytkownik wybrał osobną, nową walutę zamiast
przeciążania Prestiżu czy czystego barteru surowiec-za-surowiec (ten
ostatni odbiegałby najdalej od wzoru w dokumencie, który liczy cenę KAŻDEGO
surowca niezależnie, zakładając wspólną jednostkę rozliczeniową).

Kluczowe pliki:
- `scripts/market_balance.gd` - `class_name MarketBalance`: parametry
  per surowiec (`P_eq`, `k`, `V_R` - dokładnie tabela z sekcji 5 dokumentu)
  i globalne (`λ`, `γ`, `μ`, `σ`, `σ_b`, `φ`, `CAP_FRACTION` - sekcja 4),
  plus `trade_limit()`/`spread()`.
- `autoloads/market_manager.gd` - nowy autoload: `price_history`/`eta_s`/
  `eta_d` per surowiec, `attempt_trade()` (limit na rundę/gracza/kierunek,
  sprawdzenie stać-cię/masz-zapas, natychmiastowe przesunięcie
  pieniędzy/surowca), `process_round_end()` (wywoływane z
  `TurnManager.end_round()` - **cena zmienia się TYLKO raz na rundę**,
  dokładnie jak w pseudokodzie dokumentu; handel w trakcie rundy tylko
  ZBIERA presję popytu/podaży, nie rusza ceny natychmiast). Formuła
  (`_update_price()`) to bezpośrednie tłumaczenie wzoru z sekcji 3.1-3.4
  dokumentu na GDScript, 1:1, łącznie z liczeniem w przestrzeni
  logarytmicznej i osłabianiem tempa powrotu do równowagi wraz z wielkością
  odchylenia (sekcja 3.4/6.6).
- `ui/price_chart_view.gd` - `class_name PriceChartView extends Control`:
  ręcznie rysowany wykres liniowy (`_draw()`) - Godot nie ma wbudowanego
  widgetu do wykresów. Łamana przez punkty ceny + lekko wypełniony obszar
  pod nią, bez linii odniesienia i bez etykiet osi (restylizacja wg
  `UI_Gry_Makieta_11.html` - panel rynku celowo NIE pokazuje niczego o TYM,
  DLACZEGO cena jest taka, jaka jest, patrz niżej). Panel rynku pokazuje
  ostatnie 8 rund (`MarketPanel.CHART_ROUNDS`) - sam model trzyma PEŁNĄ
  historię (potrzebną też do liczenia momentum), to tylko ograniczenie
  wyświetlania, żeby wykres się nie zagęszczał w długiej rozgrywce.
- `scenes/market_panel.gd` - UI strony rynku (ten sam wzorzec co
  `city_card_panel.gd`), z `HSlider` do wyboru ilości - jego `max_value` to
  cały limit na rundę, więc suwak strukturalnie NIE POZWALA wybrać ilości
  przekraczającej limit (w przeciwieństwie do wcześniejszego `SpinBox`,
  w którym dało się wpisać liczbę większą niż dostępna część limitu).
  Zamiast osobnego komunikatu o błędzie przyciski Kup/Sprzedaj same się
  wyłączają (`disabled`), gdy bieżąca ilość akurat nie jest
  dostępna/opłacalna (przekroczony pozostały limit, brak pieniędzy/zapasu) -
  zapobieganie zamiast błędu do przeczytania, zgodnie z minimalizmem
  makiety (sekcja "Restylizacja UI wg makiety `UI_Gry_Makieta_11.html`"
  niżej).

### Wydarzenia losowe (nowość)

Na życzenie: "Chcę abyś dodał random event który wydaża się napewno co
5 rund. Oraz jest szansa 5% w każdej rundzie na dodatkowy event", z listą
9 konkretnych wydarzeń pogrupowanych w 4 kategorie (żywioł/pogoda,
gospodarka, kontrola, rzadkie/specjalne - "Łagodna zima" była w pierwszej
wersji listy, usunięta na późniejsze życzenie: "Usuń łagodną zimę", patrz
"Decyzje projektowe" niżej). Nowy autoload
`autoloads/random_event_manager.gd`, wołany z `TurnManager.end_round()`
JAKO PIERWSZY (przed regeneracją lasu i naliczeniem dochodu - patrz
komentarz tam), więc świeżo wylosowane wydarzenie wpływa od razu na WYNIK
BIEŻĄCEJ rundy, nie dopiero następnej.

- **Włącznik/wyłącznik** - `GameBalance.RANDOM_EVENTS_ENABLED` (domyślnie
  `true`). `RandomEventManager.process_round_end()` sam sprawdza tę flagę
  na wejściu i wraca bez efektu, gdy `false` - `TurnManager` woła ją
  bezwarunkowo co rundę, bez własnej kopii tego samego warunku.
- **Losowanie**: jedno wydarzenie GWARANTOWANE co
  `GameBalance.RANDOM_EVENT_GUARANTEED_INTERVAL` (5) rund, plus osobna,
  niezależna `GameBalance.RANDOM_EVENT_EXTRA_CHANCE` (5%) szansa sprawdzana
  w KAŻDEJ rundzie (także tej z gwarantowanym wydarzeniem - może więc
  wypaść więcej niż jedno wydarzenie naraz).
- **Losowanie samo jest DWUETAPOWE** (na życzenie: "Chcę aby system
  losowania eventówy był trochę zmieniony", patrz "Decyzje projektowe"
  niżej po pełny opis): (1) najpierw KATEGORIA -
  `GameBalance.RANDOM_EVENT_SINGLE_PLAYER_CHANCE` (50%) szansy na "dla 1
  gracza", inaczej "dla wszystkich"; (2a) "dla wszystkich" - losuje JEDNO
  z dwóch takich wydarzeń; (2b) "dla 1 gracza" - osobno losuje, ILU
  graczy (1 do liczby graczy w grze) dostanie w tej samej turze WŁASNE
  wydarzenie, i dla KAŻDEGO z osobna losuje NIEZALEŻNIE jego konkretne
  wydarzenie - może więc naraz wypaść kilku różnych graczy z różnymi
  wydarzeniami.
- **Każde wydarzenie losowane TYLKO spośród aktualnie sensownych opcji** -
  np. "Pożar lasu" nigdy nie wypadnie danemu graczowi, jeśli akurat nie
  posiada niepłonącego pola lasu, zamiast wylosować wydarzenie, które by
  nic nie zrobiło. Jedyny wyjątek: "Inspekcja środowiskowa" jest zawsze
  dostępna - "brak naruszeń" to sama w sobie sensowna informacja.
- **Wydarzenia wieloturowe** (Strajk górniczy, Plaga szkodników,
  Rekordowe żniwa) są przechowywane jako "aktywne DO rundy X" (nie jako
  malejący licznik dekrementowany co rundę) - odczyt po prostu porównuje
  `TurnManager.round_number` z zapisaną wartością, więc nie ma ryzyka
  rozjazdu przy dekrementowaniu w złym miejscu kodu.

Poszczególne wydarzenia (pełne uzasadnienia decyzji projektowych, które
wymagały własnej interpretacji, są w sekcji "Decyzje projektowe" niżej):

- **Pożar lasu** (tylko 1 gracz) - płonący heks (`HexData.is_on_fire`,
  stan gry jak `fog_state`, nieeksportowane) traci 25% aktualnego poziomu
  zasobu KAŻDĄ rundę (`GameBalance.FOREST_FIRE_DECAY_RATIO`), z 15% szansą
  na rozprzestrzenienie na sąsiedni, niepłonący heks lasu, dopóki się nie
  wypali (< 5% zasobu) albo nie zostanie ugaszony. Gaszenie to jedyna
  akcja INICJOWANA przez gracza - nowy przycisk "🔥 Gaś pożar" w pasku
  bocznym (obok "🔧 Napraw budynek", ten sam wzorzec: działa na
  `selected_hex_id`, widoczny zawsze, wyłączony poza właściwym stanem),
  koszt 50 pieniędzy płacony za samą PRÓBĘ, 40% szansy na sukces. Płonący
  heks jest widoczny na mapie (czerwony naddruk, ten sam mechanizm co
  `FOG_SEEN_OVERLAY`) i w tekście panelu informacji o polu ("🔥 POŻAR!").
- **Szkody górnicze** (tylko 1 gracz) - uszkadza jeden budynek górniczy
  gracza (`hex.building_damaged = true`) - naprawia się istniejącym
  przyciskiem "Napraw budynek", bez nowej mechaniki.
- **Plaga szkodników** (tylko 1 gracz) - żywność gracza nie rośnie przez
  2 rundy, niezależnie od pory roku.
- **Dotacja** (tylko 1 gracz) - losowa kwota 400-800 pieniędzy.
- **Strajk górniczy** (tylko 1 gracz) - kopalnie/gazoporty gracza (budynek
  produkujący GAS/COPPER/COAL/NICKEL/OIL -
  `RandomEventManager.MINING_RESOURCE_TYPES`, w odróżnieniu od rolnictwa i
  drewna) nie produkują nic przez 3 rundy.
- **Rekordowe żniwa stulecia** (tylko 1 gracz) - produkcja żywności x5
  przez 5 rund.
- **Inspekcja środowiskowa** (wszyscy gracze) - sprawdza WSZYSTKICH
  graczy (nie losuje jednego), karze -20 prestiżu/-150 pieniędzy KAŻDEGO,
  kto akurat "nadużywa środowiska" - patrz definicja w "Decyzje
  projektowe".
- **Turystyczny boom** (tylko 1 gracz) - płaska, losowa premia (150-300
  pieniędzy, 10-20 prestiżu) - patrz uzasadnienie w "Decyzje projektowe".
- **Market Crash** (wszyscy gracze) - cena losowego surowca skacze
  ×1.5-2.5 (w górę) albo ×0.4-0.6 (w dół), losowany kierunek -
  `MarketManager.trigger_price_shock()`, dopisuje NOWY punkt do historii
  ceny (widać jak skok na wykresie Rynku), z tym samym ograniczeniem
  [0.2, 5.0]×P_eq co zwykła zmiana ceny.

**Panel powiadomień** (nowość, zastępuje Kartę Miasta - patrz niżej) -
kropka z literką "i" w pasku bocznym (`InfoIconButton`, dawniej 🏛
otwierająca Kartę Miasta) otwiera `NotificationsPanel` (ten sam wzorzec co
Panel Rynku/Karta Miasta - samodzielny `CanvasLayer`), pokazujący
przewijaną listę wpisów (na razie WYŁĄCZNIE wydarzenia losowe, najnowsze
na górze) - ale TYLKO tych, które dotyczą AKTUALNIE AKTYWNEGO gracza
(jego własne wydarzenia + te dla wszystkich, patrz "Powiadomienia per
gracz" w "Decyzje projektowe" niżej). Liczba NIEPRZECZYTANYCH (dla tego
gracza) wpisów pokazuje się jako mały czerwony "badge" w prawym górnym
rogu kropki "i" (`UnreadBadge`, ukryty gdy licznik = 0, ograniczony do
"9+" zamiast rosnąć w nieskończoność) - otwarcie panelu oznacza wszystko
jako przeczytane DLA TEGO GRACZA. Panel otwiera się też SAM (bez
klikania "i"), jeśli po zakończeniu rundy albo zmianie aktywnego gracza
okaże się, że ten gracz ma coś nieprzeczytanego.

**Budynki Karty Miasta kupowane teraz WPROST w pasku bocznym** - skoro
kropka "i" przestała otwierać Kartę Miasta, `CityCardPanel` (osobny modal
z listą budynków + przyciskiem odblokowania) został usunięty
(`scenes/city_card_panel.gd` skasowany) - ta sama lista, którą pasek
boczny już pokazywał jako PODGLĄD tylko do odczytu
(`_build_building_preview_row()` w `game_map_controller.gd`), jest teraz
w pełni interaktywna: koszt + przycisk "Odblokuj" (wyłączony, gdy nie
stać, znika po odblokowaniu) na drugiej linii każdego wiersza, wołający
wprost `GameManager.unlock_city_building()`.

### Drzewko Umiejętności (nowość)

Drugi (obok Karty Miasta) trwały cel na nadwyżki surowców - tym razem z
bezpośrednim wpływem na rozgrywkę zamiast samego prestiżu. Na razie płaskie
(bez prerequisitów/poziomów) - `scripts/skill_tree_data.gd` (`SkillTreeData.get_skills()`)
proponuje 9 upgrade'ów, każdy płatny surowcami, które już są w
grze, i odblokowywany permanentnie za jednym kliknięciem w ekranie "Drzewko
Umiejętności":

| Skill | Efekt | Koszt |
|---|---|---|
| Drugi ludzik | Rekrutuje kolejnego Ludzika w mieście startowym - dwa niezależne ruchy/akcje na rundę | 40 żywności, 40 drewna, 20 węgla |
| Wytrzymałość marszowa | +2 punkty ruchu dla każdego ludzika (obecnego i przyszłego) | 25 żywności, 15 drewna |
| Zrównoważona wycinka | Bez kary można wyciąć las do 45% drzew zamiast do 60% | 30 drewna, 15 węgla |
| Rozpoznanie terenu | +1 promień widzenia dla wszystkich ludzików gracza | 15 niklu, 20 gazu |
| Logistyka terytorialna | -1 MP kosztu aneksji i przejmowania pól (min. 1) | 20 miedzi, 5 ropy |
| Infrastruktura drogowa | Pole miasta kosztuje 0 MP ruchu zamiast 1 | 25 węgla, 15 miedzi |
| Umocnienia (nowość) | Przejęcie TWOJEGO terenu kosztuje napastnika +50% prestiżu | 30 węgla, 20 miedzi |
| Rozwój gospodarczy (nowość) | +20% dochodu ze WSZYSTKICH budynków (żywność i wydobycie razem) | 25 gazu, 10 niklu |
| Zarządzanie kryzysowe (nowość) | Plaga szkodników i Strajk górniczy trwają o 1 rundę krócej (min. 1) | 30 żywności, 20 węgla |

Ekran wygląda jak **radialny graf** (nie zwykła lista) — centralny węzeł
"START" i węzły umiejętności rozstawione promieniście wokół niego, połączone
liniami (`scenes/skill_graph_view.gd`, rysowane `_draw()`, ten sam wzorzec co
siatka heksów w `hex_map_view.gd`). Skille są na razie logicznie płaskie
(żaden nie wymaga odblokowania innego najpierw), ale układ graficzny jest
gotowy pod prawdziwe zależności w przyszłości - wystarczyłoby dodać do
`SkillData` listę wymaganych `skill_id` i sprawdzać ją przy odblokowaniu, bez
zmiany samego rysowania. Węzły są pozycjonowane RĘCZNIE
(`Control.position`, nie w kontenerze) na promieniu wyliczonym w
`SkillTreePanel._refresh()` tak, żeby zawsze mieściły się w obszarze grafu i
się nie nakładały (`RADIUS_SAFETY_MARGIN`). Ekran otwiera się jako
**osobny `CanvasLayer` na jednej z najwyższych warstw** (`layer = 100` -
wyżej niż Karta Miasta i cała reszta UI), **przykrywa większość ekranu**
(`Panel` z zakotwiczeniem na pełny prostokąt viewportu, 40px marginesu z
każdej strony - responsywne, nie sztywny rozmiar w pikselach, więc działa
poprawnie niezależnie od rozmiaru okna, patrz "UI skaluje się z oknem" niżej)
i **ma w pełni nieprzezroczyste tło** (tak jak reszta paneli - alpha=1 w
`theme/ui_theme.tres`).

**Węzły to na razie kropki** (nowość) - `scenes/skill_node_dot.gd`
(`SkillNodeDot`) rysuje domyślnie kolorowe kółko (kolor zależny od stanu:
zablokowany / stać cię na niego / odblokowany), ale ma gotowy slot
`sprite_texture` (ten sam wzorzec co `Unit.sprite_texture`) - podmiana na
obrazki w przyszłości to tylko przypisanie tekstur, bez zmiany reszty logiki.

**Szczegóły w jednym współdzielonym okienku** (nowość, zamiast rozwijanej
karty) - nazwa, opis, koszt i przycisk odblokowania pokazują się w
`SkillPopup`, pozycjonowanym obok aktualnego węzła (`_position_popup_near()`).
`SkillPopup` jest DZIECKIEM `GraphContent` (tak jak same węzły), nie osobnym
sąsiadem w `GraphArea` - dzięki temu automatycznie dziedziczy pan/zoom
całego grafu (`position`/`scale` sterowane przez `skill_graph_view.gd`)
dokładnie tak samo jak węzeł, którego dotyczy: **pozycja i skala okienka
względem drzewka nigdy się nie zmieniają** przy przesuwaniu/przybliżaniu
widoku (update - wcześniej okienko było osobnym sąsiadem `GraphContent` w
`GraphArea`, więc podczas pan/zoom "odklejało się" od swojego węzła, bo jego
pozycja była liczona tylko raz, w momencie pokazania). `_refresh()` (które
niszczy i buduje węzły od zera przy każdym odświeżeniu) świadomie POMIJA
`skill_popup` przy czyszczeniu starych dzieci `GraphContent` i za każdym
razem przenosi je na koniec listy dzieci (`move_child(skill_popup, -1)`),
żeby zawsze rysowało się NAD nowo dodanymi węzłami, a nie pod nimi. Dwa
niezależne wyzwalacze:
- **Najechanie myszką** na węzeł pokazuje okienko TYMCZASOWO - znika, gdy
  mysz zjedzie i z węzła, i z samego okienka, dopiero po
  `HOVER_HIDE_DELAY_SEC` (0.35s, PRAWDZIWY timer - update, wcześniej jedna
  klatka - `_schedule_hide_check()`) - żeby przejście myszką z węzła NA
  okienko (np. żeby kliknąć "Odblokuj") zdążyło faktycznie dojść do okienka,
  zanim ono zniknie, nawet jeśli po drodze jest chwila, gdy mysz nie jest
  nad żadnym z nich (jedna klatka wystarczała tylko na zbieg dwóch zdarzeń w
  tym samym momencie, nie na ruch myszką trwający dłużej).
- **Kliknięcie** węzła PRZYPINA okienko (`_pinned = true`) - zostaje
  widoczne niezależnie od dalszego hovera, dopóki gracz nie kliknie w INNY
  węzeł (który przejmuje przypięcie) - kliknięcie poza jakimkolwiek węzłem
  nic nie zmienia. Tylko kliknięcie węzła, którego okienko jest AKTUALNIE
  PRZYPIĘTE (drugi klik z rzędu na ten sam węzeł), działa jak przełącznik i
  je zamyka - pierwszy klik na węzeł, którego okienko jest na razie
  pokazane TYLKO z hovera (jeszcze nieprzypięte), tylko je przypina, zamiast
  zamykać (update - wcześniej warunek zamykania sprawdzał tylko
  `_shown_skill == skill`, prawdziwe niezależnie od `_pinned`, więc pierwszy
  klik na węzeł, którego okienko właśnie pokazał hover, zamykał je od razu).

**Nawigacja myszką po grafie** (nowość) - dokładnie jak po mapie: prawy
przycisk + przeciąganie przesuwa widok, scroll przybliża/oddala
(`scenes/skill_graph_view.gd`, `MIN_ZOOM`/`MAX_ZOOM`/`ZOOM_STEP`). Węzły
żyją w osobnym kontenerze `GraphContent`, którego `position`/`scale` steruje
ten sam skrypt - pan/zoom przesuwa i skaluje linie oraz węzły naraz, zawsze
spójnie. Nawigacja jest obsłużona przez `_gui_input()` (standardowy sposób,
w jaki Controle w Godocie łapią mysz), więc **mapa pod spodem NIE reaguje**,
dopóki ekran jest otwarty - zdarzenie zostaje pochłonięte tutaj, zanim
dotrze do kamery mapy (`camera_controller.gd`) czy klikania heksów
(`hex_map_view.gd`), które obie nasłuchują NIŻEJ (`_unhandled_input`). Żeby
domknąć też margines dookoła `Panel` (40px, poza samym grafem), doszedł
`InputBlocker` - niewidoczny, pełnoekranowy `Control` w tej samej warstwie
CanvasLayer, który pochłania wszystko, czego nie złapał już sam `Panel`.

Mechanizm płatności jest identyczny jak w Karcie Miasta
(`PlayerData.can_afford`/`pay_costs`, `GameManager.unlock_skill()` -
scentralizowana funkcja, ten sam wzorzec co `unlock_city_building()`).
Efekty dzielą się na dwie kategorie:

- **Czysto danowe** (promień widzenia, próg bezpiecznej wycinki, koszt
  aneksacji, MP PRZYSZŁYCH ludzików) - `GameManager.unlock_skill()` aplikuje
  je od razu jako akumulatory na `PlayerData` (`vision_radius_bonus`,
  `forest_safe_threshold_bonus`, `annex_cost_reduction`,
  `movement_points_bonus`), odczytywane wprost tam, gdzie wcześniej
  odczytywano odpowiednią stałą z `GameBalance` (`_reveal_around()`,
  `harvest_forest()`, `_effective_annex_cost_for()` w `game_map_controller.gd`).
- **Wymagające dostępu do węzłów sceny** (nowy Ludzik, retroaktywny bonus MP
  na już istniejących ludzikach) - `GameManager` celowo ich nie dotyka (tak
  jak przy MP przy aneksacji - patrz "Decyzje projektowe" niżej);
  `SkillTreePanel.skill_unlocked` (sygnał) doprasza o to
  `game_map_controller._on_skill_unlocked()`. "Drugi ludzik" to pierwsze
  miejsce w grze, które faktycznie korzysta z architektury
  `player_units: player_id -> Array[Unit]`, przygotowanej pod ten
  upgrade od samego początku (patrz komentarz na górze `game_map_controller.gd`).

### Wygląd UI - restylizacja wg makiety

> **Częściowo nieaktualne**: układ i paleta zostały, ale wygląd (tekstury,
> ikony, czcionki, kafelki) opisuje nowszy wpis "Nowa oprawa graficzna" w
> "Decyzjach projektowych".

Cały ekran rozgrywki (`scenes/main.tscn`, węzeł `UI`) został przebudowany
wg dostarczonej makiety `UI_Gry_Makieta_11.html` (drugie, **kompletne
przepisanie** poprzedniej wersji restylizacji - dokument sam to zaznacza:
"Traktuj ten dokument jako jedyne aktualne źródło prawdy, nie jako diff
względem czegokolwiek wcześniejszego" - patrz też wpis w "Decyzje
projektowe" niżej) - nowa paleta "drewno/BTD6" (ciemne drewniane panele,
tan/kremowe teksty, złoto/zieleń/czerwień jako akcenty), jedna rodzina
czcionek (Nunito - patrz niżej), heksagony z ZAOKRĄGLONYMI rogami zamiast
ostrych, i inny układ ekranu. Kluczowe pliki:

- `theme/palette.gd` - `class_name Palette`, jedno miejsce z nazwanymi
  stałymi kolorów (np. `Palette.WOOD_PANEL`, `Palette.GOLD`, `Palette.TAN`)
  odpowiadającymi zmiennym CSS `:root` z makiety. Kod GDScript (np.
  `hex_map_view.gd`, `game_map_controller.gd`) odwołuje się do tych stałych
  wprost. Zasoby `.tscn`/`.tres` (Godot nie potrafi tam odwoływać się do
  stałych GDScript) mają te same wartości RGB wpisane ręcznie jako literały
  `Color(...)` - `Palette` jest wtedy źródłem prawdy/dokumentacją tych
  literałów, nie bezpośrednio "używane" przez silnik w tamtych miejscach.
- `theme/ui_theme.tres` - zasób `Theme` z paletą drewna - domyślne style
  `PanelContainer`/`Button`/`Label`/`CheckBox`/`OptionButton`/`VScrollBar`.
  Podpięty do głównych paneli w `main.tscn`, więc `CityCardPanel`/
  `SkillTreePanel` (te dwa ekrany NIE zostały w żadnym z dwóch przejść
  restylizacji przebudowane szczegółowo - patrz niżej) i tak automatycznie
  dostają nową paletę/czcionkę za darmo, przez współdzielony motyw.
- `assets/fonts/` - JEDNA rodzina czcionek dla całego UI: zmienny font
  (variable font) Nunito, pobrany z oficjalnego mirrora Google Fonts na
  GitHubie (fonts.google.com jest zablokowane polityką sieciową środowiska
  deweloperskiego - ten sam mirror i to samo ograniczenie, tylko wariant
  zmienny, bez osobnych plików per grubość, co poprzednio przy IBM Plex
  Sans). Konkretne grubości (600/700) wybierane są przez zasoby
  `FontVariation` (`variation_opentype = {"wght": 600.0}` itp.). Poprzednia
  rodzina (IBM Plex Sans) skasowana z `assets/fonts/` razem z licencją OFL.
- `ui/hex_shape.gd` - `class_name HexShape extends Control`, rysuje
  heksagon "flat-top" (te same proporcje co siatka mapy) na dowolnym
  rozmiarze `Control`, z ZAOKRĄGLONYMI rogami - używane wszędzie tam, gdzie
  w makiecie jest `clip-path` w kształcie heksagonu z zaokrąglonymi
  wierzchołkami (odznaka numeru rundy, kropki punktów ruchu na Karcie
  ludzika, ikonki linków, uchwyty suwaków). Zaokrąglenie to `HexShape.
  round_corners()` - każdy ostry wierzchołek zamieniony na kwadratową
  krzywą Béziera (NIE łuk okręgu), z punktem kontrolnym w oryginalnym ostrym
  wierzchołku i stałym "podcięciem" wzdłuż obu sąsiednich krawędzi równym
  `promień × 0,24` (`HexShape.CORNER_TRIM_RATIO`). Ten współczynnik
  wyprowadzony ręcznie ze ścieżki SVG podanej w specyfikacji (`M 19.00
  10.39 Q 25.00 0.00 37.00 0.00 ...`) i zweryfikowany liczbowo: dla
  heksagonu o promieniu opisanym 50 (czyli tej samej skali co ścieżka
  wzorcowa), podcięcie 12 jednostek wzdłuż krawędzi od wierzchołka (75, 0)
  w stronę (25, 0) daje dokładnie (63, 0) = 75−12 ✓, a w stronę
  (100, 43,3) daje dokładnie (81, 10,39) = (75+12·0,5, 0+12·0,866) ✓ - oba
  zgodne co do dwóch miejsc po przecinku z liczbami z podanej ścieżki. Ta
  sama funkcja (`HexShape.round_corners()`) jest współdzielona przez ikonki
  UI I przez faktyczne heksy mapy (`hex_map_view.gd._draw_hex()`, przez
  `HexGridUtils.hex_corners()`), więc oba miejsca mają identyczną
  matematykę zaokrąglenia bez duplikacji kodu. `HexShape.make_texture()`
  rasteryzuje ten sam (zaokrąglony) heksagon do `ImageTexture` (prosty
  algorytm scanline, bez zewnętrznych zależności, tylko wypełnienie - bez
  obwódki/konturu) - potrzebne tam, gdzie Godot wymaga faktycznej tekstury,
  nie węzła `Control` (ikony `CheckBox`/uchwyty `HSlider`).
- `ui/unit_card.gd` - `class_name UnitCard`, pływająca, przeciągalna
  "Karta ludzika" nad mapą. Ten skrypt odpowiada WYŁĄCZNIE za pozycję
  (domyślnie lewy-dolny róg, jak w makiecie), przeciąganie za nagłówek, i
  generowanie małych złotych ikon heksagonu (przez `HexShape`) - to, KTÓRE
  pola/przyciski pokazują jaki tekst, nadal w całości decyduje
  `game_map_controller.gd._refresh_route_panel()`. Karta resetuje pozycję
  do domyślnej WYŁĄCZNIE przy przejściu z ukrytej na widoczną (świeże
  zaznaczenie jednostki) - przeciągnięcie w trakcie trwania tego samego
  zaznaczenia nigdy się nie cofa. Przycisk X w rogu karty teraz ZAMYKA
  całą kartę (odznacza jednostkę), a nie anuluje trasę - patrz "Decyzje
  projektowe" niżej po pełne wyjaśnienie tej zmiany zachowania i
  zachowanego wyjątku (`cancel_route_link`).

Zarówno Karta ludzika (`ui/unit_card.gd`), jak i panel Rynku
(`scenes/market_panel.gd`) mają przycisk zamknięcia pozycjonowany
BEZWZGLĘDNIE we własnym rogu panelu, niezależnie od reszty treści (makieta:
`.cancel-x { position: absolute; top: 8px; right: 8px }`) - a Godot'owy
`PanelContainer` (jak każdy `Container`) WYMUSZA na wszystkich swoich
bezpośrednich dzieciach wypełnienie dokładnie tego samego prostokąta treści
(`fit_child_in_rect()` przy `NOTIFICATION_SORT_CHILDREN`), więc nie może
mieć jednocześnie głównego dziecka z treścią (np. `VBox`) ORAZ tak
swobodnie pozycjonowanego dziecka - drugie dziecko dostałoby nadpisane
własne zakotwiczenie. Oba panele rozwiązują to inaczej, zależnie od tego,
GDZIE w drzewie sceny żyją:
- Panel Rynku jest samodzielnym `CanvasLayer`, tak jak `CityCardPanel`/
  `SkillTreePanel` (osobna warstwa rysowania, dziecko sceny wprost pod
  korzeniem, żeby rysować się NAD mapą i głównym UI niezależnie od
  kolejności w drzewie) - a `CanvasLayer`, w przeciwieństwie do
  `Container`, NIGDY nie wymusza układu swoich dzieci. Dzięki temu
  `Background` (PanelContainer z treścią) i `CloseButton` mogą być
  zwykłym, niezależnym rodzeństwem pod tym samym `CanvasLayer` bez
  żadnego obejścia.
- Karta ludzika NIE jest osobnym `CanvasLayer` - żyje WEWNĄTRZ zwykłego
  drzewa Control głównego UI (`UI/Root/...`), więc gdyby jej korzeniem był
  `PanelContainer`, problem by wystąpił naprawdę. Dlatego jej korzeń to
  zwykły `Control` (nie wymusza układu dzieci) z dzieckiem `Background`
  typu `PanelContainer` (zakotwiczony na cały prostokąt, 0,0,1,1), a
  przycisk zamknięcia jest NIEZALEŻNYM rodzeństwem `Background`,
  pozycjonowanym przez własne zakotwiczenie - działa, bo zwykły `Control`
  respektuje zakotwiczenie KAŻDEGO dziecka z osobna. Skutek uboczny:
  zwykły `Control`, w przeciwieństwie do `Container`, NIE dopasowuje się
  automatycznie do rozmiaru minimalnego swoich dzieci, więc
  `unit_card.gd._reset_position()` musi jawnie odczytać
  `background.get_combined_minimum_size()` i ustawić `self.size` na tę
  wartość (co propaguje się dalej do `Background` przez jego
  zakotwiczenie na pełny prostokąt).

Układ ekranu (`UI/Root`): górny pasek (`TopBar` - odznaka rundy, kropki
surowców, prestiż - BEZ punktów ruchu, te mieszkają wyłącznie na Karcie
ludzika, zgodnie z opisem w samej makiecie), cienki pasek komunikatów
(`InfoBar` - zastępuje dawny wolnostojący `InfoLabel`), prawy panel boczny
(`Sidebar` - zastępuje dawny `ActionPanel`: blok miasta + okrągły przycisk
Drzewka Umiejętności, podgląd budynków Karty Miasta ze scrollem
(kliknięcie "Pełna karta →" otwiera pełny, interaktywny modal
`CityCardPanel` - podgląd w pasku bocznym jest tylko do odczytu), przycisk
naprawy, suwak zbiórki drewna, dół z wyborem gracza i "Zakończ rundę"), oraz
dwie pływające "karty" w stylu drewnianych paneli nad samą mapą: Karta
ludzika (opis wyżej) i mały panel informacji o zaznaczonym polu
(`HexInfoPanel` -
którego W OGÓLE nie było w makiecie; dodany, żeby nie stracić informacji,
którą pokazywał stary `ActionPanel`/`HexInfoLabel`).

Kolor tła samej mapy (za/między heksami) ustawiony przez
`rendering/environment/defaults/default_clear_color` w `project.godot`
(wcześniej nieustawiony - domyślny czarny silnika Godota) - to jedyny
"pod spód" mapy element makiety, który udało się przenieść bez tekstury
(diagonalny wzór z `.map::before` w HTML-u pominięty - czysto kosmetyczny
detal, niewart ryzyka bez możliwości podglądu na żywo w edytorze).

### UI skaluje się z oknem

`project.godot` -> `[display]`: `window/stretch/mode = "canvas_items"`,
`window/stretch/aspect = "expand"`, bazowa rozdzielczość 1600×900,
`window/size/min_width`/`min_height` = 1200×720 (zapobiega
skurczeniu okna do rozmiaru, przy którym pasek boczny/karty by się nie
mieściły) - zmiana rozmiaru okna skaluje całą scenę (mapę i UI)
proporcjonalnie, zamiast przycinać ją czarnymi pasami albo zostawiać UI w
stałym rozmiarze pikselowym w rogu ekranu. Panele, które muszą reagować na
kształt okna, a nie tylko jego rozmiar (np. "przykryj większość ekranu" -
Drzewko Umiejętności), dodatkowo używają zakotwiczenia na pełny prostokąt
(`anchor_right = 1.0`, `anchor_bottom = 1.0`, ujemne marginesy) zamiast
sztywnych pikseli - patrz sekcja "Drzewko Umiejętności" wyżej. Karta
ludzika jest wyjątkiem - jest `top_level = true` (żeby przeciąganie
działało niezależnie od układu kontenerów rodzica) i sama przelicza swoją
domyślną pozycję względem `get_viewport_rect().size` przy każdym nowym
pokazaniu, więc też poprawnie reaguje na inny rozmiar okna.

## Orientacja siatki: flat-top, offset "even-q"

Heksy mają płaski bok na górze/dole (nie ostry wierzchołek). Kolumny parzyste
(A, C, E, G, I...) są przesunięte w dół o pół heksa względem nieparzystych —
efekt: przy tym samym numerze wiersza, kolejna litera kolumny renderuje się
**wyżej** (np. H18 leży nad G18). Matematyka w `hex_grid_utils.gd` jest
zweryfikowana (round-trip piksel↔heks i odległości sąsiadów) skryptem
pomocniczym w Pythonie, bez uruchamiania samego Godota.

### Korekta proporcji ("efekt zakrzywienia")

Siatka nie jest już idealnie regularnym polem heksów — jest lekko
rozciągnięta (`GEO_SCALE_X` ≈ 1,123 poziomo, `GEO_SCALE_Y` ≈ 0,891 pionowo w
`hex_grid_utils.gd`), żeby jej proporcje odpowiadały prawdziwej mapie Polski
w Google Earth. Dwa efekty złożone w jedną poprawkę:

1. **Krzywizna Ziemi** — na szerokości geograficznej Polski (~52°N) stopień
   długości geograficznej to fizycznie mniej kilometrów niż stopień
   szerokości (`cos(52°) ≈ 0,61`) - standardowa projekcja
   równoodległościowa (sekcja 10 GDD).
2. **Niedokładność ręcznie rozstawionej siatki KML** — kolumny/wiersze
   litera-cyfra były rozmieszczane "na oko" w Google Earth, więc nawet po
   korekcie z punktu 1 nie odpowiadają 1:1 rzeczywistym odległościom.

Współczynniki wyliczone jednorazowo metodą najmniejszych kwadratów
(dopasowanie pozycji siatki do rzeczywistych `lat`/`lon` wszystkich 496
heksów ówczesnej mapy) — dopasowanie wyszło praktycznie czystym skalowaniem osi (bez
znaczącego ścinania/obrotu, średni błąd ~0,9% przekątnej mapy), więc
wystarczyła prosta anizotropowa zmiana skali X/Y zamiast pełnej macierzy
afinicznej. Transformacja jest stosowana identycznie do środków heksów
(`axial_to_pixel`) i ich wierzchołków (`hex_corners`), więc heksy nadal
idealnie do siebie przylegają (żadnych szczelin/nakładania) - tylko
"rozciągnięte" zamiast regularne. Odwrotność (`_pixel_to_axial_raw`, klikanie
w mapę) uwzględnia tę samą korektę, więc wykrywanie heksa pod kursorem
pozostaje dokładne (zweryfikowane round-trip na wszystkich 496 heksach).

## Mapa Polski (484 heksy, prawdziwa geografia)

`data/map_data.json` powstaje w `tools/generate_map.py`: granice z Natural
Earth, obiekty z listy `OBJECTS` (nazwa, współrzędne, rodzaj, surowiec), a
krainy, jeziora i rzeki z map regionów fizycznogeograficznych.
351 pól rolnych, 88 leśnych, 11 górskich, 24 chronione, 6 miast, 3 jeziora i
jedno pole morskie. Każdy obiekt - 6 miast, wszystkie 23 parki narodowe,
kopalnie, elektrownie, huty, porty, zabytki - ma dokładnie jedno własne pole.
Środek tego pola leży średnio 10 km od prawdziwego miejsca, a najdalej 20 km
(heks ma ok. 28 km). Wyjątkiem jest platforma Baltic Beta: naprawdę stoi 70 km od
brzegu, a w grze tuż przy nim, żeby dało się do niej dopłynąć.

Źródła:

- krainy, jeziora i rzeki: "Geograficzne regiony Polski", zpe.gov.pl,
  Wydawnictwo Edukacyjne Wiking, licencja CC BY-SA 3.0
  (https://zpe.gov.pl/a/geograficzne-regiony-polski/DNzkO3hMa); pliki
  `tools/geography/*` i `assets/map/lakes.png` są ich opracowaniem i mają tę samą
  licencję,
- parki narodowe: https://ppn.gov.pl/lista-parkow-narodowych,
- granice państw: Natural Earth (domena publiczna).

## Decyzje projektowe podjęte przy domykaniu Faz 6-9

- **Strona z grą i serwer gry na jednym komputerze** (na życzenie: "Chcę aby gra
  online działała na osobnym serwerze na którym postawię stronę internetową z grą").
  - Strona i gra mają **jeden adres**: Caddy (`../serwer/Caddyfile`) wysyła pliki
    strony, a połączenia WebSocket przekazuje do programu gry. Nie trzeba otwierać
    dodatkowego portu, a certyfikat HTTPS obejmuje jedno i drugie.
  - Strona sama wie, gdzie jest serwer: eksport "Strona serwera" ma cechę
    `strona_serwera`, a adres bierze z przeglądarki (`OnlineManager.site_address()`).
    Domeny nie ma więc w plikach gry i można ją zmienić bez budowania od nowa.
    Zwykły eksport "Web" (np. na itch.io) dalej pyta o adres.
  - `../Dockerfile` pobiera tylko szablon przeglądarkowy (8 MB) z paczki 0,9 GB
    (`../serwer/szablon_web.py`), a pliki strony kompresuje z góry.
  - `--new-host` zapisuje się od razu. Wcześniej, gdy nikt nie wszedł przed kolejnym
    restartem, stary host wracał.

- **Odkrycie całej mapy rozwiewa mgłę** (na życzenie: "zrób że jak się odkrywa całą
  mapę to cały fog znika"). Gdy gracz odkryje ostatnie pole (nie musi go zajmować),
  chmury w 3 sekundy rozwiewają się wszędzie, także nad resztą sąsiadów
  (`FogOfWarView`, `lifted` w `ui/fog_of_war.gdshader`). Liczy się każdy gracz osobno,
  a stan wynika z jego mgły, więc nie ma go w zapisie gry.
  - Widać wtedy brzegi planszy, więc dostała ramkę jak na starych mapach i dalsze
    kraje ze stolicami, a pod nią jest drewniany stół (`HexMapView._add_table()`).

- **Kraje sąsiednie wyłaniają się spod chmur** (na życzenie: "możesz zrobić że jak
  się dojdzie do krawędzi mapy to odkrywa się część chmur nad terenami krajów
  graniczących z tym polem (im więcej pól w tej okolichy wym wiecej mapy z tamtego
  terenu się odkrywa", potem: "bardziej płynne (nie po hexach) tylko bardziej w
  kształcie jakiejś prostej krzywej").
  - **Reguła** (`scenes/fog_of_war_view.gd`): odkryte pole przy granicy rozsuwa
    chmury za nią miękkim kołem. Każde odkryte pole w promieniu 3 od niego je
    powiększa: 5 pól to około 3 pola w głąb kraju, 12 pól - 5, cała okolica -
    prawie 7. Początkowo liczyły się tylko pola zajęte, więc na obejrzanej, ale
    cudzej granicy zostawał wąski pasek ("z lewej odkrywa się więcej mapy krajów
    niż z prawej strony"). Koła sąsiednich pól zlewają się w jeden łuk i rosną płynnie. Na
    odsłonięte tereny nie da się wejść i nic nie dają.
  - Koła są wysunięte za granicę, bo wyśrodkowane na polu zawijały się rogami
    wokół nieodkrytej części Polski. Nieodkryte pola mapy zostają zakryte.
  - **Kamera** (`scenes/camera_controller.gd`) przesuwa się równie daleko w obie
    strony, licząc od środka WIDOCZNEJ mapy. Wcześniej z prawej część odsłoniętego
    terenu zostawała za panelem bocznym.
  - **Nic nowego w zapisie ani w sieci**: zasięg wynika ze zwykłej mgły gracza.
    Każdy widzi swój, stare zapisy działają, a utrata pól niczego nie zakrywa.
  - **Plansza** (`tools/art/make_backdrop.py`) jest ostrzejsza i ma co pokazać:
    miasta, rzeki, góry i lasy sąsiadów, a nazwy krajów biegną blisko granicy.
    Odra, Bug, Narew, Nysa i Łyna płyną dalej za granicą. Światło słońca jest nad
    nią słabsze, bo na jasnym papierze raziło.

- **Przegląd błędów i szlif** (na życzenie: "Polish and bugfix"). Przeczytane
  reguły gry, główny kontroler i okna, losowe klikanie po całej grze oraz
  oględziny wszystkich ekranów, także w najmniejszym oknie (1200x720).
  - **Zasady.** "Zrównoważona wycinka" PODNOSIŁA próg, od którego liczy się kara,
    więc szkodziła temu, kto ją kupił. Teraz obniża go z 60% do 45%
    (`PlayerData.get_forest_safe_threshold()`). Ludzik czekający obok zajętego
    pola stoi w miejscu, zamiast co rundę krążyć wokół niego, a drogę do
    zajętego pola wybiera według kosztu, nie liczby kroków. Nowy ludzik nie
    pojawia się na polu, na którym stoi cudzy.
  - **Kilka ludzików na jednym polu** widać obok siebie, kolejne kliknięcia
    wybierają je po kolei, a aneksję wykonuje ten, któremu zostały punkty ruchu.
  - **Zapis.** Gra zapisuje się też przy zamknięciu okna krzyżykiem i tuż przed
    ruchami komputerów, więc wyjście w tym momencie nie cofa całej rundy.
  - **Powiadomienia.** Pożar niczyjego lasu nie jest już ogłaszany wszystkim
    (właściciel -1 to dla dziennika "wszyscy gracze"), a o ogniu, który
    przeskoczył na cudze pole, dowiaduje się jego właściciel. O wygaśnięciu paktu
    dowiadują się obie strony. Wydarzenia mówią wprost do gracza ("Dostajesz...")
    z poprawną odmianą liczb.
  - **Rynek.** Gwałtowny skok ceny jest częścią ruchu ceny w danej rundzie, a nie
    dodatkowym punktem - wykres przesuwał przez to numery wszystkich
    wcześniejszych rund. Widać limit na rundę i powód, dla którego przycisk nie
    działa. "Kup" jest zielone, jak wszędzie indziej.
  - **Ekran.** Esc zamyka okno, potem odznacza ludzika, a na końcu otwiera
    ustawienia; w menu to "Wstecz". W poczekalni online celowo nie działa, bo
    zakończyłby grę wszystkim. Zapasy zaokrąglają się w dół (29,6 pokazane jako 30
    przy cenie 30 wyglądało na zepsuty przycisk). Przycisk naprawy widać tylko tam,
    gdzie jest co naprawić, a samouczek pokazuje wtedy pole do kliknięcia. Odmowy
    podają powód po polsku zamiast kodów z reguł gry.
  - **Rzeki** (`tools/rivers.py`, `HexMapView._draw_river_ribbon()`) zaczynają się
    cienkim strumieniem i kończą dokładnie w rzece, do której wpadają (Narew nie
    dochodziła do Wisły). Ze szerszych miejsc zniknęły jeziorka wystające spod koryta.

- **Woda należy do terenu, a nie do ekranu** (na życzenie: "Ta losowa woda wygląda
  jakby była na ekranie a nie na terenie").
  - **Deszcz** (`scenes/rain_view.gd`) jest teraz częścią mapy: leży pod napisami,
    granicami i mgłą. Krople są mniejsze od drzew, a po upadku zostawiają wyraźne
    kółka na ziemi, które drzewa i domy zasłaniają. Pod ulewą widać cień chmury.
    Wcześniej były to długie kreski rysowane nad wszystkim.
  - **Małe jeziora** (`ui/terrain.gdshader`) mają zamiast rozmytej plaży wąski,
    trawiasty brzeg, a skarpa od strony słońca rzuca cień na wodę, więc lustro
    wody leży niżej niż pole. Morze i duże jeziora zachowały piasek.

- **Gospodarstwa buduje się od zera, a kopalnie i inne obiekty naprawia** (na
  życzenie: "aby budynki z mapy (kopalnie itp) były zniszczone i je trzeba było
  naprawić a rolnicze budynki budowało się od zera, wtedy też one nie pokazują się
  na mapie zniszczone przed zbudowaniem").
  - **Puste pole uprawne jest naprawdę puste**: bez ruiny, z opisem "Można tu
    zbudować gospodarstwo". Przycisk w pasku bocznym zmienia się wtedy na "Zbuduj
    gospodarstwo", a znacznik na mapie to młotek zamiast klucza.
  - **Zasady i ceny są te same co przy naprawie** (30 pieniędzy i 5 drewna, żywność
    od następnej rundy), więc rozgrywka i komputer liczą się bez zmian.
  - **Bez nowego pola w zapisie**: zdarzenia losowe psują tylko kopalnie, więc
    niedziałające gospodarstwo zawsze znaczy "jeszcze nie zbudowane"
    (`HexData.is_unbuilt()`). Starsze zapisy działają, a ruiny gospodarstw po prostu
    z nich znikają. Obrazki tych ruin usunięto z atlasu.
  - Samouczek ma osobny krok o budowie i osobny o naprawie.

- **Miasto może nie brać udziału w grze** (na życzenie: "aby nie wybierać między
  tylko komputerem a graczem lecz aby domyślnie była opcja braku miasta a aby był
  komputer trzeba zaznaczyć pudełeczko").
  - **Trzy stany karty miasta** (`ui/city_card.gd`): domyślnie nikt, klik w kartę =
    człowiek, pudełeczko = komputer. Tak samo na ekranie "Kto gra?" i w poczekalni
    online, gdzie pudełeczka widzi tylko host.
  - **Pole miasta spoza gry jest niczyje** i można je zaanektować jak każde inne.
    Nie jest stolicą, więc nie chroni go zakaz przejęcia.
  - **Online można dojść później** do miasta spoza gry (`add_city()`): gracz
    zaczyna wtedy od zera. Gdy pole tego miasta ktoś już zajął, karta jest
    zablokowana z podpisem "Zdobyte".
  - **Miasto, które już grało, nie znika.** Po wyjściu człowieka i przy wznawianiu
    zapisu online prowadzi je komputer, a pudełeczka nie da się odznaczyć.
    Wyjątkiem jest osobny serwer: tam miasto nieobecnego nadal czeka na niego.

- **Naprawa kosztuje, czat w grze online i więcej klimatu** (na życzenie: "2. 8. 10."
  - numery z listy propozycji: koszty napraw, czat albo szybkie emotki, więcej
  klimatu).
  - **Koszt naprawy zależy od surowca** (`GameBalance.REPAIR_COST`): od 30 pieniędzy
    i 5 drewna (gospodarstwo, zakład bez surowca) do 300 i 20 (ropa). Każdy zaczyna
    z 20 drewna, więc stać go na kilka gospodarstw, a kopalnię musi sobie zaplanować.
    Koszt widać nad przyciskiem, a klucz na mapie jest złoty, gdy Cię stać, i szary,
    gdy nie. Komputer naprawia najpierw to, co najszybciej się zwróci.
  - **Budynki, które nic nie dają** (elektrownie, fabryki, kopalnie soli), mają to
    teraz napisane w panelu, żeby nikt nie zapłacił za nie przez pomyłkę.
  - **Czat przechodzi przez hosta** (`OnlineManager.say()`): to on podpisuje
    wiadomości nickiem i miastem, więc nie da się pisać za kogoś. Skraca je do 160
    znaków, usuwa znaki sterujące i przepuszcza najwyżej 5 naraz, a potem jedną na
    1,5 sekundy. Historię (60 ostatnich) dostaje każdy, kto dołączy, a osobny serwer
    zapisuje ją razem z grą.
  - **Kamera nie rusza się podczas pisania**, a po kliknięciu mapy znów działa WASD.
    Przy okazji zniknął stary błąd: WASD nie działało po kliknięciu dowolnego
    przycisku.
  - **Morze przy odkrytym wybrzeżu wychodzi spod mgły**, bo bez tego statków nie
    byłoby gdzie zobaczyć. Pływają wzdłuż brzegu kontenerowce, kutry i żaglówki,
    a po jednej żaglówce jest na dużych jeziorach (zimą żaglówek nie ma). Plansza
    ma teraz wodę tuż za brzegiem z heksów, a nie skrawki lądu spoza siatki.
  - **Ptaki**: mewy nad morzem, latem i wiosną kilka krążących bocianów, a co
    kilkanaście sekund jedno stado - klucz gęsi wiosną (na północ) i jesienią (na
    południe), zimą gawrony. Lecą pod mgłą, więc nad nieodkrytym terenem ich nie ma.
  - **Zimą w oknach pali się światło** - w miastach, miasteczkach, gospodarstwach i
    działających zakładach. W ruinach jest ciemno.
  - **Wiosną wędrują przelotne deszcze**: kilka niewielkich chmur, pada tylko pod
    nimi. Krople spadają w konkretne miejsca mapy, więc przesuwanie kamery ich nie
    ciągnie za sobą.

- **Promienie słońca** (na życzenie: "dodać efekty tak jakby było światło
  słoneczne? takie promienie", potem "owiele lżejsze i aby nie były wszędzie" oraz
  "nie trzeba aby były widoczne, chodzi aby nadawały lekki klimat"). Ledwo
  zauważalne, ciepłe smugi światła w kilku miejscach mapy.
  - **Tylko w prześwitach chmur**: ten sam szum, który rysuje cienie chmur, mówi,
    gdzie jest najjaśniej, i tylko tam świecą promienie. Wędrują więc razem z
    cieniami, a większość mapy jest od nich wolna.
  - **Jedna warstwa na cienie chmur i promienie** (`ui/sunlight.gdshader`, dawniej
    `cloud_shadows.gdshader`): alfa przyciemnia, kolor dodaje światło
    (`blend_premul_alpha`). Leży pod mgłą wojny, podpisami i pionkami.
  - **Kierunek z północnego zachodu**, bo tak padają cienie zapieczone w modelach.
    Słońce "wisi" daleko za rogiem planszy (`SUN_DISTANCE`), stąd lekki wachlarz.
    Promienie są przypięte do mapy, a nie do kamery, tak jak liście i wiatr.
  - **Barwa i siła zależą od pory roku** (`HexMapView.SUNLIGHT`, ostatnia liczba to
    siła - tam najłatwiej zmienić, jak bardzo je widać).

- **Mapa z prawdziwymi krainami i najważniejszymi kopalniami** (na życzenie:
  "trzeba ulepszyć mapę" z linkami do regionów geograficznych i listy parków
  narodowych "oraz wybierz najważniejsze kopalnie z tych").
  - **Każde pole leży w prawdziwej krainie.** `tools/trace_regions.py` odczytuje z
    mapy mezoregionów, który z nich zajmuje największą część pola. Pole rolne
    nazywa się teraz np. "Żuławy Wiślane" zamiast "Obszar rolniczy", a panel pola
    pokazuje "Kraina: mezoregion (makroregion)". Po oddaleniu mapy zamiast nazw
    obiektów widać nazwy makroregionów - tylko nad odkrytą częścią, żeby nie
    zdradzały, co jest pod chmurami.
  - **Krajobraz zależy od krainy** (`HexData.Landscape`): prawdziwe jeziora na
    pojezierzach, plaże nad Bałtykiem, pofałdowane pola i wzgórza na wyżynach i
    pogórzach, wapienne ostańce na Jurze, zalesione kopuły w Sudetach i Beskidach.
    Ostre, ośnieżone szczyty zostały tylko w Tatrach. To sam wygląd - zasady ruchu
    i dochodu się nie zmieniły.
  - **17 rzek zamiast 3**, z przebiegiem odczytanym z tej samej mapy (Wisła, Odra,
    Warta, Bug, Narew, San, Noteć, Dunajec, Pilica, Wieprz, Bóbr...). Nadal są
    ozdobą.
  - **Jeziora to obraz odległości od brzegu** (`assets/map/lakes.png`). Czyta go
    shader (piasek, płycizna, głębia) i `TerrainProps` (nic nie rośnie na wodzie),
    więc oba zawsze się zgadzają. Tak samo powstaje rzeźba terenu
    (`assets/map/relief.png`): gotowe światło na zboczach kosztuje kartę graficzną
    dużo mniej niż liczenie go od nowa w każdej klatce.
  - **Wybrane kopalnie (19 z 39)**. Węgiel kamienny: KWK ROW, Piast-Ziemowit,
    Staszic-Wujek, Borynia-Zofiówka, LW Bogdanka. Węgiel brunatny: Bełchatów, Turów,
    Konin. Miedź: ZG Lubin, Rudna, Polkowice-Sieroszowice. Ropa: Dębno (BMB),
    Lubiatów-Międzychód-Grotów, Krosno, platforma Baltic Beta. Gaz: Kościan-Brońsko,
    Przemyśl, Sanok. Nikiel: Szklary (jedyna). Kryterium: największe wydobycie,
    wszystkie rodzaje surowców i zagłębi z listy, a do tego miejsce na mapie - na
    Górnym Śląsku mieszczą się cztery pola kopalń, nie trzynaście.
  - **Co zniknęło albo zmieniło rolę**: Odolanów, Bóbrka, elektrownie Rybnik i Pątnów
    ustąpiły kopalniom z listy; Huta Głogów i Rafineria Gdańska są zakładami bez
    surowca; Stara Kopalnia w Wałbrzychu (zamknięta) jest zabytkiem. Gazoport,
    Rafineria Płock i kopalnie soli zostały, choć nie ma ich na liście.
  - **Nowe modele**: odkrywka z koparką kołową i platforma wiertnicza, oba także w
    wersji zniszczonej. Platforma stoi na nowym rodzaju terenu (`SEA`, koszt ruchu 2).
  - **Siatka pól jest od teraz stała** (`tools/grid.py`), więc gry zapisane na starej
    mapie nadal się wczytują: właściciele i odkryte pola zostają, a na polach stoi
    to, co na nowej mapie. Gra online wymaga tej samej wersji u wszystkich
    (`GAME_VERSION` 3).

- **Owce skaczą, drzewa kołyszą się na wietrze, liście trzymają się mapy** (na
  życzenie: "owce mogą się powoli poruszać (robiąc małe skoki) a drzewa mogą
  lekko reagować na wiatr" i "liście powinny renderować się względem mapy a nie
  kamery").
  - **Drzewa gnie shader** (`ui/tree_sway.gdshader`), więc cała mapa to dalej
    jedno polecenie rysowania, a czas klatki praktycznie się nie zmienił. Każdy
    wierzchołek niesie w kanale alfa, jak daleko może się odchylić: czubek drzewa
    najdalej, podstawa pnia, góry i budynki wcale.
  - **Biała smuga wiatru mocniej ugina drzewa, nad którymi leci**, a jesienią
    wieje trochę mocniej niż w innych porach roku.
  - **Drzewa parków i miast nie są już częścią obrazka modelu**, bo nie mogłyby
    się ruszać osobno. `render_tiles.py` zapisuje ich położenie, a gra stawia je
    sama (`TileAtlas.TREES`).
  - **Owce** (`scenes/sheep_view.gd`) skubią trawę i co kilka sekund robią parę
    małych skoków. Nie wychodzą ze swojego pola, omijają rzekę, budynek, ludzika i
    miejsca pod drzewami, a zimą ich nie ma. To tylko ozdoba: nie ma jej w zapisie
    ani w grze online i ma własny generator losowy, żeby nie ruszać losowań gry.
  - **Liście, śnieg i iskry są rozsiane nad całą mapą**, a nie nad ekranem. Przy
    przesuwaniu i przybliżaniu kamery zostają nad swoim miejscem i rosną razem z
    mapą.

- **Tereny łączą się w jeden krajobraz** (na życzenie: "Czy możesz zrobić aby
  tereny się łączyły (tak jak w civ 6)").
  - **Nie ma już kafelków z własną krawędzią.** Podłoże całej mapy to jeden
    shader (`ui/terrain.gdshader`): każdy piksel sprawdza, jakie tereny ma w
    pobliżu, i miesza je z granicą poszarpaną szumem. Dostaje tylko małą
    teksturę z jednym pikselem na pole, więc zmiana mapy nie wymaga
    renderowania niczego od nowa.
  - **Pola uprawne to jedna szachownica działek**, niezależna od heksów. Cienka,
    delikatna linia siatki została, bo odległości liczy się w polach.
  - **Lasy i góry** (`scenes/terrain_props.gd`) powstają z pojedynczych drzew i
    szczytów. Drzewa stoją dokładnie na leśnym podłożu i lekko wychodzą na
    sąsiednie pola, a dwie sąsiednie góry łączy szczyt na wspólnej krawędzi.
    Wyrąb usuwa drzewa po jednym, zamiast w trzech skokach.
  - **Skrypt i shader liczą to samo** (`_warp()`, `_random()`, środki "wsi"), z tej
    samej tabeli liczb losowych - inaczej drzewa rozjechałyby się z podłożem.
    Zmiana jednego wymaga zmiany drugiego.
  - **Mgła dalej niczego nie zdradza**: shader pomija teren nieodkrytych pól, a
    obiekt na granicy pojawia się dopiero, gdy odkryte są oba pola.
  - **Koszt**: ok. 7000 obiektów idzie w jednym poleceniu rysowania, a shader czyta
    sąsiednie pola tylko przy krawędziach. Rysowanie bez karty graficznej (sam
    procesor, najgorszy przypadek) trwa ok. 1,3 raza dłużej niż z kafelkami.
    `pack.py` ucina ledwie widoczną poświatę cieni - bez tego było to 1,7 raza.

- **Osobny serwer i koniec gotowości** (na życzenie: "Chcę aby można było grać
  nawet jak host w tej chwili nie hostuje (wtedy na osobnym serwerze) i nie ma
  gotowości, lecz host po prostu zmienia rundę").
  - **Serwer to ta sama gra** z opcją `--server` (`scripts/game_server.gd`), a nie
    osobny program - zasady nie mogą się więc rozjechać. Host jest na nim zwykłym
    klientem z dodatkowymi poleceniami (`OnlineManager._command()`), które serwer
    przyjmuje tylko od niego.
  - **Nieobecny gracz zachowuje miasto** (`peer = NOBODY`), bo przy grze na raty
    nieobecność jest czymś normalnym. U hosta na jego komputerze bez zmian: po
    zerwaniu połączenia miasto przejmuje komputer.
  - **Koniec rundy ma numer.** Podwójny klik hosta nie zakończy dwóch rund.
  - **Zapis jest teraz pełny także w środku rundy** (zaplanowane trasy, zużyty
    limit handlu) i podmieniany w całości, więc nagłe wyłączenie nie uszkodzi
    pliku. Dotyczy to też gry lokalnej: wcześniej wyjście i wczytanie zerowało
    limit handlu.

- **Gra online** (na życzenie: "online grę gdzie będzie się grać oddzielnie i
  Tury będą decydowane przez osobę która hostuje grę", każde miasto ma inną
  osobę, "kto pierwszy ten lepszy", a lokalna gra zostaje bez zmian).
  - **Wszystko liczy host.** Gość wysyła prośbę o akcję, a host wykonuje ją tą
    samą funkcją, co akcje lokalne (`scenes/player_actions.gd`), po sprawdzeniu
    argumentów i właściciela. Prośba nie zawiera numeru gracza - host bierze go
    z połączenia - więc nie da się ruszyć cudzym miastem ani zakończyć rundy.
  - **Gość dostaje tylko to, co widzi jego miasto** (`online_session.gd`):
    zasoby, pieniądze i prestiż innych oraz pola pod chmurami w ogóle nie
    opuszczają komputera hosta. Osiem razy na sekundę host liczy widok każdego
    gościa i wysyła same różnice.
  - **WebSocket zamiast ENet z planu**, bo tylko tak do gry może dołączyć wersja
    w przeglądarce. W strategii turowej różnicy w opóźnieniu nie widać.
  - **Powrót do miasta** działa dzięki losowemu żetonowi zapisanemu u gościa.
    Po 15 sekundach ciszy host uznaje połączenie za zerwane i oddaje miasto
    komputerowi.
  - **"Wyjdź do menu"** w ustawieniach (nowe, także w grze lokalnej); host musi
    potwierdzić, bo kończy grę wszystkim. Autoloady czyści
    `GameSetup.reset_world()`, więc kolejna gra zaczyna od zera.

- **Bonusy za obiekty, dźwięk, samouczek i gracze komputerowi** (na życzenie:
  "Dodaj 7, 8, 9, 5" - numery z listy propozycji - oraz "Gracze komputerowi
  grają miastami jeśli te nie zostaną wybrane oraz jeśli się je z selectuje
  aby boty grały").
  - **Bonusy** (`HexData.Bonus`, pole `bonus` w `map_data.json`, liczby w
    `game_balance.gd`): park narodowy daje 2 prestiżu co rundę, zabytek
    (kościół, stare miasto, pomnik, zabytkowa kopalnia) 1, port (Gdynia,
    gazoport w Świnoujściu - po naprawie) czterokrotnie mniejszą marżę i o
    połowę większy limit handlu, zamek mnoży ×1,5 prestiż obrońcy na swoim polu
    i sąsiednich. Kilka portów się nie sumuje, bo bez marży dałoby się kupować
    i odsprzedawać w kółko dla pewnego zysku. Przychód prestiżu widać obok
    licznika, a bonus pola na jego karcie.
  - **Komputer** (`scenes/computer_player.gd`) rusza się po kliknięciu "Zakończ
    rundę", tuż przed jej rozliczeniem. Woła te same funkcje co człowiek, płaci
    te same koszty i nie zagląda pod mgłę ani nie zna budynków na
    niezajętych polach. Nie ma pamięci między rundami, więc zapis gry
    przechowuje tylko `is_computer`. Zajmuje najcenniejsze pole w stosunku do
    drogi, naprawia budynki, tnie las do bezpiecznego progu, handluje pod
    najbardziej opłacalny zakup, a od 8 rundy bywa, że przejmuje cudze pola.
    Pakt zwykle przyjmuje. Siłę najłatwiej zmienić stałą
    `COMPUTER_PURCHASE_INTERVAL`.
  - **Przejęcie pola** (przez kogokolwiek) wysyła teraz powiadomienie
    właścicielowi - bez tego strata pola na rzecz komputera byłaby niezauważalna.
  - **Dźwięki** są w całości syntezowane skryptem (bez cudzych nagrań i
    licencji): efekty akcji, szum wiatru i kujawiak w pętli. Klik podpina się
    sam do każdego przycisku. Głośność muzyki i efektów osobno w "Ustawieniach".
  - **Samouczek**: dziesięć dymków, które niczego nie blokują i przechodzą
    dalej po wykonaniu zadania; krok bez sensu w danej chwili (np. las, gdy
    nie masz lasu) jest pomijany. Pokazuje się raz.

- **Rysowane ikony surowców zamiast modeli 3D** (na życzenie: "jeszcze nie
  bardzo podobają mi się te modele zasobów, czy możesz zrobić je jako obrazki
  lub zrobić jakiś lepszy model?"). Dziewięć ikon (7 surowców, pieniądze,
  prestiż) z grubym konturem i płaskim cieniowaniem, opisanych jako SVG w
  `tools/art/draw_icons.py`. Każda ma własną sylwetkę: miedź to sztabki, a
  nikiel kryształy na skale (wcześniej różniły się tylko kolorem), ropa to
  czerwona beczka z wyciekiem, żywność to jabłko (najpierw był chleb z
  kłosami, zmieniony na życzenie: "zmień food icon").
  Wszystkie zajmują tyle samo miejsca i stoją na środku kwadratu (na życzenie:
  "Zró aby wszystkie ikony były tego samego rozmiaru") - pilnuje tego `fit()`
  na końcu skryptu, więc dotyczy to też ikon dodanych później.

- **Smugi wiatru** (na życzenie: "możesz dodać jeszcze takie paski białe aby
  wyglądało że jest wiatr"). Białe, falujące linie, co trzecia z zawijasem,
  przelatują nad mapą przez cały rok (jesienią częściej) w tę samą stronę co
  liście i śnieg. Rysuje je `AmbientWeatherView` niezależnie od trybu pogody;
  tak jak cząsteczki, nie pokazują się nad mgłą.

- **Cząsteczki pogody tylko nad odkrytym terenem** (na życzenie: "zrób aby
  particles (liście) nie generowały się nad fog of war"). Dotyczy liści, śniegu
  i żaru: `FogOfWarView.clearness_at()` mówi, czy punkt mapy jest spod mgły
  odsłonięty (te same plamy co maska mgły), a `AmbientWeatherView` rysuje
  cząsteczkę z taką właśnie widocznością - na krawędzi mgły gaśnie płynnie.

- **Nowa mapa z prawdziwej geografii + chmury jako mgła wojny** (na życzenie:
  "możesz też zrobić własną od nowa mapę w takim samym typie pliku co już mamy
  w grze. Postaraj się aby każda ważny obiekt który jest w polsce typu: park
  narodowy, elektrownia, (6 miast którymi się gra) miał swoje (dokładnie jedno
  na obiekt) pole najbliżej miesca gdzie rzeczywiście się znajduje. Możesz
  dodać chmurki jako mechanika fog of war", potem ze zrzutem z Civilization V:
  "Zrób aby mniej wiecej tak wyglądało fog of war (nie modele 3D tylko taki
  efekt)").
  - **Format pliku bez zmian**, jedno nowe opcjonalne pole `kind` (rodzaj
    obiektu → wygląd kafelka). Obiekty rozdziela między pola algorytm
    węgierski: najmniejsza łączna odległość przy zasadzie "jedno pole - jeden
    obiekt", więc zatłoczony Śląsk rozsuwa się sprawiedliwie.
  - **Pola miast się przesunęły** (Szczecin `B7`, Warszawa `R13`, Poznań
    `H12`), a identyfikatory pól wskazują inne miejsca niż dawniej. Dlatego
    `SaveManager.SAVE_VERSION = 2`: starsze zapisy zostają na liście i na
    dysku, ale są zablokowane z wyjaśnieniem, zamiast wczytać się bez sensu.
  - **Chmury** (`fog_of_war_view.gd` + `ui/fog_of_war.gdshader`): maska
    odkrytych pól jako mała tekstura z miękkimi plamami, na niej płynący szum.
    Odkrycie pola płynnie rozwiewa mgłę; zmiana gracza przełącza ją od razu.
    Zasady (zasięg wzroku, trzy poziomy wiedzy) się nie zmieniły, a pod
    chmurami kafelek w ogóle nie jest rysowany - nie da się podejrzeć.
  - Trzy pola to jeziora: nieprzejezdne, więc też nie do zaanektowania
    (`GameManager.annex_hex()` zwraca `impassable`).

- **Nowa oprawa graficzna całej gry** (na życzenie: "Can you make the graphics
  much better and make the style much better. Just improve everything use
  anthing you want").
  - **Styl: gra planszowa.** Drewno, pergamin, pionki-meeple i kafelki jak
    makiety. Kafelki to modele 3D zbudowane kodem w Blenderze i wyrenderowane
    do atlasu, w czterech porach roku; każde z 6 miast ma własną budowlę, a
    elektrownie, kopalnie, porty, parki i zabytki własne modele.
  - **Kamera renderu pod kątem 52,5°**, bo sin(52,5°) = `GEO_SCALE_Y /
    GEO_SCALE_X`: regularny heks 3D pokrywa się wtedy z heksem siatki i nie
    trzeba było ruszać matematyki pól ani klikania.
  - **Interfejs**: cały wygląd w `theme/ui_theme.tres` jako warianty
    (`GreenButton`, `PaperPanel`, `Pill`...), sceny tylko podają
    `theme_type_variation`. Ikony zamiast kropek i emoji (czcionka gry nie ma
    emoji - pokazywały się puste kwadraty; `notifications_panel.gd` zamienia
    znacznik wydarzenia na ikonę). Koszty jako "ikona + liczba", na czerwono
    to, czego brakuje. Opisy pól po polsku.
  - **Poprawione przy okazji**: prognoza "+X" w górnym pasku pomijała bonus
    "Rozwoju gospodarczego" i wydarzenia (plaga, rekordowe żniwa, strajk) -
    teraz liczy to samo co `TurnManager`; blok wycinki pokazuje się tylko na
    własnym lesie; rolka myszy w górę przybliża (było odwrotnie).
  - **Pogoda**: gęstszy śnieg w trzech planach, migoczący żar, a jesienią
    spadające liście.

- **3 poprawki błędów: znikające cząsteczki pogody, pakt o nieagresji jako
  prośba/akceptacja, licznik prestiżu** (na życzenie: "Particles nie znikają
  gdy zmienia się runda, pakt o nieagresji powinien polegać na tym że - 1
  gracz wysyła prośbę a drugi akceptuje, dopiero wtedy można stracić -
  (licznik prestiżu się nie updateuje)"). Trzy niezależne poprawki.

  **1. Cząsteczki ambientowej pogody nie znikały.** Prawdziwa przyczyna:
  `AmbientWeatherView._process()` od razu wraca (`return`), gdy
  `_mode == Mode.NONE`, WŁĄCZNIE z pominięciem `queue_redraw()` na końcu
  funkcji. Skoro Godot nie przerysowuje `CanvasItem` samoistnie - tylko w
  reakcji na `queue_redraw()` - to gdy tryb zmieniał się np. z zimowego
  śniegu na "brak efektu" (koniec zimy), OSTATNIA narysowana klatka (z
  cząsteczkami śniegu w jakichś pozycjach) zostawała na ekranie NA STAŁE,
  bo już nic nigdy nie kazało `_draw()` odpalić się ponownie i narysować
  "nic" (`_draw()` też ma wczesny `return` przy `Mode.NONE`, ale samo to nie
  wystarczy - trzeba jeszcze faktycznie wywołać ten przerysowanie). Poprawka:
  `refresh()` woła `queue_redraw()` WPROST, zaraz po zmianie trybu -
  niezależnie od tego, czy `_process()` kiedykolwiek jeszcze zawoła je samo.

  **2. Pakt o nieagresji - prośba i akceptacja, nie natychmiastowe
  zawarcie.** Poprzednia wersja (patrz wpis "Pakt o nieagresji..." niżej)
  świadomie zawierała pakt NATYCHMIAST po kliknięciu przez jednego gracza,
  uzasadnione hotseatem ("obaj gracze siedzą przy tym samym ekranie").
  Użytkownik chce jednak prawdziwej zgody drugiej strony, więc
  `autoloads/diplomacy_manager.gd` przepisany na dwuetapowy przepływ:
  - `propose_pact()` zastąpione przez `send_proposal(proposer_id, target_id)`
    - zapisuje PROŚBĘ (`_pending_proposals`, osobny słownik od `_pacts`),
    ale NIE zawiera paktu i NICZEGO nie blokuje - powiadomienie idzie
    TYLKO do adresata ("X proponuje Ci pakt - zaakceptuj albo odrzuć").
  - `accept_proposal(accepter_id, proposer_id)` - DOPIERO TERAZ pakt
    faktycznie zaczyna obowiązywać (`_pacts`, z datą wygaśnięcia liczoną OD
    MOMENTU AKCEPTACJI, nie od wysłania prośby - prośba może czekać
    dowolnie długo, np. aż adresat znów będzie aktywnym graczem). Sprawdza
    (`pending_proposer() != proposer_id`), że `accepter_id` jest faktycznym
    ADRESATEM zapamiętanej prośby - nie da się "zaakceptować" prośby,
    której się samemu nie dostało.
  - `cancel_proposal(canceller_id, other_id)` - usuwa nierozpatrzoną prośbę
    bez żadnych konsekwencji; woła to zarówno adresat (Odrzuć), jak i sam
    proponujący (Anuluj) - `_pact_key()` jest symetryczny względem
    kolejności, więc to jedna funkcja dla obu przycisków.
  - `break_pact()` (zrywanie z karą prestiżową) działa BEZ ZMIAN, ale teraz
    faktycznie spełnia życzenie "dopiero wtedy można stracić [prestiż]" -
    skoro pakt istnieje TYLKO po akceptacji, kara za zerwanie jest już z
    definicji możliwa wyłącznie po prawdziwej zgodzie obu stron.
  - Nowa `get_relationship(viewer_id, other_id)` scala te trzy stany
    (aktywny/wysłana prośba/otrzymana prośba/brak) w jedno zapytanie, żeby
    `scenes/diplomacy_panel.gd` nie musiało powtarzać tej samej logiki -
    panel pokazuje teraz cztery różne układy przycisków zależnie od stanu
    ("Zaproponuj pakt" / "Anuluj prośbę" / "Akceptuj"+"Odrzuć" / "Zerwij
    pakt"). Zapis stanu (`get_save_state()`/`load_save_state()`) rozszerzony
    o `pending_proposals` obok `pacts`.

  **3. Licznik prestiżu w pasku górnym nie odświeżał się po zerwaniu
  paktu.** `DiplomacyPanel` woła `DiplomacyManager.break_pact()` (który
  realnie zmienia `player.prestige`) i odświeża TYLKO samą siebie
  (`_refresh()` przebudowuje listę graczy w panelu), ale nic nie mówiło
  `game_map_controller.gd`, żeby przeliczyć etykietę prestiżu w pasku
  górnym - dokładnie ten sam rodzaj błędu, przed którym chronią już
  `MarketPanel.traded`/`SkillTreePanel.skill_unlocked` (oba wywołują
  `_update_stats_labels()` w `game_map_controller.gd` zaraz po akcji, która
  zmienia widoczne liczby). `DiplomacyPanel` dostał więc analogiczny sygnał
  `pact_broken`, emitowany WYŁĄCZNIE przy zrywaniu paktu (jedyna akcja w tym
  panelu, która faktycznie rusza jakąkolwiek liczbę - prośba/akceptacja/
  odrzucenie/anulowanie są "Bez kosztu"), podłączony w `game_map_controller.gd`
  do nowego `_on_pact_broken()` → `_update_stats_labels()`.

- **Przejęcie terenu karze TYLKO napastnika + 3 nowe skille + heksagonalne
  checkboxy** (na życzenie: "Zrób też że traci się prestiż wtedy kiedy ty
  zabierasz przejmujesz teren komuś a nie ktoś tobie. Oraz postaraj się aby
  gra była jak najbardziej polished i przyjemna w wyglądzie oraz rozbuduj
  skilltree z funkcjami które rzeczywiście będą mieć znaczenie. Rób co
  uważasz za najlepsze dla gry"). Trzy części, ostatnie dwie zostawione
  całkowicie do własnej oceny ("Rób co uważasz za najlepsze").

  **1. Przejęcie terenu - tylko napastnik traci prestiż.** Wcześniej
  udane przejęcie kosztowało prestiż OBIE strony - napastnik płacił
  `TAKEOVER_COST_RATIO` (50%) prestiżu obrońcy, a DODATKOWO sam obrońca
  tracił `TAKEOVER_DEFENDER_LOSS_RATIO` (25%) WŁASNEGO prestiżu ("koszt
  bycia podbitym"). Życzenie odwraca tę logikę: reputacyjny koszt ponosi
  wyłącznie strona, która AKTYWNIE zabiera teren, nie ta, której go
  zabrano - bycie ofiarą ataku samo w sobie nie jest już stratą reputacji.
  `GameManager.attempt_takeover()` stracił więc całą gałąź
  `change_prestige(hex.owner_id, -defender_loss)` -
  `TAKEOVER_DEFENDER_LOSS_RATIO` usunięta z `game_balance.gd` jako martwa
  stała. Nieudana próba i tak już wcześniej NIE karała obrońcy (tylko
  napastnika, proporcjonalnie do przewagi przeciwnika) - ta reguła się nie
  zmieniła, teraz jest po prostu spójna z regułą sukcesu (zawsze tylko
  napastnik płaci, niezależnie od wyniku).

  **2. Trzy nowe skille "które rzeczywiście będą mieć znaczenie"** - dotychczasowe
  6 skilli już pokrywało ruch/zwiad/aneksację; te trzy celowo otwierają
  NOWE osie strategii, których wcześniej brakowało:
  - **Umocnienia** (`SkillData.EffectType.FORTIFICATIONS`,
    `PlayerData.fortifications`) - CZYSTA OBRONA: mnoży koszt napastnika
    (patrz punkt 1 wyżej) o `GameBalance.FORTIFICATIONS_TAKEOVER_COST_MULTIPLIER`
    (×1.5), gdy atakuje TWÓJ heks - pierwszy skill, który utrudnia bycie
    zaatakowanym, zamiast ułatwiać własny ruch/ekspansję (Logistyka
    terytorialna/Infrastruktura drogowa - te dwa są o TWOIM RUCHU, nie o
    obronie). Naturalnie łączy się z punktem 1: skoro cała gra teraz nagradza
    "bycie napadniętym" zerową stratą, Umocnienia dają defensywnemu graczowi
    narzędzie, żeby to jeszcze wzmocnić.
  - **Rozwój gospodarczy** (`SkillData.EffectType.INDUSTRIAL_DEVELOPMENT`,
    `PlayerData.industrial_income_bonus`) - SKALOWANIE EKONOMII: +20% do
    KAŻDEGO dochodu z budynków (żywność i wydobycie razem,
    `TurnManager._process_resource_income()`, mnożnik aplikowany na samym
    końcu, więc bezpiecznie mnoży też wyzerowany dochód z Plagi/Strajku
    przez zero). W odróżnieniu od jednorazowych bonusów (np. Dotacja z
    wydarzeń losowych) to procentowy mnożnik, który się composuje z każdą
    kolejną rundą - im dłużej gra trwa, tym więcej faktycznie daje.
  - **Zarządzanie kryzysowe** (`SkillData.EffectType.CRISIS_MANAGEMENT`,
    `PlayerData.crisis_management`) - ODPORNOŚĆ NA WYDARZENIA: skraca Plagę
    szkodników i Strajk górniczy o `GameBalance.CRISIS_MANAGEMENT_ROUND_REDUCTION`
    (1) rundę (minimum 1 runda pozostaje zawsze, żeby wydarzenie nigdy nie
    stało się całkowicie bez znaczenia) - pierwszy skill w grze, który
    ŁAGODZI NEGATYWNE wydarzenie losowe, zamiast ulepszać coś, co gracz już
    i tak kontroluje wprost.
  - Wszystkie trzy zapisywane/wczytywane przez `SaveManager` (nowe pola
    `PlayerData`, dopisane do `_gather_players()`/`_load_saved_game()`,
    dokładnie tym samym wzorcem co reszta akumulatorów skilli).
    `scenes/skill_tree_panel.gd`'s promień węzłów już wcześniej liczył się
    DYNAMICZNIE z `skills.size()` (`radius = ... / 2.0 * RADIUS_SAFETY_MARGIN`,
    kąt = `TAU * i / count`), więc rozrost z 6 do 9 węzłów na okręgu nie
    wymagał żadnej zmiany w samym layoucie - graf sam się dostosował.

  **3. "Jak najbardziej polished i przyjemna w wyglądzie" - heksagonalne
  checkboxy.** Jedyne miejsce w całej grze, które wciąż pokazywało
  domyślny, kwadratowy checkbox silnika Godota (`scenes/start_screen.gd`,
  wybór miast) - reszta UI od dawna konsekwentnie używa własnego,
  drewnianego motywu. Zamiast zostawiać ten jeden wyjątek, checkboxy
  dostały ikony wygenerowane tym samym rasteryzatorem co uchwyty suwaków
  (`HexShape.make_texture()`, już używane w `game_map_controller.gd`) -
  mały, ale spójny z motywem "wszystko jest heksagonem" szczegół zamiast
  generycznej ikony, bez potrzeby dodawania żadnych plików graficznych.
  Zaznaczony = pełny złoty heksagon (`Palette.GOLD_BRIGHT`), niezaznaczony
  = przytłumiony, półprzezroczysty heksagon w tym samym odcieniu drewna co
  reszta UI (`Palette.WOOD_MID`, alpha 0.35) - czytelne rozróżnienie stanu
  bez potrzeby osobnej ikony "pusty kwadrat" (rasteryzator rysuje tylko
  wypełnione kształty, bez samej obwódki).

- **Pakt o nieagresji + Infrastruktura drogowa + Sezonowa szata mapy +
  Ambientowa pogoda** (na życzenie - lista czterech niezależnych funkcji,
  cytowana przy każdej osobno niżej). Cztery osobne systemy, każdy ze
  swoim uzasadnieniem projektowym.

  **1. Pakt o nieagresji** (na życzenie: "dwóch graczy zawiera czasową
  umowę blokującą przejęcie heksów między sobą. Bez kosztu; zerwanie przed
  czasem to duża kara prestiżu."). Nowy autoload `autoloads/diplomacy_manager.gd`:
  - **Zawarcie jest NATYCHMIASTOWE**, bez osobnego etapu propozycja/
    akceptacja - gra jest hotseat (obaj gracze siedzą przy tym samym
    ekranie), więc "umowa" nie potrzebuje symulowania nieufności/opóźnienia
    jak przez sieć; aktywny gracz po prostu wybiera drugiego z listy w
    nowym `scenes/diplomacy_panel.gd` (przycisk 🤝 w pasku bocznym, obok
    Informacji/Drzewka Umiejętności) i pakt zaczyna działać od razu.
  - **Stała długość** (`GameBalance.NON_AGGRESSION_PACT_DURATION_ROUNDS`,
    10 rund) zamiast suwaka w UI do wyboru czasu trwania - życzenie mówi
    "Bez kosztu", więc prostota wygrywa z dalszą konfigurowalnością, o
    którą nikt nie prosił.
  - **Blokuje WYŁĄCZNIE `GameManager.attempt_takeover()`** między stronami
    paktu ("blokującą przejęcie heksów między sobą") - aneksacja nie jest
    tym dotknięta, bo działa tylko na heksach NICZYJICH, więc nigdy nie
    dotyczy "heksów między graczami" w pierwszej kolejności; sprawdzenie
    (`DiplomacyManager.has_pact()`) jest pierwszym warunkiem w
    `attempt_takeover()`, przed jakimkolwiek przeliczaniem prestiżu.
  - **Wygasa samo, bez kary** - `has_pact()` leniwie porównuje
    `TurnManager.round_number` z zapamiętaną rundą wygaśnięcia (ten sam
    wzorzec co `RandomEventManager.is_pest_plague_active()` i inne efekty
    "aktywne do rundy X" - bez osobnego przetwarzania na koniec rundy).
    **Zerwanie PRZED czasem** (`break_pact()`) to JEDYNA droga do kary -
    nowa `GameBalance.NON_AGGRESSION_PACT_BREAK_PENALTY` (60 prestiżu,
    płaska wartość, wyraźnie większa niż inne kary w grze - Inspekcja
    środowiskowa: 20, Strefa chroniona: 50 - "duża kara").
  - **Powiadomienia idą do WSPÓLNEGO dziennika** - `RandomEventManager._log()`
    stał się publicznym `log_notification()` (bez podkreślnika, żeby jasno
    zaznaczyć, że to teraz też zewnętrzne API), więc panel powiadomień i
    licznik nieprzeczytanych działają identycznie dla dyplomacji i dla
    losowych wydarzeń, zamiast duplikować całą infrastrukturę powiadomień
    dla drugiego systemu. Pakt dotyczy DOKŁADNIE dwóch konkretnych graczy
    (nie jednego, nie wszystkich - jedyne dwa kształty, jakie zna
    dotychczasowy system powiadomień) - ta sama wiadomość jest więc
    logowana DWA razy, raz na gracza.
  - Nowy zapis stanu (`DiplomacyManager.get_save_state()`/`load_save_state()`,
    wpięty w `SaveManager`/`_load_saved_game()`) - pakty przetrwają
    zapis/wczytanie gry, tak jak reszta stanu rozgrywki.

  **2. Infrastruktura drogowa** (na życzenie: "Ulepszenie dróg w mieście,
  ludzik używa o połowę mniej punktów ruchu w mieście (W skilltree)").
  Nowy 6. skill w drzewku (`SkillData.EffectType.ROAD_INFRASTRUCTURE`,
  `PlayerData.road_infrastructure`). Problem projektowy: koszt ruchu terenu
  CITY (`HexData.MOVEMENT_COST`) już wynosi 1 - to i tak najtańszy możliwy
  koszt (remis z polem rolniczym/strefą chronioną), a punkty ruchu w tej
  grze są liczbami CAŁKOWITYMI (`Unit.movement_points_current: int`), więc
  dosłowne "połowa z 1" (0.5) nie istnieje bez wprowadzania ułamkowych
  punktów ruchu wszędzie w kodzie. Rozwiązanie: "połowa" zaokrąglona W DÓŁ
  do 0 - pole miasta z odblokowanym skillem kosztuje 0 MP zamiast 1, czyli
  faktycznie "o połowę mniej" w duchu życzenia, bez rozszerzania typu MP na
  ułamki w całej reszcie gry dla jednego efektu. Nowa
  `game_map_controller._effective_movement_cost_for(hex, player_id)`
  (dokładnie ten sam wzorzec co istniejąca `_effective_annex_cost_for()`
  dla skilla "Logistyka terytorialna") zastępuje `hex.get_movement_cost()`
  w DWÓCH miejscach, które faktycznie liczą/wydają punkty ruchu
  (`_advance_queued_route()`, `_remaining_route_cost()`) - pathfinder
  (`scripts/hex_pathfinder.gd`) celowo NIE jest tym dotknięty: skoro pole
  miasta to i tak zawsze najtańszy koszt terenu, obniżenie go jeszcze
  bardziej nigdy nie zmienia, KTÓRA trasa jest najtańsza/najkrótsza, tylko
  ile faktycznie kosztuje jej przejście - przebudowa grafu AStar2D nie była
  więc potrzebna.

  **3. Sezonowa szata mapy** (na życzenie: "śnieg zimą, złota jesień,
  zielone lato — czysto wizualna zmiana skórki heksów zgodna z rundą
  sezonową"). Tylko las i pola uprawne (`HexData.TerrainType.FOREST`/
  `AGRICULTURAL`) dostały warianty kolorystyczne per pora roku - jedyne dwa
  typy terenu, których wygląd naturalnie kojarzy się z porą roku (rosnący
  las/uprawy); góry/miasto/woda/strefa chroniona zostały bez zmian,
  celowo, żeby nie komplikować palety (`theme/palette.gd`) bez wyraźnej
  korzyści wizualnej. Wiosna (nie wymieniona wprost w życzeniu) dostała
  własny, jaśniejszy odcień zieleni/brązu zamiast bycia identyczna z latem
  - inaczej cykl 4 pór roku wyglądałby na niedokończony (3 z 4 pór mają
  swój wygląd, jedna nie). `hex_map_view.gd`'s `_terrain_color()` odczytuje
  `TurnManager.get_current_season()` PRZY KAŻDYM `_draw()`, więc kolor
  zawsze jest aktualny bez żadnego dodatkowego odświeżania przy zmianie
  rundy - mapa i tak jest przerysowywana po każdej rundzie
  (`_refresh_map_view()` w `game_map_controller.gd`).

  **4. Ambientowa pogoda** (na życzenie: "delikatny efekt wizualny na
  mapie (ogień, śnieg) odpowiadający ostatniemu wydarzeniu losowemu albo
  aktualnemu sezonowi z Sezonowej szaty mapy — czysto atmosferyczne
  dopełnienie"). Nowy `ui/ambient_weather_view.gd` (`AmbientWeatherView`) -
  RĘCZNIE rysowane cząsteczki (`_draw()` + `_process()`), tak jak reszta
  niestandardowego rysowania w tym projekcie (`hex_shape.gd`/
  `hex_map_view.gd`/`skill_graph_view.gd`/`price_chart_view.gd`) - żaden z
  nich nie używa wbudowanego `CPUParticles2D`/`GPUParticles2D`, więc ten
  plik też nie, dla spójności z resztą kodu. Priorytet trybu (`_pick_mode()`):
  (1) którykolwiek heks płonie (`HexData.is_on_fire`) -> żar unoszący się w
  górę - PRAWDZIWY stan gry zamiast dosłownie "ostatniego wydarzenia
  losowego", bo pożar może trwać przez wiele rund po samym wylosowaniu
  wydarzenia, więc jest dokładniejszym, bardziej aktualnym sygnałem; (2) w
  przeciwnym razie zima (ta sama pora roku co punkt 3 wyżej) -> opadający
  śnieg; (3) inaczej brak efektu - reszta pór roku nie ma swojego
  odpowiednika w życzeniu ("ogień, śnieg" to jedyne dwa podane przykłady),
  więc celowo nie wymyślono trzeciego/czwartego efektu bez wyraźnej
  prośby. (Zmienione później: cząsteczki są teraz rozmieszczone na mapie, a
  nie na ekranie - patrz najnowsza decyzja na górze.) Pierwotnie: ekran, nie
  mapa - zwykły `Control` w osobnym `CanvasLayer`
  (`AmbientWeatherLayer`, `layer = 2` - jednoznacznie NAD mapą i zwykłym
  UI, POD modalnymi panelami typu Rynek/Drzewko Umiejętności), więc gęstość
  cząsteczek jest stała niezależnie od aktualnego przybliżenia/przesunięcia
  kamery, zamiast żyć w świecie gry pod kamerą. `refresh()` (przelicza
  aktywny tryb, resetuje cząsteczki TYLKO gdy tryb faktycznie się zmienił)
  jest wołane z `game_map_controller.gd` w tych samych dwóch miejscach co
  `_refresh_map_view()` po zdarzeniach, które faktycznie mogą zmienić
  pożar/porę roku (koniec rundy, zmiana aktywnego gracza) - NIE co klatkę,
  żeby przeszukanie ~496 heksów pod kątem ognia nie działo się bez potrzeby
  przy każdej animacji.

- **Usunięcie "Łagodnej zimy" + zamiana Uranu na Ropę** (na życzenie: "Usuń
  łagodną zimę i zamień Uran na ropę (zmień statystki na rynku)"). Dwie
  niezależne zmiany:

  **Usunięcie "Łagodnej zimy"** - jedyne wydarzenie losowe bez ustalonego
  czasu trwania (czekało na najbliższą rundę zimową zamiast działać od
  razu jak reszta) usunięte w całości z `autoloads/random_event_manager.gd`
  (`EventId.MILD_WINTER`, `_apply_mild_winter()`, `consume_mild_winter()`,
  `_mild_winter_pending` - łącznie ze swoim wpisem w
  `get_save_state()`/`load_save_state()`) i z listy `ALL_PLAYERS_EVENTS`
  (teraz dwa wydarzenia "dla wszystkich" zamiast trzech: Inspekcja
  środowiskowa/Market Crash). `autoloads/turn_manager.gd`'s
  `_process_resource_income()` stracił gałąź podmieniającą
  `SEASON_FOOD_MULTIPLIER[WINTER]` - `scripts/game_balance.gd`'s
  `MILD_WINTER_FOOD_MULTIPLIER` usunięty jako martwa stała. Lista wydarzeń
  losowych: 10 → 9 (patrz "Wydarzenia losowe" wyżej).

  **Uran → Ropa, z nowymi statystykami rynku** - `HexData.ResourceType.URANIUM`
  zamieniony WPROST na `OIL` (ta sama pozycja w enumie - stary numer
  porządkowy dalej oznacza "ten sam surowiec", więc już zapisane gry z
  poprzedniej wersji nie tracą sensu, tylko czytają go teraz jako Ropę),
  `RESOURCE_FROM_STRING`/`RESOURCE_DISPLAY_NAMES` ("uran" → "oil"/"Ropa").
  `scripts/market_balance.gd`'s `RESOURCE_PARAMS` dostał NOWE liczby zamiast
  gołego przepisania starych ("zmień statystki na rynku") - uran był
  najrzadszym, najbardziej zmiennym surowcem w grze (`p_eq=100, k=0.20,
  v_r=15`, rynek "cienki" - jeden gracz łatwo rusza cenę), a ropa w realnym
  świecie to odwrotność: głęboki, płynny rynek globalny, więc `v_r=70`
  (dużo trudniej ruszyć cenę samemu) i `k=0.12` (mniejsza wrażliwość na
  pojedynczą transakcję) niż miał uran, ale wciąż drożej niż metale
  przemysłowe (miedź/nikiel) - `p_eq=75`, w okolicach realnej ceny baryłki
  ropy. `theme/palette.gd`'s `RESOURCE_DOT_URANIUM` (żółto-zielony,
  skojarzenie z "yellowcake") zamieniony na `RESOURCE_DOT_OIL` - ciemna,
  chłodna szarość ("czarne złoto"), odróżniona od cieplejszej szarości węgla.
  Węzły paska górnego w `main.tscn` (`ResourceUranium`/`DotUranium`/...)
  przemianowane na `ResourceOil`/`DotOil`/... razem z odpowiadającymi
  `$`-ścieżkami w `game_map_controller.gd`. Koszty w `scripts/skill_tree_data.gd`
  ("Logistyka terytorialna") i `resources/city_buildings_data.gd` (Zamek
  Królewski na Wawelu, Poznańskie Koziołki) przepisane z Uranu na Ropę
  (ta sama ilość - 5.0 - tylko inny surowiec).

  **Dane mapy** - w całych 496 heksach tylko JEDEN używał zasobu uran (`G21`,
  realna lokalizacja - dawna kopalnia uranu w Kletnie, Sudety). Zamiast
  zostawić etykietę "Kopalnia uranu w Kletnie" przy heksie, który teraz
  mechanicznie produkuje ropę (fałszywa sprzeczność - to jest realne
  miejsce z prawdziwą historią, nie fikcyjna nazwa), `label_raw`/nazwa
  budynku zmieniona na neutralne "Dawna kopalnia w Kletnie (nieczynna)" -
  wciąż geograficznie prawdziwe (to był kiedyś czynny szyb), bez
  fabrykowania fałszywego "tu wydobywano ropę". `tools/convert_kml_to_json.py`'s
  klasyfikator zasobów (`RESOURCE_KEYWORDS`) też zaktualizowany
  (`"uran"` → `"ropa"/"ropy"/"naftow"`), żeby ponowna konwersja z KML w
  przyszłości rozpoznawała ropę, a nie uran - nie wpływa retroaktywnie na
  już wygenerowany `map_data.json`, stąd osobna, ręczna edycja tego pliku.

- **Lista zapisanych gier + stylizacja rozwijanej listy graczy** (na
  życzenie: "Chcę aby opcja wczytaj grę wyświetlała listę wszystkich gier
  jakie były grane. Zrób też aby zmiana gracza była w tym samym stylu
  wizualnym co reszta UI"). Dwie niezależne zmiany:

  **Wiele zapisów zamiast jednego slotu** - `autoloads/save_manager.gd`
  przepisany z pojedynczego `user://save.json` na jeden PLIK PER ROZGRYWKA
  w `user://saves/<id>.json`:
  - `SaveManager.current_save_id` - id AKTUALNIE granej rozgrywki. Nowa gra
    (`game_map_controller._setup_players()`) woła
    `SaveManager.new_save_id()` (znacznik czasu Unix + losowy 3-cyfrowy
    sufiks, wyłącznie cyfry/podkreślnik - bezpieczne jako nazwa pliku na
    każdej platformie, w odróżnieniu od formatu ISO ze znakami `:`) na
    starcie, więc każda rozgrywka od razu dostaje własny plik. Wczytana gra
    NIE przechodzi przez `_setup_players()` - zamiast tego
    `SaveManager.load_game(save_id)` ustawia `current_save_id` na wczytane
    id jako efekt uboczny, więc kolejne autosave'y tej (wznowionej) gry
    nadpisują TEN SAM plik, zamiast zakładać nowy przy każdej rundzie.
  - Każdy zapis niesie teraz też `meta` (`id`, `saved_at_unix`,
    `saved_at_display` - sformatowana data lokalna gracza, `round_number`,
    `player_names`) - osobno od reszty stanu gry (heksy/gracze/jednostki),
    żeby `SaveManager.list_saves()` mogło zbudować listę do wyświetlenia
    bez parsowania/interpretowania całego pliku każdej rozgrywki (samo
    parsowanie JSON jest tanie, ale rozdzielenie "opis zapisu" od "treść
    zapisu" jest czytelniejsze i gotowe pod ewentualne future
    optymalizacje, np. gdyby lista zapisów kiedyś urosła na tyle, że
    warto by czytać tylko nagłówki plików).
  - Nowy ekran `scenes/load_game_screen.tscn`/`.gd` (ten sam wzorzec co
    `start_screen.gd` - lista przycisków budowana w kodzie, tu z
    `SaveManager.list_saves()` zamiast `PlayerSetup.LIST`) pokazuje
    WSZYSTKIE zapisane rozgrywki jako klikalne wiersze (data, numer rundy,
    lista miast/graczy), posortowane od najnowszej. Kliknięcie wiersza od
    razu wczytuje TĘ rozgrywkę i przechodzi do `main.tscn` - dokładnie tak
    samo jak "Rozpocznij grę" na ekranie wyboru miast. `main_menu.gd`'s
    "Wczytaj grę" prowadzi teraz tutaj zamiast cicho wczytywać jeden
    domyślny zapis (nadal wyszarzony, gdy `SaveManager.has_save()` - teraz
    "czy jest COKOLWIEK w `user://saves/`" - zwraca `false`). Pusta lista
    (np. katalog zapisów istnieje, ale wszystkie pliki są uszkodzone)
    pokazuje komunikat "Brak zapisanych gier." zamiast pustego panelu.

  **Rozwijana lista "Zmiana gracza"** - zamknięty stan przycisku
  (`OptionButton`) już był stylizowany (lokalny override w `main.tscn`,
  `StyleBoxFlat_selector_normal`/`_hover`), ale sama ROZWIJANA LISTA (okno
  wyskakujące po kliknięciu) to osobny, wewnętrzny węzeł `PopupMenu`
  Godota, który czerpie wygląd z typów motywu `Popup`/`PopupMenu`, a nie
  `OptionButton` - żaden z nich nie miał żadnego wpisu w
  `theme/ui_theme.tres`, więc lista renderowała się domyślnym, szarym
  motywem silnika, kontrastując z resztą drewnianego UI. Dodane wpisy:
  `Popup/styles/panel` (tło samego okienka listy - `panel` to
  theme_item zdefiniowany na klasie `Popup`, nie `PopupMenu`, ale
  `PopupMenu` go dziedziczy przez normalne wyszukiwanie motywu po
  hierarchii klas silnika, więc wystarczy ustawić go raz na `Popup`;
  celowo re-używa istniejący `StyleBoxFlat_panel`, ten sam co Karta
  Miasta/Rynek/Drzewko Umiejętności, zamiast nowego zasobu - żeby lista
  wyglądała jak KAŻDY inny panel w grze, nie jak coś osobnego),
  `PopupMenu/styles/hover` (nowy `StyleBoxFlat_popupmenu_hover` -
  te same kolory co podświetlenie zwykłego przycisku, ale mniejszy promień
  zaokrąglenia i bez obwódki, bo to pojedynczy wiersz listy, nie
  samodzielny przycisk) i `PopupMenu/colors,fonts` dopasowane do reszty UI
  (ta sama czcionka/rozmiar/kolory co `Label`/`Button`).

- **Ekran główny (menu) + system zapisu/wczytania gry** (na życzenie: "Chcę
  abyś dodał start screen gdzie będzie opcja - New game, Load game, Exit
  game. (Zrób też system saveovania gry) Start screen powinien być w
  podobnym stylu co reszta gry"). Nowy `scenes/main_menu.tscn`/`main_menu.gd`
  jest teraz `main_scene` w `project.godot` (poprzednio
  `start_screen.tscn`) - trzy przyciski: "Nowa gra" (przechodzi do
  istniejącego `start_screen.tscn`, wybór miast bez zmian), "Wczytaj grę"
  (wyszarzony, gdy `SaveManager.has_save()` zwraca `false`) i "Zakończ
  grę" (`get_tree().quit()`). `start_screen.tscn` dostał nowy przycisk
  "Wstecz" (wraca do menu głównego) i - razem z `main_menu.tscn` - `theme
  = ExtResource(...)` na `theme/ui_theme.tres` (wcześniej w ogóle nie
  odwoływał się do motywu, rysował się domyślną szarą stylistyką Godota,
  mimo że reszta gry od dawna używa drewnianej palety) - obie sceny mają
  teraz tę samą kompozycję (`ColorRect` w kolorze `Palette.MAP_BACKGROUND`
  jako tło + wyśrodkowany `PanelContainer` w drewnianym stylu z
  `ui_theme.tres`), więc menu wygląda spójnie z resztą gry.

  **System zapisu** - JEDEN slot na dysku (`user://save.json`), bez
  nazwanych zapisów - pasuje do prostego, binarnego wyboru z menu (nazwane
  sloty można by dodać później bez przepisywania API, gdyby były
  potrzebne, ale życzenie tego nie wymagało). Nowy autoload
  `autoloads/save_manager.gd` to WYŁĄCZNIE warstwa I/O + serializacji
  (`JSON.stringify(data, "\t")`/`JSON.parse_string()`) - NIE stosuje
  wczytanych danych do żywej gry samodzielnie, żeby nie duplikować logiki
  "stwórz gracza/jednostkę" w dwóch miejscach:
  - **Zapis** (`SaveManager.save_game()`, wołane z
    `game_map_controller._on_round_ended()` - autosave po KAŻDYM "Zakończ
    rundę") czyta stan wprost z istniejących autoloadów/drzewa węzłów, bez
    potrzeby, żeby scena grywalna cokolwiek mu przekazywała: heksy
    (`MapData.hexes` - WSZYSTKIE ~496 bezwarunkowo, nie tylko
    odkryte/zaanektowane - inaczej pamięć mgły wojny, `HexData.fog_state`,
    niepusta też dla pól tylko WIDZIANYCH, nie zaanektowanych, ginęłaby
    bezpowrotnie przy wczytaniu), gracze (`GameManager.players`), jednostki
    (`get_tree().get_nodes_in_group("units")` - nowy tag grupy w
    `Unit._ready()`, zamiast sięgać do prywatnej listy `player_units`
    kontrolera sceny) i tura (`TurnManager.round_number`/
    `get_current_player_id()`).
  - **Podsystemy z WŁASNYM prywatnym stanem** (`MarketManager` -
    `price_history`/`_eta_s`/`_eta_d`; `RandomEventManager` -
    `notifications`/`_last_seen_index`/liczniki czasowych efektów) mają
    swoją parę `get_save_state()`/`load_save_state()` zamiast pozwalać
    `SaveManager` grzebać w ich wewnętrznych zmiennych bezpośrednio -
    `MarketManager` celowo NIE zapisuje bieżącej presji rundowej
    (`_q_buy_this_round`/`_q_sell_this_round`) ani dziennego limitu handlu
    (`_player_trade_log`) - to czysto rundowy stan, zerowany i tak co
    rundę, więc po wczytaniu poprawnie zaczyna się od zera, jak na
    początku każdej rundy.
  - **Wczytanie** (`SaveManager.load_game()` zwraca surowy, sparsowany
    `Dictionary` - zastosowanie do gry robi
    `game_map_controller._load_saved_game(data)`, nowa funkcja
    równoległa do istniejącej `_setup_players()`, wołana zamiast niej w
    `_ready()`, gdy `SaveManager.pending_load_data` (ustawiane przez
    `main_menu.gd` przed `change_scene_to_file()`, dokładnie jak
    `GameSetup.selected_player_ids` dla wyboru miast) nie jest puste.
    Odtwarza graczy/heksy/jednostki z zapisu, potem `TurnManager.round_number`
    i `TurnManager.switch_to_player(saved_current_player_id)` NADPISują
    domyślne `player_order[0]`, które `setup_player_order()` i tak
    ustawia jako pierwsze.
  - **Tożsamość gracza NIE jest zapisywana** - imię/miasto/kolor/startowy
    heks to stałe dane z `scripts/player_setup.gd` (`PlayerSetup.LIST`),
    już współdzielone przez `start_screen.gd` i `game_map_controller.gd` -
    przy wczytaniu odczytywane z powrotem po `player_id`, zamiast
    duplikować w zapisie coś, co i tak nigdy się nie zmienia.
  - **Autosave umieszczony w `game_map_controller._on_round_ended()`, NIE
    w `TurnManager.end_round()`** - `scenes/main_test.gd` (smoke testy)
    woła `TurnManager.end_round()` bezpośrednio, bez tej sceny w ogóle, co
    powodowałoby niechciane zapisy na dysk (i nadpisywanie prawdziwego
    zapisu gracza) przy automatycznym testowaniu, gdyby autosave siedział
    w samej logice tury. Trzymanie go w warstwie rozgrywki (UI-owej scenie)
    zamiast w czystej logice tur jest więc świadomym wyborem, nie
    przeoczeniem.
  - **Liczby z `JSON.parse_string()` wracają ZAWSZE jako `float`** - JSON
    zna tylko typ "number", nie ma osobnego `int` (potwierdzone wprost w
    dokumentacji silnika) - każde miejsce w `_load_saved_game()`/
    `load_save_state()`, które ma być `int` (`player_id`, `round_number`,
    właściciel heksa, klucze zamienione na `String` z powrotem na
    `HexData.ResourceType`...), jawnie rzutuje `int(...)` przy odczycie,
    żeby uniknąć cichych błędów typu (np. porównania `player_id ==
    ALL_PLAYERS`, które inaczej porównywałyby `float` z `int` -
    w GDScript działa to poprawnie, ale psuje spójność typów w całym
    kodzie, więc jawne rzutowanie i tak jest właściwym wyborem).

- **Dwuetapowe losowanie wydarzeń** (na życzenie: "Chcę aby system
  losowania eventówy był trochę zmieniony: 1) Najpierw losuje czy będzie
  to event dla 1 gracza 2) Jeśli jest to event dla 1 gracza to gra losuje
  ile graczy dostanie różne eventy dla 1 gracza. 3) Jeśli jest to event
  dla wszystkich to gra losuje 1 event dla wszystkich"). Poprzednia wersja
  `_roll_event()` po prostu losowała JEDNO wydarzenie z płaskiej puli
  wszystkich 10 (przefiltrowanej do sensownych), niezależnie od kategorii
  "dla 1"/"dla wszystkich". `autoloads/random_event_manager.gd` przepisany
  dokładnie wg trzech punktów z życzenia:
  1. `_roll_event()` najpierw losuje kategorię - nowa
     `GameBalance.RANDOM_EVENT_SINGLE_PLAYER_CHANCE` (50%, wartość nigdzie
     nie podana w życzeniu, więc domyślny "uczciwy" podział 50/50, łatwy
     do przestrojenia).
  2. Gałąź "dla 1 gracza" (`_roll_single_player_events()`) losuje `count =
     randi_range(1, liczba_graczy)`, tasuje listę graczy
     (`Array.shuffle()`) i bierze pierwszych `count` - każdy co najwyżej
     raz. Dla KAŻDEGO z osobna NIEZALEŻNIE losuje jego konkretne
     wydarzenie spośród tych, na które WŁAŚNIE TEN gracz się kwalifikuje
     (`_eligible_single_player_events()` - GRANT/TOURISM_BOOM zawsze,
     reszta warunkowo, jak poprzednio) - "różne eventy" przełożone jako
     "różni gracze, każdy z osobno, niezależnie wylosowanym wydarzeniem"
     (mogą się więc PRZYPADKIEM powtórzyć u dwóch graczy, tekst życzenia
     nie wymaga wymuszonej unikalności TYPU wydarzenia, tylko że gracze są
     różni i każdy dostaje swój własny rzut).
  3. Gałąź "dla wszystkich" (`_apply_all_players_event()`) losuje jedno z
     trzech (Łagodna zima/Inspekcja środowiskowa/Market Crash) - dokładnie
     to, co już wcześniej istniało dla tej kategorii, teraz jako osobna,
     jawna ścieżka zamiast wspólnej puli z resztą.

  Wszystkie funkcje `_apply_forest_fire()` itd. przyjmują teraz
  `player: PlayerData` jako parametr zamiast same losować sobie gracza
  wewnątrz (`_players_with_X().pick_random()`) - gracza wybiera teraz
  WYŁĄCZNIE `_roll_single_player_events()`, więc te trzy funkcje
  (`_players_with_unburning_forest()`, `_players_with_undamaged_mining()`,
  `_players_with_agriculture()`) straciły rację bytu i zostały usunięte -
  eligibility sprawdza się teraz PER GRACZ (`_pick_unburning_forest_hex()
  != null` itd.), nie przez zbieranie listy WSZYSTKICH kwalifikujących
  się graczy z góry.

  **Przy okazji złapana realna luka w skrypcie weryfikującym**:
  `verify3.py` (heurystyka "nieużywany const/func/signal") miał
  zaszytą na sztywno listę plików do sprawdzenia z dużo wcześniejszego
  etapu sesji - `random_event_manager.gd`/`notifications_panel.gd`/
  `game_balance.gd`/`hex_data.gd` nigdy nie zostały do niej dodane, więc
  wszystkie poprzednie "czyste" przebiegi tego skryptu w tej sesji
  faktycznie w ogóle NIE sprawdzały tych plików. Odkryte przy tej zmianie,
  bo pierwsza wersja przepisanego kodu zostawiła prawdziwie martwą stałą
  (`SINGLE_PLAYER_EVENTS`, zdefiniowaną, ale nigdzie nieużywaną - logika
  eligibility per gracz nie potrzebowała już płaskiej listy) - lista
  plików w skrypcie zaktualizowana, martwa stała usunięta.

- **Powiadomienia per gracz + automatyczne otwarcie panelu** (na życzenie:
  "Informacje powinny pokazywać się tylko graczowi którego dotyczą - lub
  wszystkim jeśli dotyczą wszyskich. Po kliknięciu Zakończ rundę lub
  zmianie gracza powinno wyskakiwać okienko jeśli jakiś event cie
  dotyczy"). Poprzednia wersja panelu powiadomień miała jedną globalną
  listę i jeden globalny licznik nieprzeczytanych - każdy gracz widział
  KAŻDE wydarzenie (łącznie z np. Dotacją, którą dostał ktoś inny), a
  otwarcie panelu przez jednego gracza chowało licznik wszystkim.
  - `RandomEventManager.notifications` - każdy wpis niesie teraz
    `player_id`: konkretnego gracza dla wydarzeń "tylko dla 1 gracza",
    albo nową stałą `ALL_PLAYERS` (`-1`) dla Łagodnej zimy/Inspekcji
    środowiskowej/Market Crash (te same trzy, które już wcześniej były
    oznaczone jako "dla wszystkich" w liście z życzenia). Wiadomości o
    dopalaniu się/rozprzestrzenianiu pożaru (`_process_burning_fires()`)
    też dostały `player_id` - właściciela heksa, którego dotyczą (przy
    rozprzestrzenieniu na teren innego gracza: właściciel ŹRÓDŁA, ten
    drugi i tak dowie się, gdy jego własny heks zacznie tracić zasób).
  - "Nieprzeczytane" liczy się PER GRACZ (`_last_seen_index: Dictionary`,
    player_id -> ile pierwszych wpisów globalnej listy dany gracz już
    widział) zamiast jednym globalnym licznikiem - odczyt przez gracza A
    nie rusza stanu gracza B. `NotificationsPanel.open_panel()` przyjmuje
    teraz `player_id` i filtruje wyświetlaną listę
    (`RandomEventManager.get_notifications_for_player()`) do wpisów
    dotyczących TEGO gracza (własne + ALL_PLAYERS) - `game_map_controller.gd`
    przekazuje `active_player.player_id` zarówno przy ręcznym kliknięciu
    "i", jak i przy automatycznym otwarciu.
  - **Automatyczne wyskakiwanie panelu**: nowa
    `_maybe_popup_notifications()` w `game_map_controller.gd`, wołana na
    końcu `_on_round_ended()` (po "Zakończ rundę") i `_on_player_turn_started()`
    (po zmianie aktywnego gracza, w tym przy starcie gry - wtedy licznik
    jest zerowy, więc nic się nie otwiera) - sprawdza, czy TERAZ aktywny
    gracz ma choć jedno nieprzeczytane powiadomienie i jeśli tak, otwiera
    panel dokładnie tą samą ścieżką co ręczne kliknięcie "i"
    (`_on_info_button_pressed()`), więc oznaczenie-jako-przeczytane i
    odświeżenie licznika działają identycznie w obu przypadkach.

- **Losowe wydarzenia + panel powiadomień + budynki kupowane w pasku
  bocznym** (na życzenie: "Chcę abyś dodał random event który wydaża się
  napewno co 5 rund. Oraz jest szansa 5% w każdej rundzie na dodatkowy
  event" + lista 10 wydarzeń + "Dodaj też kropkę z literką i (zamiast
  kropki z kartą miasta - budynki powinno dać się kupić w istniejącym
  panelu po prawej)"). Pełny opis mechanizmu w sekcji "Wydarzenia losowe"
  wyżej. Kilka miejsc wymagało własnej interpretacji, bo lista z życzenia
  opisywała wydarzenia hasłowo, nie jako gotową specyfikację:
  - **"Kopalnia" nie istnieje jako osobny typ danych** - budynki na mapie
    mają tylko `Building.BuildingType` (RESOURCE_NODE/INDUSTRIAL/
    CITY_LANDMARK) i `produced_resource`, żadnego pola "czy to kopalnia".
    "Szkody górnicze"/"Strajk górniczy" potrzebowały konkretnej definicji
    - przyjęte: budynek RESOURCE_NODE produkujący GAS/COPPER/COAL/NICKEL/
      URANIUM (`RandomEventManager.MINING_RESOURCE_TYPES`), w odróżnieniu
      od rolnictwa (FOOD - osobny mechanizm sezonowy) i drewna (w ogóle
      nie pochodzi z budynku, tylko z ręcznego wycinania lasu suwakiem).
  - **"Turystyczny boom" nie ma się do czego dosłownie odnieść** - gra nie
    modeluje "miejsc turystycznych" jako osobnego typu heksa/budynku
    (konwerter KML rozpoznaje etykiety "atrakcja/UNESCO", ale świadomie
    NIE tworzy dla nich żadnego budynku - `map_data.gd`). Próba
    "skalowania premii liczbą pól turystycznych" i tak sprowadzałaby się
    do stałej wartości w praktyce (jedyny heks typu `CITY`, jaki gracz
    zwykle posiada, to jego własna stolica) - więc zamiast tego płaska,
    losowa premia (pieniądze + prestiż), tym samym wzorcem co Dotacja.
  - **"Nadużywanie lasów/obiektów chronionych"** (Inspekcja środowiskowa)
    potrzebowało DETEKOWALNEGO w danym momencie kryterium, nie historii
    zdarzeń (gra jej nie loguje) - przyjęte: gracz "nadużywa", jeśli
    WŁAŚNIE TERAZ posiada choć jeden las poniżej bezpiecznego progu
    (`GameBalance.FOREST_SAFE_THRESHOLD_PERCENT` + bonus ze skilli) LUB
    choć jedną zabudowaną strefę chronioną (`hex.is_protected() and
    hex.building != null` - dokładnie ta sama definicja "zniszczenia
    strefy chronionej", której już używa `GameManager.repair_building()`
    do naliczenia własnej, natychmiastowej kary). Sprawdzane dla
    WSZYSTKICH graczy na raz (nie losuje jednego, w odróżnieniu od reszty
    listy) - zgodnie z dosłownym brzmieniem życzenia ("Jeśli KTOŚ
    nadużywa... dla wszystkich graczy").
  - **Zdarzenia losowane tylko spośród aktualnie sensownych opcji** -
    zamiast losować "Pożar lasu" dla gracza bez żadnego lasu (co by nic
    nie zrobiło i wyglądało jak błąd), `RandomEventManager._roll_event()`
    filtruje pulę do wydarzeń, które akurat MAJĄ na kogo/co zadziałać -
    ten sam wzorzec co ukrywanie zakładek "5"/"15" na wykresie Rynku,
    gdy rund jeszcze za mało (patrz wpis niżej).
  - `Array.pick_random()` (nowa metoda w tej sesji) zweryfikowana wprost
    ze źródła silnika przed użyciem, tak jak reszta nowych wywołań API od
    czasu literówki `add_theme_style_override` (patrz wpis niżej).

- **Usunięty `RoundLabel` z nagłówka Panelu Rynku** (na życzenie: "You can
  remove round_label from the market") - numer rundy nadal widoczny w
  pasku górnym gry, był tu zwyczajnie zbędnym powtórzeniem.

- **Wybór zakresu wykresu ceny: 5 / 15 / wszystkie rundy** (na życzenie:
  "Chcę aby dało się zmieniać wykres - między ostatnimi 5 rundami, 15 a
  wszystkimi. (chyba że rundy są mniejsze od podanych przezmnie liczb)").
  `scenes/market_panel.gd`: trzy przełączalne przyciski (`range_5_button`/
  `range_15_button`/`range_all_button`, zwykłe `Button` z `toggle_mode =
  true` i wspólnym `ButtonGroup` - Godot sam pilnuje, że tylko jeden na raz
  jest wciśnięty, jak grupa radiowa), nad wykresem. Wybór (`_chart_window`)
  przekazywany wprost do `MarketManager.get_price_history(resource,
  last_n)` - "wszystkie" to `-1`, ta sama wartość, którą `get_price_history`
  już wcześniej rozumiał jako "bez limitu" (`last_n <= 0`), więc zero
  specjalnych przypadków przy wywołaniu.
  - **Warunek z nawiasu w życzeniu** ("chyba że rundy są mniejsze od
    podanych przeze mnie liczb") zrealizowany przez ukrywanie przycisków
    "5"/"15", gdy pełna historia danego surowca nie jest jeszcze od nich
    dłuższa (`_update_chart_range_buttons()`, licznik: `MarketManager.
    get_price_history(resource).size()` bez limitu) - pokazywanie zakładki
    "15", która akurat pokazałaby te same 4 rundy co "Wszystkie", byłoby
    mylące, nie prawdziwym wyborem. Domyślny wybór to "Wszystkie" (jedyny
    zawsze sensowny na starcie gry), nie "5" - unika potrzeby
    "przełączania z powrotem", gdyby akurat rund było jeszcze mniej niż 5.
    Ponieważ `MarketManager` przelicza WSZYSTKIE surowce co rundę razem,
    długość pełnej historii jest identyczna dla każdego z nich - więc
    zakładka, która raz się pojawiła (np. po przekroczeniu 5 rund), już
    nigdy potem się nie chowa, nawet przy przełączaniu między surowcami.
  - `main.tscn`: nowy wiersz `ChartRangeRow` nad `ChartArea`, nowy
    sub-resource `ButtonGroup_chart_range` - przyciski celowo korzystają
    wprost z globalnego stylu `Button`u z `ui_theme.tres` (złota obwódka
    na stanie `pressed`, już zdefiniowana tam dla WSZYSTKICH przycisków w
    grze), więc "aktywna" zakładka wygląda spójnie z resztą UI bez
    żadnego nowego StyleBoxa.
  - **Ostrożność po literówce w nazwie metody silnika** (poprzedni wpis) -
    każda nowa nazwa API Godota użyta w tej zmianie (`toggle_mode`,
    `button_pressed`, `button_group`, sygnał `pressed`, typ zasobu
    `ButtonGroup`) zweryfikowana wprost ze źródła silnika przed użyciem,
    nie tylko z pamięci.

- **Podpowiedź przy najechaniu na wykres ceny (cena + numer rundy)** (na
  życzenie: "Make it so when i hover my mouse on the price graph - I see
  the price and the round number"). `ui/price_chart_view.gd` - nowy
  `@export var end_round: int` (numer rundy ostatniego/najbardziej
  wysuniętego na prawo punktu; `market_panel.gd` ustawia go na
  `TurnManager.round_number`, ten sam numer co w nagłówku panelu), z
  którego numer rundy KAŻDEGO innego punktu liczy się przez odjęcie od
  końca (`values` samo w sobie nie wie, z której rundy pochodzi dany
  punkt). `_gui_input()` (wirtualna metoda `Control`a - nie osobny sygnał,
  skrypt jest właścicielem tego węzła) namierza najbliższy punkt po X przy
  każdym ruchu myszy nad wykresem, `mouse_entered`/`mouse_exited`
  pokazują/chowają całość. Rysowane w `_draw()` (pionowa prowadnica + kropka
  + mała etykieta "Runda X: Y.YY" przyklejona do kursora w poziomie,
  automatycznie przełączająca się pod punkt zamiast nad, gdy nie ma miejsca
  u góry) - celowo NIE przez natywny `tooltip_text` Godota, który
  odświeża się dopiero po opóźnieniu najechania, a nie przy każdym ruchu
  myszy.
  - Po poprzedniej literówce w nazwie metody silnika (`add_theme_style_
    override` zamiast `add_theme_stylebox_override`, patrz wpis niżej) - a
    skoro żaden skrypt weryfikujący w tej sesji nie sprawdza istnienia
    metod silnika Godota - wszystkie nowe wywołania API w tym miejscu
    (`get_theme_default_font()`, `Font.get_ascent()`, `draw_rect()`,
    `draw_line()`, `get_string_size()`, `roundi()`/`clampi()`,
    `_gui_input()`, `mouse_entered`/`mouse_exited`) zostały tym razem
    jawnie zweryfikowane co do nazwy i sygnatury wprost ze źródła silnika
    (`raw.githubusercontent.com/godotengine/godot/4.2/...` - te same
    reguły dostępu sieciowego, co przy pobieraniu czcionek, patrz sekcja
    "Wygląd UI" wyżej), zamiast polegać wyłącznie na pamięci.

- **Poprawka: `add_theme_style_override()` zamiast `add_theme_stylebox_override()`
  w podświetleniu aktywnej pigułki** (zgłoszenie: "row.add_theme_style_ovveride
  in (1220) causes a bug", po dopytaniu o dokładny komunikat: "Invalid call.
  nonexistent function 'add_theme_style_override' in base 'PanelContainer'.").
  Realna literówka w nazwie metody Godota 4 z poprzedniego wpisu (podświetlenie
  aktywnej pigułki surowca w pasku górnym) - właściwa metoda `Control`a do
  nadpisania `StyleBox`a to `add_theme_stylebox_override()`
  (`get_theme_stylebox()`, użyte w tym samym miejscu do odczytu domyślnego
  stylu, ma poprawną nazwę - stąd łatwo pomylić parę
  `add_theme_style_override`/`get_theme_stylebox` z niespójnym "style" vs
  "stylebox"). Naprawione w `game_map_controller.gd`
  (`_update_resource_pill_highlight()`). Żaden z trzech skryptów
  weryfikujących w tej sesji nie sprawdza istnienia wywoływanych metod
  silnika Godota (sprawdzają tylko strukturę własnego kodu/sceny) - tego
  typu literówka w nazwie API silnika wychodzi dopiero przy faktycznym
  uruchomieniu gry, nie przy statycznej weryfikacji.

- **Inny kolor zaznaczenia pola, pełne nazwy surowców, zawsze widoczna
  produkcja na rundę + 2 brakujące zasoby w pasku górnym** (na życzenie:
  "Zrób aby selectowanie terenu było innego koloru, oraz Zrób aby nie było
  skróconych nazw meteriałów, zrób też aby było widać ile dostaje się
  Materiałów na rundę w panelu na górze ekranu. Pamiętaj aby dodać do tego
  panelu 2 brakujące zasoby").
  - **Kolor zaznaczenia**: `SELECTED_OUTLINE_COLOR` w `hex_map_view.gd` był
    `Palette.GOLD_BRIGHT` - DOKŁADNIE ten sam kolor co `PREVIEW_ROUTE_COLOR`,
    więc zaznaczone pole leżące na podglądzie trasy było wizualnie
    nieodróżnialne od zwykłego pola na tej trasie. Nowa stała
    `Palette.SELECTION` (róż/magenta, `#FF4FB0`) - jedyny odcień w całej
    palecie, którego nie ma NIGDZIE indziej (każdy `TERRAIN_*`/
    `RESOURCE_DOT_*` to ciepły brąz/tan/złoto/zieleń/czerwień albo jeden z
    dwóch istniejących chłodnych niebiesko-zielonych - `TERRAIN_WATER`,
    `TERRAIN_PROTECTED_AREA`) - zaznaczenie nigdy nie ryzykuje wyglądać jak
    "ten teren/zasób akurat jest podświetlony", niezależnie od tego, jaki
    teren akurat zaznaczono.
  - **Pełne nazwy surowców** w pigułkach paska górnego (`main.tscn`) -
    `Drw/Żyw/Mie/Węg/Nik/Ura` → `Drewno/Żywność/Miedź/Węgiel/Nikiel/Uran`
    (Gaz był już pełną nazwą), te same literały co
    `HexData.RESOURCE_DISPLAY_NAMES` używane już w Panelu Rynku.
  - **2 brakujące zasoby (Nikiel, Uran) + zawsze widoczna produkcja na
    rundę**: `ResourceNickel`/`ResourceUranium` miały `visible = false` w
    `main.tscn`, a `game_map_controller.gd._update_stats_labels()`
    pokazywało je dopiero, gdy gracz miał już NIEZEROWY zapas
    (`resource_nickel_row.visible = nickel_amount > 0.0` itd.) - w
    praktyce, dopóki gracz faktycznie nie zdobył choć trochę niklu/uranu,
    te dwie pigułki były całkowicie niewidoczne, mimo że węzły od dawna
    istniały w scenie. To samo dotyczyło "+X" na rundę przy KAŻDYM
    surowcu (`resource_production_labels`) - `label.visible = production >
    0.0` chowało tę liczbę, dopóki gracz nie miał już działającego
    źródła danego surowca. Oba mechanizmy usunięte: wszystkie 7 pigułek i
    wszystkich 6 etykiet "+X" (bez Drewna - ono nie ma automatycznej
    produkcji na rundę, tylko ręczne wycinanie lasu suwakiem, więc etykieta
    zawsze pokazywałaby fałszywe "+0", patrz istniejący komentarz przy
    `resource_production_labels`) są teraz zawsze widoczne, nawet przy
    zerowym stanie/produkcji - cały pasek zasobów czyta się jednym
    rzutem oka, zamiast pigułek/liczb pojawiających się i znikających w
    trakcie gry. `resource_nickel_row`/`resource_uranium_row` (jedyne
    miejsca, które w ogóle odczytywały ten warunek) usunięte z
    `game_map_controller.gd` jako martwy kod - `resource_rows` (słownik
    używany już wcześniej do obsługi kliknięć/podświetlenia aktywnej
    pigułki Rynku) i tak trzyma referencję do tych samych węzłów.
  - Szersze pigułki (pełne nazwy + 2 dodatkowe zasoby) zmieściły się bez
    zmiany układu `ResourcesRow` - oszacowana szerokość wszystkich 7 pigułek
    (~850-970px przy foncie Nunito 11px) mieści się wygodnie w dostępnej
    szerokości paska górnego przy rozdzielczości bazowej 1600px, z dużym
    zapasem nawet gdyby to oszacowanie (bez żywego podglądu w edytorze
    Godota) było nieprecyzyjne.

- **Poprawka Panelu Rynku: wykres nie pokazywał ceny + bliższe
  dopasowanie do makiety** (na życzenie: "Zrób aby wykres pokazywał cenę,
  oraz zrób aby to bardziej przypominało ten plk html").
  - **Prawdziwa przyczyna pustego wykresu**: `ui/price_chart_view.gd`
    odmawiało rysowania czegokolwiek przy mniej niż 2 punktach danych
    (`if values.size() < 2: return`), a `MarketManager.price_history`
    zaczyna grę z DOKŁADNIE jednym punktem (cenę równowagi `p_eq`, ustawioną
    w `_ready()`) - kolejny punkt pojawia się dopiero po pierwszym
    `process_round_end()` (koniec Rundy 1). Efekt: otwarcie DOWOLNEJ
    strony rynku w Rundzie 1 (najbardziej oczywisty moment na sprawdzenie
    tej funkcji) pokazywało kompletnie pusty wykres - wyglądało jak błąd,
    a nie "za mało danych jeszcze". Naprawione przepisaniem `_draw()`: przy
    JEDNYM punkcie rysowana jest pozioma linia na środku wysokości (zamiast
    nic), a przy PŁASKIEJ historii (min == max, także z wieloma punktami -
    poprzedni kod przypinał ją wtedy do DOLNEJ krawędzi, co też wyglądało
    jak błąd/"cena zero") linia też centruje się w pionie zamiast lądować
    na krawędzi.
  - **Panel był wyraźnie wyższy niż jego treść** - makieta ma karcianą
    ramkę BEZ ustalonej wysokości (CSS: dopasowuje się do treści), a
    `Background` w `main.tscn` miał ręcznie zgadniętą, stałą wysokość
    (470px), zostawiającą ~150-170px pustego miejsca pod wierszem
    Sprzedaży. Naprawione NIE drugim zgadywaniem, tylko odczytem
    faktycznego `background.get_combined_minimum_size()` z Godota (ten sam
    mechanizm, którego `ui/unit_card.gd` już używa do własnego
    dopasowania rozmiaru) po każdym `_refresh()` - `market_panel.gd`,
    funkcja `_fit_height_to_content()`. Szerokość panelu zostaje
    nietknięta (ustalona przez szerokość wykresu, jak w makiecie), zmienia
    się tylko wysokość - dzięki temu przycisk zamknięcia (ustalony
    względem PRAWEJ krawędzi, która się nie rusza) nie wymagał żadnej
    poprawki pozycji.
  - Wysokość obszaru wykresu (`ChartArea`) zmieniona z 90 na 72px, dokładnie
    jak `viewBox="0 0 400 72"` w `#mChart` z makiety.
  - **Dodane brakujące podświetlenie aktywnej pigułki surowca** - makieta
    ma `.resource.active { border-color: gold-bright }` (pigułka surowca,
    którego strona rynku jest akurat otwarta, dostaje złotą obwódkę), czego
    wcześniejsza implementacja w ogóle nie miała. `game_map_controller.gd`:
    nowy `_active_market_resource` + `_update_resource_pill_highlight()`,
    podpięte pod otwarcie strony rynku (`_on_resource_row_gui_input`) i pod
    nowo podłączony `market_panel.closed` (wcześniej w ogóle niepodłączony
    do niczego - podświetlenie czyści się dopiero teraz, gdy panel się
    zamyka). Styl podświetlenia to `StyleBoxFlat_pill_bg` (tej samej,
    współdzielonej przez wszystkie pigułki) zduplikowany w skrypcie z
    podmienioną obwódką na `Palette.GOLD_BRIGHT` - nie osobny sub-resource
    w `main.tscn`, bo to czysta pochodna istniejącego stylu. Cache'owanie
    ORYGINALNEGO stylu przed zduplikowaniem było konieczne: wyłączanie
    podświetlenia przez `remove_theme_style_override("panel")` cofnęłoby
    też ten sam, jedyny override zadeklarowany w `main.tscn` (to nie jest
    osobna "wartość domyślna" w Godocie - `theme_override_styles/panel` w
    `.tscn` to DOKŁADNIE ten sam mechanizm co
    `add_theme_style_override()`), więc zamiast tego wyłączenie jawnie
    przywraca zapamiętany oryginalny StyleBox.

- **Druga, kompletna restylizacja UI ("drewno/BTD6") wg
  `Instrukcje_Restylizacji_UI_Godot_2.md` + `UI_Gry_Makieta_11.html`** (na
  życzenie: "Zaimplementuj to do gry"). Dokument sam siebie opisuje jako
  pełne przepisanie poprzedniej restylizacji ("Traktuj ten dokument jako
  jedyne aktualne źródło prawdy, nie jako diff") - w praktyce oznaczało to
  wymianę CAŁEGO języka wizualnego (paleta pergamin/miedź/mosiądz + Fraunces
  i IBM Plex Sans → ciemne drewniane panele, tan/krem, złoto/zieleń/
  czerwień, Nunito), nie tylko poprawki. Pełny opis nowego wyglądu w sekcji
  "Wygląd UI - restylizacja wg makiety" wyżej. Najważniejsze punkty:
  - **Nunito zamiast IBM Plex Sans** - ta sama sytuacja co poprzednio z IBM
    Plex Sans/Fraunces: `fonts.google.com` zablokowany, mirror na GitHubie
    (`raw.githubusercontent.com/google/fonts/main/ofl/nunito/`) publikuje
    TYLKO zmienny plik `.ttf` (żadnych osobnych plików per grubość), mimo że
    dokument specyfikacji zakłada gotowe pliki 600/700 - rozwiązane tak samo
    jak poprzednio: jeden zmienny plik + zasoby `FontVariation` per grubość.
  - **Zaokrąglone rogi heksagonów** - makieta pokazuje heksagony z
    zaokrąglonymi (nie ostrymi) wierzchołkami. Współczynnik zaokrąglenia
    wyprowadzony ręcznie z podanej w specyfikacji ścieżki SVG i
    zweryfikowany liczbowo (pełne wyprowadzenie w sekcji "Wygląd UI"
    wyżej, przy opisie `ui/hex_shape.gd`) - `HexShape.round_corners()` jest
    współdzielona przez ikonki UI ORAZ prawdziwe heksy mapy
    (`hex_map_view.gd`), więc oba miejsca rysują identycznie zaokrąglone
    kształty bez duplikowania matematyki.
  - **Odkrycie architektoniczne: `PanelContainer` (jak każdy `Container`)
    wymusza jednakowy rozmiar/pozycję na WSZYSTKICH swoich bezpośrednich
    dzieciach** - co koliduje z bezwzględnie pozycjonowanym przyciskiem
    zamknięcia w rogu panelu (makieta: `.cancel-x { position: absolute }`).
    Karta ludzika (`ui/unit_card.gd`) naprawdę na to trafia (żyje wewnątrz
    zwykłego drzewa Control głównego UI) - jej korzeń zmieniony na zwykły
    `Control` z osobnym dzieckiem `Background` (PanelContainer, treść) i
    niezależnym rodzeństwem `CloseButton`. Panel Rynku
    (`scenes/market_panel.gd`) NIE ma tego problemu wcale - jest
    samodzielnym `CanvasLayer` (jak `CityCardPanel`/`SkillTreePanel`), a
    `CanvasLayer` nigdy nie wymusza układu dzieci - podczas przepisywania
    skryptu omyłkowo uogólniono jednak poprawkę z Karty ludzika i
    zadeklarowano `extends Control` zamiast `extends CanvasLayer`, mimo że
    węzeł w `main.tscn` cały czas był (poprawnie) typu `CanvasLayer` - taki
    niezgodny skrypt Godot odrzuciłby przy starcie gry. Złapane manualnym
    przeglądem (żaden z trzech skryptów weryfikujących w tej sesji nie
    sprawdza zgodności typu węzła ze `extends` skryptu), naprawione
    przywróceniem `extends CanvasLayer` - reszta pliku nie wymagała zmian,
    bo nic w nim nie używało właściwości specyficznych dla `Control`.
    Pełne wyjaśnienie różnicy między oboma panelami w sekcji "Wygląd UI"
    wyżej.
  - **X na Karcie ludzika teraz zamyka kartę, a nie anuluje trasę** (zmiana
    znaczenia wprost ze specyfikacji: "X zamyka kartę, nie anuluje trasę").
    Zamknięcie odznacza jednostkę, co i tak już czyściło niezatwierdzony
    podgląd trasy jako efekt uboczny `_set_selected_unit(null)` - więc X
    nadal "anuluje" niezatwierdzony podgląd, tyle że przy okazji zamknięcia
    karty. Anulowanie ZATWIERDZONEJ, trwającej trasy to inna czynność, o
    której specyfikacja w ogóle nie wspomina (nowy projekt karty pokazuje
    tylko linki "Zaanektuj"/"Anektuj napotkane pola") - zamiast po cichu
    usunąć działającą funkcję "odblokuj się", zachowana jako osobny,
    warunkowy link `cancel_route_link` ("Anuluj trasę"), widoczny TYLKO
    gdy jednostka ma zatwierdzoną, niedokończoną trasę - świadoma decyzja,
    nie przeoczenie.
  - **Panel Rynku stracił osobny obszar komunikatu błędu** (dawny
    `LimitLabel`/komunikat "przekroczono limit") - suwak ilości (`HSlider`)
    ma teraz `max_value` ustawione na cały limit na rundę, więc
    STRUKTURALNIE nie da się nim wybrać ilości większej niż limit (w
    przeciwieństwie do poprzedniego `SpinBox`, w którym dało się wpisać
    liczbę spoza dostępnego zakresu). Przyciski Kup/Sprzedaj same się
    wyłączają, gdy bieżąca ilość nie jest akurat dostępna/opłacalna -
    zapobieganie błędowi zamiast komunikatu o błędzie, zgodnie z
    minimalizmem samej makiety.
  - Cała reszta zmian (paleta, motyw, TopBar, Sidebar) to bezpośrednie,
    mechaniczne przełożenie nowej makiety na kolory/style/układ węzłów -
    bez dodatkowych decyzji projektowych wartych osobnego wpisu.

- **Rynek surowców z symulowaną ceną, kupnem i sprzedażą** (na podstawie
  przesłanego dokumentu "Model Ekonomii Rynku" + życzenia: "Chcę aby dało
  się kliknąć tam gdzie wyświetlany jest zasób aby otworzyć stronę rynku
  tego zasobu - widać na niej wykres ceny w ostatnich rundach oraz jest
  możliwość kupna i sprzedaży"). Pełny opis w sekcji "Rynek surowców" wyżej.
  Jedna decyzja wymagała dopytania użytkownika wprost (nie dała się
  wywnioskować z dokumentu ani rozsądnie zgadnąć - zbyt duży, kosztowny do
  cofnięcia wpływ na model danych): dokument zakłada wspólną walutę do
  wyceny KAŻDEGO surowca, a gra wcześniej nie miała żadnej (tylko same
  surowce + Prestiż, który już znaczy co innego - reputację). Zapytany,
  użytkownik wybrał nową, osobną walutę "Pieniądze" (`PlayerData.money`,
  start: 200) zamiast przeciążania Prestiżu drugim znaczeniem albo
  czystego barteru surowiec-za-surowiec (ten ostatni wymagałby wymyślenia
  kursu wymiany nieopisanego w dokumencie, zamiast niezależnej ceny każdego
  surowca, jak w oryginalnym wzorze).

- **Poprawka regresji z restylizacji UI: nie dało się poruszać po mapie**
  (zgłoszenie: "Nie mogę poruszać się po mapie"). Przyczyna: nowy węzeł
  `UI/Root` (zwykły `Control`, rozciągnięty na cały ekran kotwiczeniem
  `anchor_right/anchor_bottom = 1.0`, żeby pomieścić pasek górny/boczny/
  informacyjny) miał domyślny `mouse_filter = STOP` - Godot Controls
  domyślnie POCHŁANIAJĄ zdarzenia myszy nad swoim prostokątem, nawet gdy nie
  mają żadnej widocznej treści w danym miejscu. Ponieważ zarówno klikanie
  heksów (`hex_map_view.gd`, `_unhandled_input`), jak i przesuwanie/zoom
  kamery (`camera_controller.gd`, też `_unhandled_input`) reagują na
  zdarzenia myszy DOPIERO gdy żaden Control ich wcześniej nie przechwycił -
  cały ekran (łącznie z pustym obszarem mapy) niewidzialnie blokował ruch i
  kamerę. Naprawione ustawieniem `mouse_filter = 2` (IGNORE) na `UI/Root` -
  jego dzieci (`TopBar`/`Sidebar`/`InfoBar`/`HexInfoPanel`), które FAKTYCZNIE
  muszą przechwytywać kliknięcia (przyciski, suwak), mają własne,
  niezmienione filtry i nadal działają normalnie - `mouse_filter` każdego
  węzła jest oceniane niezależnie od filtra rodzica.
- **Odznaka numeru rundy (i każdy inny heksagon w UI) jest teraz zawsze
  FOREMNY** (na życzenie: "zrób aby 6-kąt na którym pokazana jest która
  jest runda był zawsze foremny"). `HexShape.hex_points()` wcześniej po
  prostu skalował procentowe współrzędne z CSS `clip-path` makiety
  (`polygon(25% 3%, 75% 3%, ...)`) do dowolnego rozmiaru węzła - co daje
  foremny heksagon TYLKO dla jednych konkretnych proporcji pudełka (tych,
  które miała makieta), a rozciągnięty/spłaszczony heksagon dla każdych
  innych (np. gdy kontener przydzieli inny rozmiar niż zakładano). Teraz
  liczy prawdziwie regularny heksagon "flat-top" (promień = odległość
  środek-wierzchołek, szerokość = 2×promień, wysokość = promień×√3) wpisany
  i wyśrodkowany w dostępnym prostokącie - promień to
  `min(szerokość/2, wysokość/√3)`, więc proporcje samego pudełka są już
  bez znaczenia dla kształtu. Ta sama matematyka co `HexGridUtils`
  (współdzielona stała `HexGridUtils.SQRT3`), tylko bez korekty
  `GEO_SCALE_X/Y` (specyficznej dla projekcji mapy Polski, nie dotyczy
  ikon UI). Naprawia to WSZYSTKIE heksagony w UI naraz (odznaka rundy,
  piny punktów ruchu, ikonki budynków, uchwyt suwaka), nie tylko ten
  jeden zgłoszony - to jedna, centralna funkcja używana wszędzie.
- **UI używa teraz tylko jednej rodziny czcionek** (na życzenie: "zrób też
  aby używać tylko 1 czcionki") - patrz zaktualizowany opis w sekcji
  "Wygląd UI - restylizacja wg makiety" wyżej. Fraunces całkowicie usunięty
  (pliki `.ttf`, `ext_resource`/`sub_resource` w `main.tscn`, licencja OFL),
  wszystkie miejsca, które go używały, przełączone na odpowiednią grubość
  IBM Plex Sans (500/600/700, bez kursywy - kursywę też pominięto, żeby
  trzymać się jak najbliżej dosłownego "1 czcionki").

- **Restylizacja UI ekranu rozgrywki wg dostarczonej makiety** (na podstawie
  przesłanej specyfikacji "Instrukcje: restylizacja UI w Godot 4.2.2" oraz,
  po prośbie o doprecyzowanie, samego pliku `UI_Gry_Makieta.html`). Cały
  węzeł `UI` w `scenes/main.tscn` przebudowany od zera - patrz sekcja
  "Wygląd UI - restylizacja wg makiety" wyżej po pełny opis nowych plików
  (`theme/palette.gd`, `ui/hex_shape.gd`, `ui/two_tone_track.gd`,
  `ui/unit_card.gd`) i układu. Kilka miejsc, w których makieta była
  niejednoznaczna albo niepełna, wymagało własnej decyzji projektowej -
  zapisane tu, żeby było wiadomo, że to świadomy wybór, nie przeoczenie:
  - Makieta w ogóle nie pokazuje przycisku uruchamiającego samo wycinanie
    drewna (`.harvest-block` w HTML-u ma tylko suwak, bez przycisku
    akcji) - dodany `HarvestButton` pod suwakiem (zwykły przycisk, styl
    "ghost" jak reszta akcji w pasku bocznym), bo bez niego funkcja
    wycinki byłaby w ogóle niedostępna z UI.
  - Makieta nie pokazuje żadnego panelu z informacją o zaznaczonym/najechanym
    polu (stary `hex_info_label` z `ActionPanel`) - dodany nowy, pływający
    `HexInfoPanel` w stylu pergaminu, koło prawego górnego rogu mapy (nie
    zachodzi na pasek boczny), żeby ta informacja nie zniknęła z gry.
  - Makieta pokazuje krótką, statyczną listę budynków Karty Miasta w pasku
    bocznym BEZ żadnego przycisku odblokowania i bez sposobu na otwarcie
    pełnej Karty Miasta - zaimplementowane jako podgląd tylko do odczytu
    (ikona + nazwa + wartość prestiżu, kolorowane wg stanu
    zablokowany/odblokowany), z osobnym, małym linkiem "Pełna karta →" w
    nagłówku bloku, który otwiera dotychczasowy, w pełni interaktywny modal
    `CityCardPanel` (tam odblokowywanie nadal działa jak wcześniej) -
    zachowuje 100% dotychczasowej funkcjonalności, nie tylko wizualnie
    naśladuje makietę.
  - `AutoAnnexCheckBox` (przełącznik "Anektuj napotkane pola") zamieniony z
    `CheckBox` na zwykły `Button` z `toggle_mode = true` i ikoną-heksagonem
    zamienianą w locie między kolorem `brass` (włączone) a przygaszonym
    `rule_dim` (wyłączone) - identyczne zachowanie (`button_pressed`,
    sygnał `toggled`), ale stylistycznie spójne z resztą "linków" na Karcie
    ludzika (które też mają mały heksagon-znacznik obok tekstu w makiecie).
  - Diagonalny wzór teksturowanego tła mapy (`.map::before` w CSS) pominięty
    - czysto kosmetyczny detal, niewart ryzyka wdrażania bez możliwości
    podglądu na żywo w edytorze Godota (środowisko deweloperskie nie ma
    dostępu do uruchomionego edytora - cała weryfikacja szła przez statyczną
    analizę plików `.gd`/`.tscn`, nie przez faktyczne renderowanie). Samo
    tło mapy DOSTAŁO właściwy kolor (`--bg-map` z makiety) przez
    `rendering/environment/defaults/default_clear_color` w `project.godot`.
  - Fonty (Fraunces, IBM Plex Sans) pobrane bezpośrednio z oficjalnego
    mirrora Google Fonts na GitHubie (`raw.githubusercontent.com`) zamiast z
    `fonts.google.com`, który jest zablokowany polityką sieciową tego
    środowiska. Obie rodziny okazały się być dostępne WYŁĄCZNIE jako fonty
    zmienne (variable fonts) - bez osobnych plików na każdą grubość, jak
    zakładała specyfikacja - więc konkretne grubości są wybierane przez
    zasoby `FontVariation` (`variation_opentype`) zamiast osobnych plików
    `.ttf`.

- **Kara prestiżowa za wycinkę lasu liczona od WYNIKOWEGO poziomu zasobu, nie
  od wielkości pojedynczego cięcia** (update, na życzenie: "Chcę aby gracz
  tracił prestiż za każdym razem jak ścina drewno i jego poziom zasobu po
  ścięciu jest mniejszy niż 60% a nie kiedy zcina 60% tego co jest").
  Wcześniej `harvest_forest()` porównywało `harvest_percent` (jaki % z
  AKTUALNEGO poziomu gracz zdecydował się ściąć w tej jednej akcji) wprost do
  `FOREST_SAFE_THRESHOLD_PERCENT` (60%) - więc ścięcie np. 50% zawsze
  liczyło się jako "bezpieczne", nawet jeśli zostawiało pole głęboko
  wyeksploatowane (np. 100% -> 50%, albo 55% -> 27,5%), bo 50 < 60. To myliło
  "jak duży kęs wziąłeś w tej turze" z "czy las jest teraz w zdrowym stanie" -
  dwa różne pytania, a tylko to drugie faktycznie oddaje sens
  "zrównoważonego wydobycia" (sekcja 6.1 GDD). Teraz kara nalicza się, gdy
  faktyczne cięcie (`wood_gained > 0`) zostawia `hex.resource_level` PONIŻEJ
  progu, niezależnie od tego, ile % aktualnego zapasu to było - `shortfall =
  safe_threshold - hex.resource_level` (zamiast dawnego `harvest_percent -
  safe_threshold`), więc i próg wyzwolenia kary, i jej wysokość
  (`FOREST_OVERHARVEST_PENALTY_PER_PERCENT` na punkt procentowy) są teraz
  liczone z tej samej, jednej wielkości - ile procent PONIŻEJ bezpiecznego
  poziomu ląduje pole po ścięciu. Zero-procentowe "ścięcie" (suwak na 0%,
  `wood_gained == 0`) nigdy nie karze, nawet jeśli pole jest już wcześniej
  wyeksploatowane poniżej progu - kara jest za AKT ścinania w złym stanie
  pola, nie za samo posiadanie wyeksploatowanego lasu. Komunikat w UI
  (`_on_harvest_pressed()`) i scenariusz w `main_test.gd` (który wcześniej
  demonstrował dokładnie ten błędny przypadek - "50% to bezpieczne, 90% to
  za dużo" - bez sprawdzania wynikowego poziomu) zaktualizowane pod nową
  regułę.
- **Pory roku, wyliczane z numeru rundy, zmieniają wydajność rolnictwa**
  (nowość, na życzenie: "Dodaj pory roku które będą równe: #Rundy mod 4.
  (Zmienia to jak działa rolnictwo)"). Życzenie podawało wprost FORMUŁĘ (pora
  roku = numer rundy mod 4), ale nie mechanikę - "dobry wzór" na to, jak
  dokładnie ma to zmieniać rolnictwo, trzeba było zaprojektować samodzielnie
  (podobnie jak przy formule na przejęcie terenu w sekcji 5 GDD).
  Zaprojektowane jako **czysty mnożnik sezonowy na dochód z pól rolniczych**
  (×0 zimą / ×0,5 wiosną / ×1 latem / ×2 jesienią - klasyczny cykl
  zasiew→wzrost→żniwa→ugór), bo to jedyny istniejący mechanizm rolnictwa w
  grze (pola rolnicze już dają `FOOD` jako zwykły budynek surowcowy, sekcja 6
  GDD) - nie dodawano nowego systemu (np. zapasu/regeneracji jak przy lesie),
  żeby nie rozdymać zakresu życzenia. `GameBalance.Season` (enum
  `WINTER/SPRING/SUMMER/AUTUMN`, wartości 0-3) + `SEASON_FOOD_MULTIPLIER`
  (Dictionary keyed po sezonie) - ten sam wzorzec co `MOVEMENT_COST` w
  `hex_data.gd` czy `SEASON_FOOD_MULTIPLIER` obok. `TurnManager.get_current_season()`
  liczy sezon NA ŻĄDANIE z `round_number % 4` (bez osobnego pola stanu - nie
  ma jak się rozjechać z faktyczną rundą), z celowo dobraną kolejnością
  enuma (`WINTER = 0`), żeby runda 1 (start gry) wypadała na Wiosnę. Typ
  zwracany to zwykły `int`, nie sam typ enuma - w tym środowisku nie da się
  uruchomić edytora Godota, żeby zweryfikować kompilację `int % int` jako
  `-> EnumType` (niepewna semantyka `as EnumType` dla enumów
  zdefiniowanych w innej klasie), a zwykły `int` zachowuje się identycznie
  wszędzie, gdzie sezon jest używany (klucz do Dictionary, wypisywany
  liczbą) - bezpieczniejszy wybór bez żadnej różnicy funkcjonalnej.
  `TurnManager._process_resource_income()` mnoży `BUILDING_RESOURCE_INCOME_PER_TURN`
  przez `SEASON_FOOD_MULTIPLIER[season]` TYLKO dla pól z `HexData.is_agricultural()`
  (nowa metoda, ten sam wzorzec co `is_forest()`/`is_protected()`) - reszta
  budynków (przemysł, surowce strategiczne) dochodzi bez zmian, sezon
  celowo dotyczy wyłącznie rolnictwa, zgodnie z życzeniem. Używana jest pora
  roku KOŃCZĄCEJ SIĘ rundy (przeliczenie dochodu w `end_round()` zachodzi
  PRZED inkrementacją `round_number`), nie nowej - żniwa należą do rundy,
  która się właśnie skończyła. Pora roku pokazana w UI (etykieta
  prestiżu/rundy w `game_map_controller._update_stats_labels()` i komunikat
  po `_on_round_ended()`) - mnożnik 0×-2× jest na tyle znaczący dla
  rozgrywki (planowanie zapasów przed zimą, żniwa jesienią), że gracz musi
  go widzieć, żeby móc się do niego dostosować. `main_test.gd` dostał krótki
  test dymny cyklu sezonów (5 rund, sprawdza że wzór się powtarza co 4 rundy
  i że runda 1 to Wiosna) - umieszczony na samym początku testu, przed
  jakąkolwiek rejestracją gracza/aneksacją, żeby nie zależał od stanu
  ustawionego przez resztę scenariusza testowego.
- **`Ludzik` -> `Unit`; kod ogólnie po angielsku** (nowość - na życzenie:
  "w kodzie ludzik nie ma być zapisywane jako ludzik tylko unit, ogólnie
  staraj się aby było po angielsku"). Zakres: identyfikatory w kodzie
  (nazwy klas/plików/zmiennych/funkcji/węzłów sceny) oraz komentarze -
  angielski; tekst widoczny GRACZOWI (etykiety UI, przyciski, komunikaty w
  `info_label` itd.) zostaje po polsku, bo to język samej gry.
  - Plik `scenes/ludzik.gd` -> `scenes/unit.gd`, `class_name Ludzik` ->
    `class_name Unit`, węzeł sceny `$Ludzik` w `main.tscn` -> `$Unit`.
  - Wszystkie identyfikatory w kodzie: `player_ludziks` -> `player_units`,
    `selected_ludzik` -> `selected_unit`, `preview_route_ludzik` ->
    `preview_route_unit`, `_ludzik_at()` -> `_unit_at()`,
    `_find_own_ludzik_at()` -> `_find_own_unit_at()`,
    `_configure_ludzik()` -> `_configure_unit()`,
    `_recruit_extra_ludzik()` -> `_recruit_extra_unit()`,
    `_refresh_ludzik_action_ui()` -> `_refresh_unit_action_ui()`,
    `_update_ludzik_visibility()` -> `_update_unit_visibility()`,
    `_primary_ludzik_for()` -> `_primary_unit_for()`,
    `_set_selected_ludzik()` -> `_set_selected_unit()`,
    `GameBalance.LUDZIK_*` -> `GameBalance.UNIT_*`,
    `SkillData.EffectType.EXTRA_LUDZIK` -> `EXTRA_UNIT` (oraz skill id
    `"extra_ludzik"` -> `"extra_unit"` w `skill_tree_data.gd` - to
    wewnętrzny klucz, nigdy niepokazywany graczowi, w odróżnieniu od
    widocznej nazwy skilla "Drugi ludzik", która zostaje po polsku).
  - Komentarze przetłumaczone na angielski we wszystkich plikach, które i
    tak wymagały dotknięcia przy tej zmianie (`game_map_controller.gd`,
    `unit.gd`, `game_manager.gd`, `turn_manager.gd`, `hex_map_view.gd`,
    `hex_pathfinder.gd`, `game_balance.gd`, `skill_tree_data.gd`,
    `skill_data.gd`, `player_data.gd`, `player_setup.gd`,
    `skill_node_dot.gd`, `main_test.gd`) - w tym diagnostyczne `print()` w
    `main_test.gd` (scena testowa dla developera, nigdy nieuruchamiana przez
    gracza, więc traktowana jak komentarz/log, nie tekst gry). Pliki BEZ
    żadnego odwołania do "ludzik" (np. `hex_data.gd`, `hex_grid_utils.gd`,
    `city_buildings_data.gd`, `skill_tree_panel.gd`) pozostały nietknięte -
    tłumaczenie całego README/reszty komentarzy w projekcie to osobne,
    znacznie większe zadanie, o które nikt nie prosił.
  - README: zaktualizowane wszystkie odwołania do faktycznych symboli kodu
    (nazwy klas/funkcji/zmiennych/plików/węzłów w znacznikach \`kod\`), np.
    \`player_ludziks\` -> \`player_units\`, \`Array[Ludzik]\` ->
    \`Array[Unit]\`, \`scenes/ludzik.gd\` -> \`scenes/unit.gd\`. Reszta
    polskiej prozy (opis mechanik dla czytelnika, np. panel "Trasa ludzika")
    zostaje bez zmian - to opis TREŚCI gry po polsku, nie odwołanie do kodu.
- **Przegląd i porządki w całym kodzie** (nowość - czysto techniczny przegląd
  jakości, bez zmian w rozgrywce). Cały `godot_project/` (24 pliki `.gd`)
  przejrzany pod kątem duplikacji, martwego kodu i drobnych niespójności:
  - **Mgła wojny jako enum, nie magiczne stringi** - `HexData.FogState`
    (`UNEXPLORED`/`SEEN`/`ANNEXED`) zastępuje dotychczasowe porównania do
    stringów `"unexplored"`/`"seen"`/`"annexed"` rozsiane po
    `game_map_controller.gd`, `hex_map_view.gd` i `game_manager.gd` - ten sam
    wzorzec co `HexData.TerrainType`/`ResourceType`, chroni przed literówką w
    stringu, której kompilator by nie złapał.
  - **Usunięta duplikacja opisu pola** - `_on_hex_hovered()` (dymek) i
    `_refresh_action_panel()` (panel po lewej) budowały niemal identyczny
    tekst dla poziomów SEEN/ANNEXED; wspólna logika przeniesiona do
    `_describe_seen_hex()`/`_describe_owner()`/`_describe_building()`.
    Identyczna funkcja `_format_costs()` (formatowanie słownika kosztów
    zasobów) istniała osobno w `city_card_panel.gd` i `skill_tree_panel.gd` -
    przeniesiona na `HexData.format_resource_costs()` (bo to `HexData`
    właściciel `RESOURCE_DISPLAY_NAMES`, z którego korzysta).
  - **Usunięta duplikacja tworzenia Ludzika** - `_setup_players()` i
    `_recruit_extra_unit()` osobno powtarzały ten sam kod nadawania
    koloru/obrazka nowemu węzłowi Ludzik i ten sam fallback na brakujący
    heks startowy; wydzielone do `_configure_unit()`/`_resolve_start_hex()`.
  - **Wspólny ogon UI po akcji ludzika** - `_on_annex_pressed()` i
    `_on_takeover_pressed()` kończyły się (na każdej z czterech możliwych
    ścieżek: brak MP / sukces / porażka) tym samym trio
    `_update_mp_label()`/`_refresh_action_panel()`/`_refresh_route_panel()` -
    wydzielone do `_refresh_unit_action_ui()`.
  - **`city_buildings_data.gd` z 6 prawie identycznych funkcji na jedną
    tabelę** - `_wroclaw()`/`_szczecin()`/... plus `match` w
    `get_buildings()` zastąpione jedną stałą `CITY_BUILDINGS` (miasto ->
    lista wpisów) i jednym generycznym budowaniem `Building` z wpisu -
    dokładnie te same dane, łatwiej dodać/zmienić budynek albo przejrzeć
    wszystkie miasta naraz.
  - **Usunięty martwy kod**: `Building.can_afford()`/`get_required_amount()`
    (nigdy nie wywoływane - każde miejsce w kodzie i tak woła
    `player.can_afford(x.required_resources)` wprost) oraz sygnały
    `GameManager.prestige_changed`/`hex_ownership_changed` (emitowane, ale
    bez ani jednego `.connect()` w całym projekcie - UI i tak odświeża się
    przez bezpośrednie wywołania `_update_stats_labels()`/`_refresh_map_view()`
    po każdej akcji, nie przez subskrypcję tych sygnałów).
  - **Idiomatyczne funkcje Godota 4** - `int(round(x))` -> `roundi(x)`,
    `int(floor(x))` -> `floori(x)`, `max()`/`min()` na wartościach
    całkowitych/zmiennoprzecinkowych -> `maxi()`/`mini()`/`maxf()` (unikanie
    ogólnego, wolniejszego dopasowania typu Variant przez `max()`/`min()`,
    kiedy typ jest znany z góry - ten sam wzorzec, który reszta kodu już
    stosowała gdzie indziej).
  - **Naprawiony błąd w komentarzu** - `MapData.get_neighbors()` opisywał
    siatkę jako "offset odd-r (pointy-top)", mimo że cały projekt
    (hex_grid_utils.gd, ta sekcja README) konsekwentnie używa "flat-top,
    offset even-q" - stary, mylący komentarz z wcześniejszej iteracji.
  - Zweryfikowane skryptem: brak nieużywanych funkcji/stałych/sygnałów w
    całym projekcie po powyższych zmianach (grep po każdym zdefiniowanym
    identyfikatorze, licząc wystąpienia poza definicją).
- **Poprawki znikania/przypinania okienka szczegółów skilla** (dwie
  powiązane naprawy błędów w `skill_tree_panel.gd`):
  1. **Okienko znikało, zanim mysz zdążyła do niego dojechać.** Ruch myszką
     z węzła (hover, jeszcze nieprzypięte) w stronę okienka - np. żeby
     kliknąć "Odblokuj" - generuje `mouse_exited` węzła i `mouse_entered`
     okienka jako osobne zdarzenia, między którymi realnie mija czas
     ruchu myszką. `_schedule_hide_check()` czekała tylko JEDNĄ KLATKĘ przed
     sprawdzeniem, czy schować okienko - to wystarczało na zbieg dwóch
     zdarzeń w tym samym momencie, ale nie na dłuższy ruch myszką przez
     ewentualną przerwę między obszarem węzła i okienka, więc okienko
     potrafiło zniknąć, zanim kursor faktycznie dotarł do przycisku. Zmiana:
     `await get_tree().process_frame` -> `await get_tree().create_timer(
     HOVER_HIDE_DELAY_SEC).timeout` (nowa stała, 0.35s) - prawdziwe opóźnienie
     w sekundach zamiast jednej klatki. Stan (`_pinned`/`_hovered_skill`/
     `_popup_hovered`) jest i tak sprawdzany DOPIERO po odczekaniu, więc jeśli
     mysz w międzyczasie zdążyła dotrzeć do węzła/okienka, odczyt to wykryje
     i okienko zostanie - nie trzeba dodatkowo anulować wcześniej
     zaplanowanych sprawdzeń przy każdym nowym hoverze.
  2. **Pierwszy klik na węzeł, którego okienko właśnie pokazał hover, od
     razu je zamykał** (zamiast przypinać) - `_on_dot_clicked()` sprawdzał
     tylko `_shown_skill == skill`, co jest PRAWDĄ już od samego hovera
     (`_on_dot_hovered()` ustawia `_shown_skill` przez `_show_popup_for()`),
     więc "pierwszy" klik zachowywał się jak przełącznik "drugiego" kliku i
     zamykał okienko, zamiast je przypiąć. Naprawione dodaniem warunku
     `_pinned` do sprawdzenia: `if _pinned and _shown_skill == skill` -
     zamyka TYLKO drugi klik z rzędu na już PRZYPIĘTY węzeł; pierwszy klik
     na węzeł pokazany tylko z hovera teraz poprawnie przypina okienko
     (`_pinned = true`), więc odjazd myszką gdzie indziej już go nie chowa.
- **Okienko szczegółów skilla trzyma pozycję/skalę względem drzewka przy
  pan/zoom** (nowość). Wcześniej `SkillPopup` był sąsiadem `GraphContent`
  wewnątrz `GraphArea` - jego pozycja liczyła się RAZ, w momencie pokazania
  (`get_global_rect()` węzła, zamieniane na lokalne współrzędne `GraphArea`),
  więc podczas przeciągania/zoomowania grafu (które przesuwa/skaluje tylko
  `GraphContent`) okienko zostawało na starym miejscu, "odklejając się" od
  swojego węzła. Naprawione przez przeniesienie `SkillPopup` w
  `scenes/main.tscn` tak, żeby był DZIECKIEM `GraphContent`, dokładnie jak
  same węzły - automatycznie dziedziczy wtedy `position`/`scale` grafu bez
  żadnego dodatkowego kodu przy evencie pan/zoom. `_position_popup_near()`
  w `skill_tree_panel.gd` mogła się dzięki temu znacznie uprościć: zamiast
  konwersji global→local przez odwróconą transformację (`_position_popup_near`
  liczyła to explicite od czasu naprawy błędu `to_local` na `Control`),
  liczy pozycję bezpośrednio w tych samych LOKALNYCH, nieprzeskalowanych
  współrzędnych `GraphContent`, co `dot.position` (`dot_center_local =
  dot.position + DOT_SIZE / 2.0`). Reparenting wymagał dwóch dodatkowych
  poprawek w `_refresh()` (które za każdym odświeżeniem niszczy i buduje
  węzły od zera): (1) pętla czyszcząca stare dzieci `GraphContent` musi
  jawnie POMIJAĆ `skill_popup` (inaczej `_refresh()` niszczyłoby też samo
  okienko, bo teraz jest jednym z jej dzieci); (2) po dobudowaniu nowych
  węzłów `skill_popup` jest przenoszone na koniec listy dzieci
  (`graph_content.move_child(skill_popup, -1)`), żeby zawsze rysowało się
  NAD nimi, a nie pod nimi (nowe węzły trafiają na koniec listy = rysowane
  później = domyślnie na wierzchu).
- **Dokładna liczba rund do celu; trasa przelicza się co rundę; można
  celować w pole zajęte przez przeciwnika** (nowość). Trzy powiązane zmiany
  w `game_map_controller.gd`:
  1. `_route_rounds_needed(cost, unit)` zastępuje dawne binarne "starczy w
     tej rundzie"/"potrwa kilka rund" dokładnym wyliczeniem: 1, jeśli
     `cost <= movement_points_current`, inaczej ta runda plus
     `ceil((cost - movement_points_current) / movement_points_max)` kolejnych
     pełnych rund - z poprawną polską odmianą liczebnika przez
     `_format_rounds()` ("1 rundę" / "2-4 rundy" / "5+ rund", z wyjątkiem
     11-14 zawsze "rund"). Użyte zarówno dla podglądu, jak i trasy w toku
     (`_remaining_route_cost()` - jak `_route_cost()`, ale bez pomijania
     indeksu 0, bo `Unit.queued_route` nie zawiera heksa startowego).
  2. `Unit.route_destination` to nowe pole trzymające PRAWDZIWY cel
     zatwierdzonej trasy, osobno od `queued_route` (praktyczna, aktualnie
     wykonywana ścieżka - może kończyć się wcześniej niż prawdziwy cel, patrz
     punkt 3). `_continue_all_queued_routes()` woła nowe `_recompute_route()`
     dla każdego ludzika z ustawionym `route_destination` PRZED próbą
     kontynuacji trasy każdej rundy - liczy ścieżkę na nowo aktualnymi
     blokadami (`_blocked_hexes_for()`), więc trasa reaguje na ruch
     przeciwnika (zablokowanie dotychczasowej ścieżki, odblokowanie
     wcześniej niedostępnego celu) automatycznie, bez ponownego klikania.
  3. Nowe `_find_path_toward(from, target, blocked)` pozwala zaznaczyć jako
     cel trasy pole, na którym AKTUALNIE stoi wrogi ludzik (wcześniej taki
     klik po prostu odmawiał trasy) - jeśli cel jest zablokowany, szuka
     zamiast tego najkrótszej ścieżki do najbliższego OSIĄGALNEGO sąsiada
     celu. Ludzik dochodzi tam i czeka (`queued_route` się opróżnia, ale
     `route_destination` zostaje ustawiony) - panel "Trasa ludzika" pokazuje
     wtedy "Ludzik czeka na miejscu...", a kolejne przeliczenie rundy
     (punkt 2) automatycznie ruszy dalej, gdy tylko cel się zwolni. Ten sam
     helper liczy zwykłe trasy (gdy cel nie jest zablokowany, po prostu
     woła pathfinder bezpośrednio), więc `_preview_route_to()` i
     `_recompute_route()` dzielą jedną logikę.
- **Aneksacja wymaga sąsiedztwa z własnym terytorium; stolice chronione
  przed przejęciem** (nowość). `GameManager.annex_hex()` przyjął parametr
  `require_adjacency: bool = true` - domyślnie odmawia aneksacji pola, które
  nie graniczy z ŻADNYM polem już należącym do tego gracza
  (`has_adjacent_owned_hex()`, publiczna metoda, używana też przez
  `game_map_controller._can_annex_selected_hex()`, żeby przycisk był
  wyszarzony zamiast dawać błąd dopiero po kliknięciu). Jedyne wywołanie z
  `require_adjacency = false` to POCZĄTKOWA aneksacja stolicy gracza w
  `_setup_players()` - w tym momencie gracz jeszcze nic nie posiada, więc
  normalny wymóg byłby niespełnialny. Ta sama linijka ustawia nowe pole
  `HexData.is_capital = true` na heksie stolicy - `GameManager.attempt_takeover()`
  odmawia przejęcia siłą każdego heksa z tą flagą (`"capital_protected"`),
  więc stolica żadnego gracza nie da się nigdy podbić, niezależnie od
  przewagi prestiżowej atakującego.
- **Podgląd kosztu trasy uwzględnia auto-aneksację** (nowość).
  `_route_cost()` w `game_map_controller.gd` przyjął parametr `unit` - jeśli
  `unit.auto_annex` jest włączone, dolicza do sumy MP koszt aneksacji
  (`_effective_annex_cost_for()`) każdego OBECNIE niczyjego pola na
  podglądanej trasie, nie tylko koszt samego ruchu. To celowo tylko
  OSZACOWANIE z góry (nie symuluje kaskadowo, że wcześniejsza aneksacja może
  odblokować sąsiedztwo dla kolejnej) - wystarczająco dokładne jako
  informacja "ile MP to zajmie / ile rund to potrwa", a faktyczne
  wykonanie trasy (`_advance_queued_route`/`_auto_annex_hex`) i tak
  weryfikuje każdą aneksację osobno w momencie dotarcia na pole. Przełącznik
  "Anektuj napotkane pola" odświeża teraz też panel trasy po zmianie
  (`_on_auto_annex_toggled`), żeby podgląd kosztu był zawsze aktualny.
- **Aneksacja podczas trasy ma pierwszeństwo nad samym przejściem - ale NIE
  kosztem zbędnego czekania w miejscu** (update, druga iteracja tej reguły).
  Pierwsza wersja (opisana niżej w starszym wpisie) traktowała "wejście na
  pole + aneksacja" jako JEDNĄ nierozdzielną akcję sprawdzaną PRZED ruchem
  (`required = move_cost + annex_cost`) - to naprawiło cichy fail (ludzik
  wchodził i pomijał aneksację z braku MP), ale wprowadziło NOWY błąd: jeśli
  starczało MP na sam ruch, ale nie na aneksację, ludzik w ogóle się nie
  ruszał, mimo że stał na WŁASNYM, już zaanektowanym terytorium i próbował
  wejść na sąsiednie pole - a punkty ruchu, których i tak nie zużył, po
  prostu przepadają na koniec rundy (nie kumulują się), więc całą rundę
  marnował "na zero" zamiast zrobić chociaż krok bliżej celu. Naprawione
  przez odwrócenie kolejności sprawdzania: `_advance_queued_route()`
  sprawdza na POCZĄTKU KAŻDEJ iteracji pętli (nowe `_current_hex_needs_auto_annex()`),
  czy pole, na którym ludzik AKTUALNIE stoi, kwalifikuje się do aneksacji -
  jeśli tak i starcza MP, aneksuje je od razu (nawet jeśli to pole, na które
  dopiero co wszedł w TEJ SAMEJ rundzie - "wejdź i zaanektuj" nadal dzieje
  się jednym ciągiem, kiedy starcza MP na oba); jeśli nie starcza, pętla
  ZATRZYMUJE SIĘ TU (priorytet aneksacji wciąż obowiązuje - ludzik NIE idzie
  dalej, pomijając to pole), ale ruch, który już wykonał w tej rundzie,
  zostaje - MP nie idą na marne. Aneksacja więc rozkłada się na kolejną
  rundę TYLKO wtedy, gdy naprawdę brakuje MP na nią samą, nigdy kosztem
  niewykorzystanego ruchu. Dotyczy to też przypadku, gdy ludzik dotarł już
  do celu CAŁEJ trasy, ale zabrakło MP na aneksację tego ostatniego pola
  (`queued_route` puste, `route_destination` zostaje ustawiony, żeby
  `_continue_all_queued_routes()` próbowało dokończyć aneksację co rundę -
  patrz `_recompute_route()`), oraz ludzika bez żadnej aktywnej trasy, który
  akurat stoi na kwalifikującym się polu (np. po ręcznym "Anuluj trasę", albo
  gdy inny ludzik tego samego gracza w międzyczasie zaanektował sąsiada) -
  `_continue_all_queued_routes()` woła `_advance_queued_route()` dla KAŻDEGO
  ludzika z `_current_hex_needs_auto_annex() == true`, nie tylko tych z
  niepustym `queued_route`. Panel "Trasa ludzika" ma osobny komunikat na ten
  stan ("Ludzik dotarł na miejsce... ale brakuje MP na aneksację" /
  "Ludzik czeka na miejscu... zaanektuje automatycznie"), odróżniony od
  stanu "cel zajęty przez przeciwnika" (ten sam warunek `queued_route.is_empty()
  and route_destination != ""`, ale inny powód czekania).
  Pole, które nie kwalifikuje się do aneksacji z innego powodu (np. brak
  sąsiedztwa) nadal NIE wstrzymuje ruchu - nie ma sensu czekać na MP, które i
  tak nie rozwiążą problemu sąsiedztwa.
- **Drzewko Umiejętności: węzły to kropki (gotowe pod obrazki), szczegóły w
  jednym przypinanym okienku** (update wyglądu/UX, zastępuje karty z
  poprzedniej iteracji). `scenes/skill_node_dot.gd` (`SkillNodeDot`) rysuje
  domyślnie kolorowe kółko (kolor zależny od stanu - zablokowany/stać cię
  na niego/odblokowany), z gotowym slotem `sprite_texture` (ten sam wzorzec
  co `Unit.sprite_texture`) pod przyszłą podmianę na obrazki, bez zmiany
  reszty logiki. Nazwa/opis/koszt/przycisk odblokowania przeniesione z
  osobnej karty per skill do JEDNEGO współdzielonego `SkillPopup`,
  pozycjonowanego obok aktualnego węzła (`_position_popup_near()` -
  mechanizm pozycjonowania i dokładne zasady chowania/przypinania okienka
  zmieniły się w kolejnych update'ach, patrz nowsze wpisy wyżej w tej
  sekcji). Dwa niezależne wyzwalacze: najechanie myszką pokazuje okienko
  TYMCZASOWO (znika, gdy mysz zjedzie i z węzła, i z okienka -
  `_schedule_hide_check()`); kliknięcie węzła PRZYPINA okienko
  (`_pinned = true`) - zostaje widoczne niezależnie od dalszego hovera,
  dopóki gracz nie kliknie w INNY węzeł.
- **Przejęcie terenu gracza: wymaga fizycznej obecności, zawsze da się
  spróbować, nowy wzór na konsekwencje przegranej próby** (update, sekcja 5
  GDD). `GameManager.attempt_takeover()` przestał być twardą blokadą przy
  `attacker.prestige <= defender.prestige` - teraz ZAWSZE coś się dzieje:
  - **Sukces** (prestiż atakującego ściśle większy niż obrońcy, tak jak
    dotąd): atakujący płaci `TAKEOVER_COST_RATIO` (50%) prestiżu OBROŃCY
    (jak dotąd) - NOWOŚĆ: obrońca dodatkowo traci `TAKEOVER_DEFENDER_LOSS_RATIO`
    (25%) WŁASNEGO prestiżu, koszt samego bycia podbitym (poprzednio obrońca
    nie tracił nic nawet przy przegranej).
  - **Porażka** (prestiż atakującego <= obrońcy): pole NIE zmienia
    właściciela, obrońca NIE TRACI NIC, ale atakujący płaci
    `FAILED_TAKEOVER_PENALTY_RATIO` (30%) RÓŻNICY między prestiżem obrońcy a
    atakującego (`maxi(1, ...)` - zawsze co najmniej 1 punkt) - im bardziej
    nierówna próba, tym droższa porażka, ale nigdy nie karze silniejszej
    strony za to, że ktoś słabszy spróbował. Wszystkie trzy stałe w
    `scripts/game_balance.gd`.
  MP (tyle samo co aneksacja, `_effective_annex_cost_for()`) jest pobierane
  z góry i - w odróżnieniu od aneksacji - NIE zwracane przy porażce z
  powodu prestiżu (próba faktycznie zaszła, ma realny koszt), tylko przy
  "twardych" błędach stanu (pole niczyje/już twoje). Dymek na przycisku
  "Przejmij teren gracza" (panel "Trasa ludzika") pokazuje MP (znane z góry)
  i "nieznaną liczbę prestiżu" - dokładny koszt zależy od prestiżu
  przeciwnika, którego UI celowo nie ujawnia.
- **Aneksacja tylko z UI ludzika + automatyczna aneksacja napotkanych pól**
  (update). Przycisk "Zaanektuj" usunięty z głównego panelu akcji (nad
  "Napraw budynek") - aneksacja to jedyna akcja wymagająca fizycznej
  obecności ludzika (w odróżnieniu od Przejmij/Napraw/Wydobądź, które
  działają zdalnie), więc logicznie należy do UI samego ludzika (panel
  "Trasa ludzika"), nie ogólnego panelu pola. `route_annex_button` (już tam
  od poprzedniej iteracji) zostaje jedynym sposobem na ręczną aneksację.
  Nowy przełącznik `AutoAnnexCheckBox` ("Anektuj napotkane pola",
  `Unit.auto_annex`, per-ludzik) sprawia, że `_advance_queued_route()`
  automatycznie aneksuje KAŻDY niczyj heks, na który dany ludzik wejdzie w
  trakcie wykonywania trasy (`_auto_annex_hex()`, ten sam mechanizm
  płatności co ręczna aneksacja) - bez potrzeby zatrzymywania się i klikania
  po każdym kroku. Przy okazji: `_effective_annex_cost()` sparametryzowano
  na `player_id` (`_effective_annex_cost_for()`) - automatyczna aneksacja
  może dotyczyć DOWOLNEGO gracza podczas kontynuacji trasy po przeliczeniu
  rundy, nie tylko aktualnie kontrolowanego (`active_player`), więc musi
  czytać bonus `annex_cost_reduction` WŁAŚCIWEGO gracza, nie zawsze aktywnego.
- **Drzewko Umiejętności: nawigacja myszką, szczegóły na hover, pełna
  nieprzezroczystość, blokada mapy pod spodem** (update wyglądu/UX).
  `scenes/skill_graph_view.gd` obsługuje teraz PPM+przeciąganie (pan) i
  scroll (zoom) przez `_gui_input()` - w przeciwieństwie do kamery mapy
  (`_unhandled_input`, poziom sceny), Control-owy `_gui_input()` pochłania
  zdarzenie na miejscu, więc mapa pod spodem NIE reaguje, dopóki drzewko
  jest otwarte. Karty przeniesione do osobnego kontenera `GraphContent`
  (`mouse_filter = IGNORE`, żeby klik na pustym tle przechodził do
  `SkillGraphView` leżącego pod spodem, a klik na samej karcie - zostawał na
  karcie) - `SkillGraphView` steruje jego `position`/`scale`, więc linie
  (`_draw()` z `draw_set_transform` tymi samymi wartościami) i karty zawsze
  się zgadzają. Zoom trzyma węzeł "START" wizualnie w miejscu (korekta
  pozycji przy zmianie skali), tak jak zoom kamery mapy trzyma środek
  widoku. Dodatkowo pełnoekranowy, niewidoczny `InputBlocker` (osobny
  `Control` w tej samej warstwie `CanvasLayer`) domyka margines dookoła
  panelu (40px), żeby NIC nie przeciekało do mapy niezależnie od tego, gdzie
  dokładnie kończy się `Panel`. Szczegóły skilla (opis/koszt/przycisk) są
  teraz ukryte domyślnie i pokazują się dopiero na `mouse_entered` karty
  (znikają na `mouse_exited`) - na stałe widoczna zostaje tylko nazwa.
  Tło panelu (i reszty paneli, bo to współdzielony motyw) jest teraz w pełni
  nieprzezroczyste (`bg_color` alpha 0.92 -> 1 w `theme/ui_theme.tres`).
- **Poprawka: crash po "Potwierdź trasę"** (bug, nie feature).
  `_update_route_overlay()` w `game_map_controller.gd` budował listę heksów
  trasy operatorem `[selected_unit.current_hex_id] + selected_unit.queued_route`
  - konkatenacja `+` NIETYPOWANEGO literału Array z otypowanym
  `Array[String]` rzuca w Godot 4.2 błędem typowania w runtime (w
  przeciwieństwie do zwykłego przypisania `x: Array[String] = jakiś_array`,
  które bezpiecznie konwertuje). Naprawione przez jawnie otypowaną zmienną
  pośrednią + `append_array()` zamiast operatora `+` - patrz komentarz przy
  tej funkcji. Jedyne miejsce w kodzie, które używało tego wzorca; reszta
  łączenia list korzysta z `append()`/`append_array()`.
- **Motyw UI (`theme/ui_theme.tres`) - jedno miejsce do zmiany wyglądu**
  (nowość). Wcześniej kolory/style paneli i przycisków były (poza kilkoma
  lokalnymi nadpisaniami, np. żółty `TurnLabel`) całkowicie domyślne
  (szary Godot). Teraz jeden zasób `Theme` (`PanelContainer`/`Button`/`Label`
  - tło, obramowanie, zaokrąglenie, kolor/rozmiar czcionki) podpięty do
  wszystkich głównych paneli i etykiet HUD-u w `main.tscn` - edytowalny
  wizualnie w Godot Theme Editor, bez dotykania kodu ani pojedynczych węzłów.
  Patrz sekcja "Wygląd UI - jeden plik do edycji" wyżej.
- **Drzewko Umiejętności jako radialny graf, prawie na cały ekran, na
  najwyższej warstwie** (update wyglądu). Poprzednia wersja była zwykłą,
  przewijaną listą (`ScrollContainer`/`VBoxContainer`) w panelu o stałym
  rozmiarze pikselowym. Teraz `scenes/skill_graph_view.gd` (`Control._draw()`,
  ten sam wzorzec co `hex_map_view.gd`) rysuje węzeł centralny i linie do
  każdej karty, a `SkillTreePanel._refresh()` rozstawia karty promieniście
  wokół niego (promień wyliczony geometrycznie z rozmiaru obszaru i karty,
  żeby zawsze się mieściły i nie nakładały - `RADIUS_SAFETY_MARGIN`). Panel
  dostał zakotwiczenie na pełny prostokąt viewportu z 40px marginesem (zamiast
  sztywnych pikseli) - "przykrywa większość ekranu" niezależnie od rozmiaru
  okna - i `CanvasLayer.layer = 100`, wyraźnie ponad Kartą Miasta
  (`layer = 10`) i resztą UI, żeby zawsze renderował się na wierzchu.
- **Trasa wielorundowa z podglądem i potwierdzeniem** (nowość). Klik na polu
  z zaznaczonym ludzikiem już NIE rusza go od razu - `_preview_route_to()`
  w `game_map_controller.gd` liczy trasę z `HexPathfinder` i tylko ją
  POKAZUJE (`hex_map_view.preview_route_hex_ids`, żółta linia), czekając na
  **Potwierdź trasę** w nowym panelu "Trasa ludzika". Po potwierdzeniu trasa
  trafia na `Unit.queued_route` (nie do kontrolera - musi przetrwać zmianę
  zaznaczenia/gracza) i wykonuje się przez `_advance_queued_route()` na tyle
  kroków, ile starczy AKTUALNYCH punktów ruchu; jeśli trasa jest dłuższa,
  reszta zostaje zapamiętana (rysowana pomarańczową linią,
  `queued_route_hex_ids`) i **automatycznie kontynuowana** po każdym kolejnym
  `TurnManager.end_round()` (`_continue_all_queued_routes()`, wołane z
  `_on_round_ended()`) - świeże MP każdej rundy popychają trasę dalej bez
  ponownego klikania, stąd "trasa idzie przez parę rund". Blokada przez
  ludzika innego gracza jest re-weryfikowana PRZY KAŻDYM kroku wykonania
  (nie tylko przy planowaniu podglądu) - trasa mogła czekać kilka rund, w
  międzyczasie ktoś mógł wejść jej na drodze; w takim wypadku trasa się
  zatrzymuje (zostaje w `queued_route`) zamiast przejechać przez niego.
  Aneksacja jest osiągalna wprost z tego samego panelu (przycisk-skrót na
  `_on_annex_pressed()`), żeby nie trzeba było przełączać się do panelu akcji
  po dotarciu na miejsce.
- **Drzewko Umiejętności** (nowość, patrz sekcja "Drzewko Umiejętności"
  wyżej) - drugi, obok Karty Miasta, trwały cel na surowce, tym razem z
  bezpośrednim wpływem na rozgrywkę. `GameManager.unlock_skill()` to ten sam
  wzorzec płatności co `unlock_city_building()` (weryfikacja + pobranie
  kosztu + zapis do `PlayerData.unlocked_skills`), ale efekty dzielą się na
  dwie kategorie: "czysto danowe" (promień widzenia, próg wycinki, koszt
  aneksacji, MP przyszłych ludzików) aplikowane WPROST na akumulatorach
  `PlayerData` przez `GameManager` (spójnie z zasadą "GameManager nic nie wie
  o ludzikach/scenie" - patrz niżej), i te wymagające węzłów sceny (nowy
  Ludzik, retroaktywny bonus MP na istniejących), zgłaszane sygnałem
  `SkillTreePanel.skill_unlocked` do `game_map_controller._on_skill_unlocked()`.
  Skill "Drugi ludzik" to pierwsze miejsce w grze faktycznie korzystające z
  `player_units: player_id -> Array[Unit]` - architektury przygotowanej
  pod ten upgrade od samego początku (patrz "Punkty ruchu przeniesione..."
  niżej).
- **UI skaluje się z oknem** (nowość) - `project.godot` (`[display]`)
  ustawia `window/stretch/mode = "canvas_items"` i `window/stretch/aspect =
  "expand"` z bazową rozdzielczością 1280×800 (dopasowaną do istniejących,
  ustawionych "na sztywno" w pikselach pozycji paneli UI w `main.tscn`).
  Godot skaluje wtedy CAŁY canvas (mapę 2D i UI - obie żyją w tym samym
  viewporcie) proporcjonalnie do rozmiaru okna, bez przepisywania pozycji
  poszczególnych elementów UI na jednostki względne.
- **Hotseat na pełnych 6 graczach (sekcja 7 GDD).** `PlayerSetup.LIST`
  (`scripts/player_setup.gd`) opisuje wszystkich 6 możliwych graczy (Wrocław
  `H18`, Szczecin `A7`, Warszawa `R12`, Kraków `O22`, Gdańsk `L3`, Poznań
  `G12`), każdy z osobnym kolorem pionka i kompletem budynków Karty Miasta
  w `city_buildings_data.gd`. Cała logika ruchu/mgły/akcji/tur/PvP była od
  początku napisana generycznie (pętle po `players`/`player_units`, bez
  założenia "dokładnie dwóch graczy"), więc przejście z 2 na 6 to była
  wyłącznie kwestia dopisania DANYCH - żadnych zmian w logice sterowania,
  ruchu, mgły, akcji na polu czy tur. Który skład faktycznie gra wybiera się
  teraz na ekranie startowym (patrz niżej), zamiast ręcznie edytować listę.
- **Ekran startowy - wybór miast przed rozgrywką** (nowość). `scenes/start_screen.tscn`
  jest teraz sceną główną (`project.godot` -> `run/main_scene`): checkbox per
  miasto z `PlayerSetup.LIST`, wszystkie domyślnie zaznaczone, minimum 2
  wymagane do startu. Wybór trafia do nowego autoloadu `GameSetup`
  (`selected_player_ids: Array[int]`) - jedyny stan, który musi przeżyć
  `change_scene_to_file()` do `main.tscn`. `game_map_controller._setup_players()`
  filtruje `PLAYER_SETUP` (teraz alias na `PlayerSetup.LIST`) po tej liście;
  pusta lista (uruchomienie `main.tscn` z pominięciem ekranu startowego, np.
  F6 w edytorze) oznacza "wszyscy", więc stary sposób testowania nadal działa
  bez zmian. Uwaga na indeksowanie węzła `$Unit` już obecnego w scenie -
  przypisywany jest pierwszemu FAKTYCZNIE zarejestrowanemu graczowi (po
  filtrze), nie pierwszemu wpisowi w `PLAYER_SETUP`, żeby nie zostawał
  osierocony, gdy gracz #1 (Wrocław) nie zostanie wybrany.
- **Mgła wojny bramkuje też panel po kliknięciu, nie tylko hover** (update).
  `_refresh_action_panel()` w `game_map_controller.gd` używał wcześniej
  zawsze pełnych danych pola (etykieta, właściciel, budynek, poziom zasobu)
  niezależnie od tego, czy gracz w ogóle to pole odkrył - klikając
  niezbadane pole, dało się poznać wszystko o nim od razu, z pominięciem
  mgły wojny. Teraz stosuje dokładnie tę samą trójpoziomową logikę co
  `_on_hex_hovered()` (przy hover): "unexplored" pokazuje tylko ID heksa,
  "seen" dokłada typ terenu i koszt ruchu, "annexed" pokazuje wszystko.
  Przyciski akcji celowo NIE są bramkowane tym samym mechanizmem (patrz
  komentarz w kodzie) - to świadomy kompromis, żeby np. przejęcie terenu
  przeciwnika pozostało możliwe bez wcześniejszego pełnego zbadania pola.
- **Kolor drużyny wokół zaanektowanych pól** (nowość). `hex_map_view.gd`
  (`_draw_hex()`) rysuje dodatkową, grubszą obwódkę (`OWNER_OUTLINE_WIDTH`)
  w kolorze właściciela (`PlayerData.color`, ten sam co pionek) wokół
  każdego heksa, który ma właściciela I nie jest już "unexplored" dla
  oglądającego gracza - ten sam próg mgły co widoczność ludzika przeciwnika
  (sekcja niżej), więc oba mechanizmy są ze sobą spójne. Kolor pobierany
  przez `GameManager.get_player(hex.owner_id).color` - stąd nowe pole
  `PlayerData.color`, ustawiane w `_setup_players()` z tego samego wpisu
  `PLAYER_SETUP`, z którego już czerpał kolor pionek.
- **Kara za strefę chronioną nalicza się przy budowie/naprawie, NIE przy
  aneksacji** (update). Pierwsza wersja karała już samo przejęcie własności
  heksa chronionego - to się okazało zbyt agresywne (samo "zaklepanie" pola
  nie jest jeszcze "eksploatacją/zniszczeniem" z sekcji 4 GDD). Teraz
  `GameManager.annex_hex()` jest neutralne prestiżowo, a karę nalicza
  `repair_building()`, gdy naprawiany/budowany budynek stoi na heksie
  chronionym - to faktyczny akt "zagospodarowania" terenu. Analogiczny hak w
  `harvest_forest()` (wycinka na chronionym lesie) zostaje jako defensywny -
  obecny model terenu (jeden typ na heks) nie pozwala, żeby heks był
  jednocześnie "forest" i "protected_area", więc na razie jest martwy, ale
  gotowy, gdyby przyszłe dane terenu zaczęły to rozróżniać osobną flagą.
- **Blokada heksa przez cudzego ludzika** jest wpięta w `HexPathfinder`:
  `game_map_controller.gd` przebudowuje graf A* przed każdym rozkazem ruchu,
  wykluczając heksy aktualnie zajęte przez ludziki INNYCH graczy — więc taki
  heks nie może być ani przystankiem, ani tranzytem trasy. Ponieważ blokada
  działa symetrycznie (z punktu widzenia KAŻDEGO gracza z osobna), dwóch
  różnych graczy nigdy nie mogą stać jednocześnie na tym samym heksie - od
  update'u niżej (przejęcie terenu gracza wymaga fizycznej obecności
  atakującego) to WYSTARCZY jako "jedyny mechanizm obrony terytorium" z
  sekcji 3 GDD: samo stanie na wrogim polu już dowodzi, że broniący go
  ludzik akurat go nie patroluje, osobne sprawdzenie w `attempt_takeover()`
  nie jest już potrzebne.
- **Aneksacja I przejęcie terenu gracza wymagają fizycznej obecności, reszta
  akcji działa zdalnie** (update - poprzednio przejęcie terenu działało z
  dowolnej odległości; teraz, tak jak aneksacja, wymaga stania DOKŁADNIE na
  polu, sprawdzane przez `_find_own_unit_at()`, i kosztuje tyle samo
  punktów ruchu, co aneksacja, pobierane z ludzika, który tam stoi). Napraw
  i Wydobądź nadal działają na dowolnym już zaanektowanym WŁASNYM polu z
  dowolnej odległości - "zarządzanie zdalne" terytorium, którego istnienie
  gracz już zna.
- **Punkty ruchu przeniesione z gracza na ludzika** (`scenes/unit.gd`),
  celowo z myślą o przyszłym upgrade "więcej ludzików na gracza" - każdy
  ludzik ma niezależną pulę, więc dodanie kolejnego to tylko dopisanie go do
  `player_units[player_id]` (już `Array[Unit]`, nie pojedynczy węzeł).
  Reset puli na nową rundę przenosi się analogicznie: `TurnManager` już nic
  nie wie o ludzikach - emituje `round_ended`, a `game_map_controller.gd`
  resetuje w reakcji na ten sygnał każdemu ludzikowi z osobna.
- **Kontrola gracza i przeliczenie rundy są rozdzielone** (update, sekcja 8
  GDD explicite dopuszcza "na przemian LUB jednocześnie"). Rozwijana lista
  graczy ("Zmiana gracza") wybiera KONKRETNEGO gracza wprost
  (`TurnManager.switch_to_player(id)`) - nie ma już cyklicznego "następny
  gracz" ani pojęcia "kolejności tur" blokującej resztę. "Zakończ rundę"
  (`TurnManager.end_round()`) przelicza rundę w dowolnym momencie i NIE
  zmienia, kto jest kontrolowany - to dwie niezależne akcje. Bezpieczne,
  odkąd MP żyje na ludzikach (nie zeruje się przy zmianie kontroli, tylko
  raz na rundę).
- **Zaznaczanie/odznaczanie ludzików**: skala (`GameBalance.UNIT_SELECTED_SCALE`)
  + pierścień podświetlenia (`_HIGHLIGHT_COLOR` / `_WIDTH`) w `Unit.set_selected()`
  / `_draw()`, jest rozdzielone od zaznaczenia HEKSA do akcji
  (`game_map_controller.selected_hex_id`, podświetlanego w `hex_map_view.gd`)
  - to dwie osobne rzeczy: zaznaczenie ludzika steruje wyłącznie rozkazami
  ruchu, a akcje na polu (poza aneksacją) działają na zaznaczonym heksie
  niezależnie od tego, czy jakiś ludzik jest akurat zaznaczony.
- **Płynny ruch** (`Unit.animate_to_hex()`) używa `Tween` per krok trasy,
  z prędkością `GameBalance.UNIT_MOVE_SPEED_PX_PER_SEC` (edytowalną też
  per-instancja przez eksportowane `move_speed_px_per_sec`). Stan logiczny
  (`current_hex_id`, mgła, blokady) aktualizuje się natychmiast na starcie
  animacji kroku - tylko wizualna pozycja dogania go płynnie w tle, więc
  szybkość animacji nie wpływa na poprawność logiki (blokad, MP, mgły).
- **Karta Miasta** to nowy `CanvasLayer` (`city_card_panel.gd`) rysowany nad
  resztą UI, z treścią budowaną w kodzie na podstawie
  `CityBuildingsData.get_buildings(miasto_gracza)` — niezależny od siatki
  heksów, zgodnie z sekcją 7 GDD. Koszty budynków celowo rozsiane po różnych
  typach zasobów (gaz, miedź, węgiel, drewno, żywność), żeby skompletowanie
  Karty wymagało kontroli wielu regionów.
- **Obrazek ludzika** (`Unit.sprite_texture`, `Texture2D`) - ustaw w
  edytorze (zaznacz węzeł Ludzik w `main.tscn` -> Inspector -> Sprite
  Texture) albo z kodu (`unit.sprite_texture = load("res://...png")`).
  Bez ustawionego obrazka rysowane jest domyślne kółko w kolorze `color`
  (jak dotąd) - obie ścieżki współistnieją, nic nie trzeba było przepisywać.
  `PLAYER_SETUP` w `game_map_controller.gd` przyjmuje też opcjonalny klucz
  `"sprite"` (ścieżka `res://...`), więc można od razu przypisać różne
  obrazki wszystkim 6 dynamicznie tworzonym graczom przez same dane, bez
  dotykania kodu - działa tylko dla plików, które faktycznie istnieją
  (`ResourceLoader.exists()`), więc nie psuje niczego, dopóki nie dodasz
  własnej grafiki do projektu.
- **Budynki na mapie czytane z KML, nie zgadywane z typu zasobu** (update).
  `tools/convert_kml_to_json.py` ma teraz `classify_building()`, które
  rozpoznaje w etykiecie realny obiekt gospodarczy (gazoport, huta, fabryka,
  kopalnia, elektrownia, rafineria, stocznia, złoża) niezależnie od tego,
  czy trafił już w `RESOURCE_KEYWORDS`. `map_data.gd` (`_attach_building`)
  czyta gotowe pole `"building"` z JSON zamiast (jak wcześniej) doklejać
  identyczny placeholder do każdego heksa z jakimkolwiek zasobem - budynek
  ma teraz swoją prawdziwą nazwę z KML. Zregenerowano też istniejący
  `data/map_data.json` tą samą logiką (bez KML - prosto z już zapisanych
  etykiet `label_raw`), więc efekt jest widoczny od razu, bez ponownego
  eksportu z Google Earth: 440 z 496 heksów ma teraz budynek.
- **Wydobycie lasu NAPRAWIONE - drewno faktycznie się wyczerpywało w
  nieskończoność** (bug, nie feature). `harvest_forest()` liczyło
  `wood_gained` na podstawie `hex.resource_level`, ale nigdy go nie
  pomniejszało o wydobytą ilość - pole zawsze zostawało na ~100% (albo
  regenerowało się z powrotem do 100%, zanim ktokolwiek zdążył to zauważyć),
  więc dało się zbierać to samo drewno co turę bez ograniczeń. Brakującą
  linię (`hex.resource_level -= wood_gained`) dodano w `game_manager.gd` -
  teraz pole faktycznie się wyczerpuje i regeneruje wg wzoru z sekcji 6.1
  GDD, zgodnie z zamierzonym mechanizmem zrównoważonego wydobycia.

## Uproszczenia i rzeczy do zweryfikowania dalej

- **Budynki przemysłowe bez dopasowanego surowca nic nie produkują** (np.
  "Elektrownia Opole", "Rafineria Orlen Płock" - konwerter je rozpoznaje i
  tworzy im budynek do znalezienia/naprawienia, ale `produces_resource` zostaje
  "none", więc dochód po naprawie wynosi zero). To świadomie zostawione otwarte
  - GDD (sekcja 6/11) nie rozstrzygnął, czy/jak surowce mają być przetwarzane
  w budynkach przemysłowych na "zaawansowane produkty"; zgadywanie konkretnego
  surowca z samej nazwy (np. "elektrownia" -> węgiel? gaz? atom?) byłoby
  zgadywaniem, nie danymi z mapy.
- **Koszt ścieżki w `HexPathfinder` przez `AStar2D.weight_scale`** to
  przybliżenie (Godot liczy koszt krawędzi na podstawie dystansu i
  weight_scale OBU połączonych punktów, nie tylko punktu docelowego). Od
  wprowadzenia korekty proporcji ("efekt zakrzywienia" wyżej) dystans
  piksel-do-piksela między sąsiednimi heksami już NIE jest identyczny we
  wszystkich 6 kierunkach (różnica ~20% - ruchy pionowe są w AStar nieco
  "tańsze" niż ukośne) — to nie wpływa na faktyczny koszt MP płacony przez
  gracza (ten liczy się osobno, wprost z `HexData.get_movement_cost()` w
  `game_map_controller.gd`, nie z wewnętrznego kosztu AStar), tylko
  ewentualnie na to, którą z kilku równie tanich terenowo tras wybierze
  pathfinder przy remisie. Kosmetyczna nieścisłość, ale warto o niej
  pamiętać, testując/wizualizując w edytorze.
- **Współrzędne obiektów w `tools/generate_map.py` nie były sprawdzone w
  internetowym źródle** (Wikipedia/Wikidata były niedostępne podczas pracy) -
  pochodzą z wiedzy ogólnej, z dokładnością wystarczającą dla heksa ~28 km.
  Krainy, jeziora i rzeki są już odczytane ze źródła (zpe.gov.pl).
- **Rzeki na mapie są tylko ozdobą** - nie wpływają na ruch.
- **Dźwięki nie były odsłuchane przez człowieka przed dodaniem** - sprawdzone
  były tylko pomiarami (głośność, przesterowanie, strojenie strun, długość
  pętli). Siła graczy komputerowych też czeka na prawdziwe rozgrywki.
- **Gra online była sprawdzana na jednym komputerze** (kilka uruchomionych gier
  naraz, Chromium, serwer w Dockerze). Prawdziwy internet, otwieranie portu na
  routerze, tunele i konkretne hostingi czekają na próbę.
- **Ludzik przeciwnika widoczny tylko na odkrytym polu** (update - wcześniej
  widoczny zawsze, niezależnie od mgły). `game_map_controller._update_unit_visibility()`
  ustawia `Node2D.visible` każdego CUDZEGO ludzika wg fog_state aktywnego
  (oglądającego) gracza na heksie, na którym ludzik akurat stoi - widoczny,
  jeśli ten heks jest choćby "seen" (kiedyś znalazł się w promieniu widzenia
  jednego z Twoich ludzików, `VISION_RADIUS`), nie dopiero po pełnym
  zbadaniu/zaanektowaniu. Własne ludziki są widoczne zawsze. Wołane przez
  nową `_refresh_map_view()` (zastąpiła bezpośrednie
  `hex_map_view.queue_redraw()` wszędzie, gdzie mgła/widok/pozycja ludzika
  mogły się zmienić), więc widoczność jest zawsze spójna z tym, co akurat
  pokazuje mgła wojny na mapie. Nadal działa niezależnie od "funkcji
  obronnej" (blokada ruchu, sekcja 3 GDD) - ta zostaje oparta o faktyczną
  pozycję, nie o to, czy akurat ją widzisz, bo GDD nie warunkuje obrony
  terytorium widocznością.
- **Otwarte pytania z sekcji 11 GDD** wciąż nierozstrzygnięte (nie blokują
  Faz 0-9, ale wpłyną na balans): czy typ strefy chronionej (UNESCO vs zwykły
  PN) różnicuje karę prestiżową; czy surowce wymagają przetworzenia w
  budynkach przemysłowych zanim zasilą Kartę Miasta; dokładne wartości stałych
  wzoru regeneracji lasu; ostateczny warunek zwycięstwa (Faza 11).
- **Jeszcze nie zaimplementowane**: warunek zwycięstwa i polish końcowy
  (Faza 11).
