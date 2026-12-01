# Szafka osobista — refaktoring po playteście (jedna postać, czytelny świat)

**Stan (2026-12-01):** plan zatwierdzony wg rekomendacji (§5); L0–L2 wdrożone w 1.7.745, L3 w 1.7.746. Podstawa: 1.7.744 (`WORKSHOP_HANDS_PLAN.md` I6, PR #888). Kontynuuje I6
z poprawkami po playteście 1.7.744. Tylko prezentacja — `Profile.*` (perki, wygląd), ceny i serwer bez zmian.

## 1. Diagnoza (playtest 2026-12-01)

| # | Co | Problem | Gdzie |
|---|---|---|---|
| 1 | Naszywki od wewnątrz drzwi | 5 cm kwadraty pod ostrym kątem, bez ikon — nieczytelne; dublują kafle perków z karty | `station_state3d.gd` `_patch`, `_build_locker` |
| 2 | Plecak, saszetka, manierka w szafkach | Modele koncepcyjne z `art_src/gear` — w zbliżeniu R1 widać niską jakość | `station_furniture.py build_locker_row` |
| 3 | Postać przy szafce | Model rozgrywki z bliska wygląda słabo; stoi przed sąsiednią szafką bokiem / tyłem do swojej (I6 przesunął miejsce pracy, zwrot został) | `locker_station.gd work_x`, `char3d.gd WORK_YAW` |
| 4 | 6 kafli z portretami w zakładce WYGLĄD | Ta sama postać sześć razy | `stations/locker_view.gd _build_look` |
| 5 | Duży podgląd 3D | Potrzebny — ale ma być jedyną kopią postaci na ekranie | `Look3DView` |
| 6 | Zdjęcie w książeczce (PERKI) | Czwarta kopia postaci | `stations/locker_view.gd` `_book_photo` |
| 7 | Dźwięki drzwi i wieszaka nie grały | `locker_open` / `locker_close` / `hanger` wołane bez wariantu — w banku są `…_1` | `workshop_ui.gd`, `locker_view.gd` |

Wizualizacja (przed / po, makieta karty) — w rozmowie z 2026-12-01; skrypt makiety poza repo.

## 2. Cel

Na ekranie jest jedna postać — podgląd w karcie. Szafka w świecie pokazuje tylko szafkę: otwarte drzwi, wnętrze ze skanów, kartkę R4.
Karta węższa, szafka gracza w wolnym pasie obok niej.

## 3. Etapy

### L0 — sprzątanie świata (mały)
- Bez naszywek: usunięte `_patch`, pas rzepu z generatora i naszywki z drzwi (perki tylko w karcie).
- Wnętrza szafek bez plecaka, saszetki i manierki; zostają maska (skan Poly Haven), buty, półka, drążek, haczyki, grafik i zdjęcie.
  Model przebudowany (`tex_vram.py`).
- Dźwięki: `locker_open` / `locker_close` / `hanger` z wariantem (`…_1`).
- Zostaje: cztery szafki, drzwi otwierane w świecie, wizytówki z kryptonimem, kartka R4.

### L1 — postać i kadr (mały–średni)
- Postać staje przodem do swojej szafki i poza kadrem ujęcia (miejsce pracy po prawej, za brzegiem kadru; zwrot ku ścianie).
- Ujęcie szafki ciaśniej na otwartą szafkę gracza (drzwi i wnętrze w kadrze).
- Test kamery: dla każdej szafki P1–P4 postać poza kadrem, szafka w wolnym pasie.

### L2 — karta bez duplikatów (średni)
- WYGLĄD: lista strojów (nazwa, stan: założone / dostępne / poziom) zamiast siatki 6 portretów; przełącznik sylwetki M / K; kolory jak dziś;
  jeden duży podgląd — jedyna kopia postaci.
- PERKI: książeczka bez zdjęcia; w nagłówku pieczątka szafki — numer, kryptonim, P1–P4.
- Karta węższa (ok. 40 % ekranu), szafka gracza w wolnym pasie.
- `--uifittest` EN/PL, pad i klawiatura bez myszy jak dziś.

**Wdrożone w 1.7.745 (L0–L2).** Odstępstwa: postać poza kadrem to połączenie miejsca pracy pod kartą (`WORK_OUT` 19 px od szafki) i ukrycia
modelu lokalnego gracza w ujęciu szafki (`view3d.gd` `hide_me`, jak w oględzinach broni) — stopy wystawały spod karty, a dalej od szafki gracz wyszedłby
z zasięgu; koledzy dalej go widzą. Zakładka WYGLĄD zostawia siatkę 2 × 3 (kolumny = sylwetka M / K), ale kafle są tekstowe z paskiem koloru stroju — bez
osobnego przełącznika M / K. Karta szafki ok. 48 % szerokości (skala karty nie schodzi poniżej ×1).
Po drugim playteście (2026-12-01): pieczątkę w książeczce zastąpił nieśmiertelnik — portret ze stroju i stalowa blaszka z numerem szafki,
kryptonimem i P1–P4 (`result_screen.gd` Portrait / DogTag); duży podgląd postaci renderowany ostrzej (`ss` do 40) i bez obrysu z gry.

### L3 — mundury na wieszakach (spike, po L0–L2)
W otwartej szafce wiszą stroje do wyboru (ubrania z `art_src/clothes` bez ciała); wybór stroju podświetla mundur. Tylko jeśli zrzuty pokażą,
że ubrania bez ciała wyglądają dobrze — inaczej zostaje bez.

**Wdrożone w 1.7.746 (kurtki na wieszakach).** Spike dał dobry wynik dla kurtek: `tools/hang_garments.py` (Blender, symulacja tkaniny) wiesza
ubranie z `art_src/clothes` na drewnianym wieszaku — barki przypięte, szwy paneli zgrzane (inaczej luźne panele spadały), niewidoczny tors zamiast
kolizji własnej (ta rozsadzała warstwy kieszeni). Kombinezon hazmat za długi na szafkę — pominięty. Pierwsza próba wypiekała kurtki w model szafki:
w atlasie tekstura była rozmyta — dlatego gra wiesza osobne GLB (`art/items3d/hung_*.glb`, pełna rozdzielczość; `station_state3d.gd` `_hang_jackets`,
poza `holder`). Po uwagach (kurtka przodem, zwężona do 0,42 m, była za mała względem szafki i butów): jak w szafie — trzy kurtki na szafkę bokiem
do drzwi, na zakładkę, długość 0,8 m od haka, spłaszczone tylko w głąb i w grubości; drążek na środku głębi. Po drugiej uwadze (ułożenie dobre,
jakość za słaba): spadek pod ciężarem zgniatał korpus i rękawy w poszarpane fałdy — teraz korpus zostaje w kształcie z noszenia, a rękawy są
obrócone z A-pozy w dół od szwu pachy (kształt rury) i osadzone krótką symulacją; siatka podzielona przed symulacją; tkanina bez metalu
(metaliczny połysk z mapy ORM medyków); światło wnętrza z cieniem; kurtki zamkniętych szafek nie są rysowane. Granica jakości: modele ubrań
gry (ok. 3 tys. wierzchołków, tekstury medyków 1K) — ostrzejsze z bliska wymagałyby osobnego wypieku ubrań w wyższej rozdzielczości. Otwarta szafka ma ciepłe światło pod półką (bez niego
wnętrze było czarne). Maski przeciwgazowe usunięte z wnętrz. Odstępstwo: bez podświetlania munduru przy wyborze stroju — w szafkach wiszą stałe
kurtki (M-65 / ratownik), nie sześć strojów; do decyzji po playteście.

## 4. Testy
`--workshoptest` (szafki: cztery drzwi, szafka gracza otwarta przy pracy, wizytówka, bez naszywek; R4 na drzwiach), `test_hub_camera.gd`
(postać poza kadrem szafki), `--uifittest`, `test_interact.gd`, `test_front.gd`, `test_net_session.sh` (praca przy stanowisku).

## 5. Decyzje (zatwierdzone 2026-12-01 wg rekomendacji)

| # | Decyzja | Wybór |
|---|---|---|
| 1 | Postać w kadrze szafki | **Poza kadrem** — model rozgrywki nie znosi zbliżeń; „przymierzalnia” wymagałaby lepszego modelu postaci |
| 2 | Naszywki w świecie | **Usunąć** — perki w karcie, w świecie tylko kartka R4 |
| 3 | Wybór stroju | **Lista + jeden podgląd** zamiast siatki 6 portretów |
| 4 | Mundury na wieszakach | **Spike L3 po L0–L2**, decyzja po zrzutach |

**Trzecia uwaga (2026-12-01): wieszaki wystawały ponad barki, rękawy wyglądały źle.** Rękawy obracane z A-pozy łamały się przy pasze,
a wieszak leżał nad barkami (dokładany nad stójką). Teraz kurtki do szafki są szyte osobno na ciele z opuszczonymi rękami:
`cloth_garments.py --hang=14` (ręce 14° od pionu, łokieć lekko ugięty, podwójny budżet trójkątów, tekstury 2K, bez skurczu mankietu — skracał rękaw
do łokcia) → `art_src/clothes/<strój>_<ubranie>_hang.glb`. `hang_garments.py` bierze tę wersję bez symulacji (rękawy bez ręki w środku rozrywały się
na szwie pachy), a wieszak buduje z profilu barków: ramiona 4,5 cm pod wierzchem tkaniny, kończą się 2 cm przed szwem rękawa — z kurtki wystaje
tylko hak.
