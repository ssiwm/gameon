# Dead Air '87 — wydanie na Steam (krok po kroku)

Przewodnik dopasowany do **tego** repo (Godot 4.7.2 + GodotSteam 4.24). Opisuje drogę od
protypu/testów (App ID 480) do **własnej aplikacji Steam** i wysyłki builda przez SteamPipe.

> Stan obecny: gra łączy się przez ENet (IP), a Steam (`scripts/steam_net.gd`) to dodatkowy
> transport — lobby, zaproszenia, relay Valve. Na dev/test używa się publicznego App ID
> **480** (Spacewar). Pod wydanie potrzebny jest **własny App ID**.

---

## Faza 0 — co już masz w repo (sprawdź przed startem)

- [x] Wtyczka **GodotSteam 4.24** w `prototype/addons/godotsteam/` (win64 + linux64, `SteamMultiplayerPeer`).
- [x] Wrapper sieci: `prototype/scripts/steam_net.gd` (lobby, `+connect_lobby`, overlay F2).
- [x] Presety eksportu: `prototype/export_presets.cfg` → Windows i Linux.
- [ ] **Własny App ID** (obecnie `480`) — Faza 2 poniżej.
- [ ] **Strona sklepowa** Steam (capsule, opis, trailer) — Faza 3.
- [ ] **Build produkcyjny** + SteamPipe upload — Fazy 4–5.
- [ ] *(Opcjonalnie)* **Osiągnięcia / statystyki** — Faza 6.

Narzędzia do zainstalowania na komputerze buildowym:
- Godot 4.7.2 + **export templates 4.7.2** (Editor → Manage Export Templates).
- **SteamCMD** + **Steamworks SDK** (do uploadu): <https://partner.steamgames.com/downloads/list>.
- Klient Steam, zalogowany na konto deweloperskie.

---

## Kalendarz — demo na Steam Next Fest w czerwcu 2027

**Decyzja autora (2026-12-28): Next Fest 14–21 czerwca 2027.** Gra może wystąpić tylko w jednej edycji, więc to jedyne podejście. Edycja lutowa 2027
jest odwołana, następna po czerwcu jest zapowiedziana na październik 2027. Early Access rusza po festiwalu, czyli **najwcześniej 21 czerwca 2027**.
Godziny Valve podaje w czasie pacyficznym letnim (PDT); czas polski to 9 godzin więcej.

| Do kiedy | Co | Kto |
|---|---|---|
| styczeń 2027 | Konto Steamworks: dane, podatki, bank, tożsamość (Valve sprawdza 15–30 dni) i opłata 100 USD za aplikację. Od opłaty do pierwszej premiery musi minąć 21 dni | autor |
| styczeń 2027 | Playtesty z osobami z zewnątrz (`GATE0_PLAN.md` E6), na paczce z App ID 480 albo na kluczach Steam Playtest | autor |
| luty 2027 | Decyzje po playtestach (`GATE0_PLAN.md` E7): co wchodzi do dema i co w nim chowamy; własny App ID w grze (Faza 2) | autor + kod |
| marzec 2027 | Strona sklepu publiczna („Coming soon”): kapsuły, zwiastun, zrzuty, opis PL i EN (Faza 3). Im wcześniej, tym więcej list życzeń; sprawdzenie strony trwa 1–5 dni. W marcu Valve robi też rozmowę na żywo z pytaniami o festiwal | autor |
| **25 kwietnia, 23:59 PDT** (26 kwietnia, 8:59) | **Koniec zapisów.** Zapisuje się gra, nie demo. Strona sklepu musi już być publiczna, a materiały aktualne: z nich Valve wybiera gry do zwiastuna festiwalu | autor |
| 3 maja | Valve pobiera zwiastuny ze stron zgłoszonych gier | — |
| 10 maja | Demo i strona sklepu wysłane do sprawdzenia, jeśli demo ma być w pokazie dla prasy | autor + kod |
| **24 maja** | Ostatni dzień na wysłanie wszystkiego, co wymagane, do sprawdzenia | autor + kod |
| 3 czerwca, 10:00 PDT (19:00) | Pokaz dla prasy | — |
| **14 czerwca, 10:00 PDT** (19:00) | Demo musi być już włączone. Start festiwalu | autor |
| 21 czerwca, 10:00 PDT (19:00) | Koniec festiwalu; od tej chwili wolno wydać grę | — |

**Punkt odwrotu.** Zapis można cofnąć na stronie zgłoszenia przed startem festiwalu i wtedy gra zachowuje prawo do październikowej edycji. Dlatego przed 24 maja
trzeba uczciwie odpowiedzieć na jedno pytanie: czy demo przeszło cele Gate 0 (`GATE0_PLAN.md` §2) na sesjach z osobami z zewnątrz? Jeśli nie, przenosimy się na
październik zamiast spalić jedyną szansę.

Źródła (sprawdzone 2026-12-28): [Next Fest, czerwiec 2027](https://partner.steamgames.com/doc/marketing/upcoming_events/nextfest/june_2027),
[zasady Next Fest](https://partner.steamgames.com/doc/marketing/upcoming_events/nextfest), [Steam Direct](https://partner.steamgames.com/steamdirect),
[Steam Playtest](https://partner.steamgames.com/doc/features/playtest). Daty mogą się przesunąć: przed każdym terminem zajrzyj na stronę edycji.

---

## Faza 1 — konto Steamworks + Steam Direct (formalności)

1. Wejdź na <https://partner.steamgames.com/> i zaloguj się kontem Steam (tym samym, którym wydajesz grę).
2. Wypełnij **profil deweloperski** firmy: dane, adres, osoba kontaktowa.
3. Opłać **Steam Direct**:
   - jednorazowo **100 USD** na aplikację,
   - **zwrot** po osiągnięciu **1000 USD** przychodu z aplikacji,
   - podajasz **konto bankowe** (do wypłat), dane podatnika (formularz W-8BEN / W-9),
   - **weryfikacja wieku** (selfie z dokumentem) oraz weryfikacja tożsamości firmy.
4. Poczekaj na akceptację: sprawdzenie danych, podatków i tożsamości trwa **15–30 dni**. Do czasu akceptacji nie możesz
   utworzyć aplikacji.
5. Od opłaty za aplikację do jej pierwszej premiery musi minąć **21 dni**, a strona sklepu i build przechodzą sprawdzenie
   (1–5 dni). Terminy, które z tego wynikają, są w kalendarzu wyżej.

> Bez Steam Direct nie dostaniesz własnego App ID — gra wtedy działa tylko na testowym 480.

---

## Faza 2 — utworzenie aplikacji i podmiana App ID

1. W Steamworks: **Users & Permissions → Applications → Create New Application**. Nadaj nazwę
   (np. *Dead Air '87*) i zapisz nadany **AppID** (np. `2XXXXXX`) oraz **AppID typu "Game"**.
2. **Podmień App ID w dwóch miejscach** (reszta kodu tego nie twardzi):

   ```bash
   # 1) wrapper sieci
   prototype/scripts/steam_net.gd
   #   linia: const APP_ID := 480      →  const APP_ID := 2XXXXXX

   # 2) plik testowy obok projektu (TYLKO do dev/testu!)
   prototype/steam_appid.txt
   #   480                             →  2XXXXXX
   ```

3. W Steamworks skonfigururuj podstawy instalacji:
   - **Install → General**: nazwa, foldery, obsługiwane systemy (Windows x64, Linux — i dzięki
     Proton Steam Deck).
   - **Supported Languages**: angielski + polski (gra ma już tłumaczenia w `translations/`).

> **Ważne pod build sklepowy:** plik `steam_appid.txt` **musi zostać usunięty z paczki**, która
> idzie do graczy. Na prawdziwym Steamie App ID pochodzi z uruchomionego klienta; plik w folderze
> gry służy wyłącznie do uruchamiania z edytora/testów. Zobacz Faza 5, krok 3.

## Faza 3 — strona sklepowa (można robić równolegle, zanim gra jest gotowa)

W Steamworks → **Store Page → Basic Info** przygotuj obowiązkowe elementy (strona musi być
**publicznie widoczna** min. **2 tygodnie** przed premierą):

- [ ] **Capsule art** (nagłówek + grafiki: hero capsule, small capsule).
- [ ] **Opis gry** (krótki + rozszerzony) — PL i EN. Bazuj na sekcjach 1–2 `GDD.md`.
- [ ] **Trailer** (minutowe, gameplay; „scream moments" z GDD §17.3).
- [ ] **Min. 5 zrzutów ekranu** (1920×1080).
- [ ] **Tagi i gatunek**: Co-op, Horror, Retro, Pixel Graphics, Action, 1980s, Atmospheric.
- [ ] **Cena** (GDD: 9.99 USD), data premiery (nawet wstępna), linki społeczności (Discord).
- [ ] **Film na YouTube** + link do press-kitu (PL/EN).

> **Wishlisty od dnia 1.** Cel z GDD §17.3: 10–15k wishlist przed EA. Demo na **Steam Next Fest** w czerwcu 2027 — jeden
> festiwal, bo gra może wystąpić tylko raz. Strona musi być publiczna przed końcem zapisów, 25 kwietnia (kalendarz wyżej).

---

## Faza 4 — build produkcyjny

Presety są gotowe w `export_presets.cfg`. Eksportujesz skryptem (na komputerze z zainstalowanymi
szablonami 4.7.2), nie gołym `godot --export-release`: skrypt pilnuje nagrań, wypieku shaderów
i numeru buildu.

```bash
# Windows x64  →  build/windows/dead-air-87.exe  (+ .pck)
prototype/tools/export_build.sh Windows

# Linux x64    →  build/linux/dead-air-87.x86_64  (+ .pck)
prototype/tools/export_build.sh Linux
```

Do sklepu idzie **zwykła** paczka. Przełącznik `--debug` robi drugą, w `build/windows-debug/`: jest dla
testera, któremu gra sama się wyłącza, ma wolniejsze skrypty i do depotu się nie nadaje.

`embed_pck=false`, więc `.pck` leży obok binarki — **wysyłaj cały folder, nie sam `.exe`**.

### Biblioteki Steam (KRYTYCZNE — bez nich gra w ogóle nie wystartuje z siecią)

Gra potrzebuje **obok binarii** (nie w podfolderze!) natywnych bibliotek GodotSteam:

| Plik (źródło) | Skąd | Do celu (Windows) |
|---|---|---|
| `libgodotsteam.windows.template_release.x86_64.dll` | `addons/godotsteam/win64/` | obok `.exe` |
| `steam_api64.dll` | `addons/godotsteam/win64/` | obok `.exe` |

```bash
# po eksporcie Windows — skopiuj biblioteki obok .exe
cp prototype/addons/godotsteam/win64/*.dll build/windows/

# dla Linux analogicznie (.so obok binarki)
cp prototype/addons/godotsteam/linux64/*.so build/linux/
```

- Visual C++ Redistributable nie jest potrzebny: wtyczka i `steam_api64.dll` go nie używają.
- Sprawdź logikę braku Steama: bez klienta albo wtyczki gra ma działać dalej na ENet, a DOSTĘP
  i ID lobby w lobby są zablokowane (`SteamNet.is_online()`; brak samych plików: `is_available()`).

## Faza 5 — SteamPipe: wysyłka builda do Steam

1. **SteamCMD** — rozpakuj pobrany SDK, np. do `C:\steamcmd`.
2. **Skrypty VDF** — przygotuj trzy pliki (klucze Steamworks znajdziesz w
   **Edit Store → SteamPipe → Builds**):

   `app_build_1234.vdf` (upload całej aplikacji):
   ```vdf
   "AppBuild"
   {
       "AppID" "1234567"            // ← twój AppID (ten typu Game)
       "Desc" "Dead Air '87 release build"
       "ContentRoot" "..\content\" // folder, w którym leżą podfoldery depotów
       "BuildOutput" "..\output\"
       "Depots"
       {
           "1234561" "depot_1234561.vdf"   // Windows depot
           "1234562" "depot_1234562.vdf"   // Linux depot
       }
   }
   ```

   `depot_1234561.vdf` (Windows depot):
   ```vdf
   "DepotBuild"
   {
       "DepotID" "1234561"
       "ContentRoot" "C:\path\to\gameon\build\windows\"   // pliki do wysłania (nie windows-debug)
       "FileMapping"
       {
           "LocalPath" "*"      // wszystko z ContentRoot
           "DepotPath" "."      // w korzeniu depotu
           "Recursive" "1"
       }
       "FileExclusion" "steam_appid.txt"   // ← usuń plik testowy z paczki sklepowej!
   }
   ```
   (depot Linux — analogicznie, `ContentRoot` na `build\linux\`.)

3. **Upload** przez SteamCMD:
   ```bash
   steamcmd +login <konto_dev> +app_build "C:\sciezka\app_build_1234.vdf" +quit
   ```

4. W Steamworks ustaw **build na default** na odpowiedniej gałęzi (branch):
   - gałąź `default` → widoczna dla wszystkich,
   - gałąź `beta` / `playtest` → zamknięte testy (tu świetnie sprawdzi się obecny App ID 480,
     zanim dostaniesz własny).

   Do testów z obcymi wygodniejszy jest **Steam Playtest**: osobna, darmowa aplikacja podpięta pod grę, bez recenzji i bez wpływu
   na listy życzeń. Klucze do niej można rozdawać, zanim strona sklepu jest publiczna, a zaproszenia (funkcja próbna Valve) pozwalają
   testerowi dobrać znajomych do drużyny.

5. **Test:** zainstaluj grę przez Steam na czystym koncie testowym, sprawdź start, lobby Steam,
   zaproszenia (F2), relay — u siebie, potem u znajomego z innej sieci.

---

## Faza 6 — osiągnięcia i statystyki (opcjonalnie, ale polecane przed premierą)

Obecnie w kodzie **nie ma** achievementów — to do dodania. Steam definiuje je w panelu
(**Stats & Achievements → New Achievement**), a gra wywołuje je przez GodotSteam:

```gdscript
# Steam (przez singleton "Steam"): Steam.setAchievement("ACH_...") ; Steam.storeStats()
```

Proponowane proste osiągnięcia bazujące na istniejących systemach (hałas, Stalker, boss, bronie):
- „Pierwszy kontakt" — zabij pierwszego Trzoska.
- „Cisza to złoto" — ukończ misję bez alarmu.
- „Przesterowanie" — użyj Q, by ściągnąć Stalkera z drużyny.
- „Ktoś to słyszy" — obudź Stalkera strzałem SPECTER-1.
- „Matka" — pokonaj Żyłę (boss).

## Faza 6a — chmura Steam: postacie na każdym komputerze

Gra nie potrzebuje do tego kodu: Steam sam kopiuje wskazany folder przed startem i po wyjściu (Auto-Cloud). Ustawia się to w Steamworks
App Admin na stronie **Steam Cloud Settings**; opis Valve: <https://partner.steamgames.com/doc/features/cloud>.

Folder zapisów jest stały i nie zależy od nazwy gry (`prototype/scripts/user_dir.gd`). Do chmury idzie **tylko podfolder `characters`**:

| System | Folder gry | Do chmury |
|---|---|---|
| Windows | `%APPDATA%\DeadAir87` | `characters\` |
| Linux, Steam Deck | `$XDG_DATA_HOME/DeadAir87`, a gdy zmiennej nie ma, `~/.local/share/DeadAir87` | `characters/` |

1. **Limity na gracza:** 10 MB (`Byte quota per user` = 10485760) i 500 plików (`Number of files allowed per user`). Komplet 6 postaci z kopiami
   i koszem to ok. 100 plików i kilkaset KB.
2. **Root Paths** — jeden wiersz. Systemu nie zawężaj: Valve ostrzega, że zapisy przypisane do jednego systemu nie przejdą później na inny.

   | Root | Subdirectory | Pattern | OS | Recursive |
   |---|---|---|---|---|
   | `WinAppDataRoaming` | `DeadAir87/characters` | `*` | `[Cross-Platform]` | tak |

3. **Root Overrides** — jeden wiersz, żeby Linux i Steam Deck używały tych samych plików:

   | Original Root | OS | New Root | Add/Replace Path | Replace Path |
   |---|---|---|---|---|
   | `WinAppDataRoaming` | Linux | `LinuxXdgDataHome` | puste | nie |

   Większość systemów nie ustawia `$XDG_DATA_HOME`. Gra bierze wtedy `~/.local/share`, a opis Valve nie mówi, co robi Steam. Sprawdź to w punkcie 5.
   Gdy Steam nie znajdzie plików, wpisz `New Root` = `LinuxHome`, `Add/Replace Path` = `.local/share/DeadAir87/characters`, `Replace Path` = tak.
4. **Save** na dole strony, potem **Publish**.
5. **Próba** na koncie, które ma grę:
   - otwórz `steam://open/console`, wpisz `testappcloudpaths <App ID>` i `set_spew_level 4 4`,
   - zagraj, wyjdź i sprawdź w konsoli, że poszły pliki z `characters`,
   - uruchom grę na drugim komputerze i na Decku: mają być te same postacie,
   - na końcu `testappcloudpaths 0` i `set_spew_level 0 0`. Kłopoty opisuje `logs\cloud_log.txt` w folderze Steama.

**Dlaczego tylko `characters`.** Leżą w nim: lista postaci (`index.cfg`), a dla każdej kryptonim, daty i czas gry (`character.cfg`), profil z XP, perkami
i wyglądem (`profile.cfg`), kampania ze złomem (`progress.cfg`), obejrzane porady, trudność i rekordy (`player.cfg`), do tego kopie `.bak` i kosz
`_trash`. Nic z tego nie zależy od komputera (sprawdzone 2026-12-28). Reszta zostaje na miejscu:

- `settings.cfg` — grafika, rozdzielczość, klawisze, mikrofon, ostatni adres IP. Valve: „Avoid machine-specific configurations such as video settings”.
- `old_saves.cfg` — znacznik, że ten komputer skopiował już zapisy ze starego folderu gry. Na każdym komputerze jest inny stary folder.
- `gfx_ready.cfg`, `sessions/`, `logs/`, `reports/`, pamięć shaderów — dotyczą jednego komputera.

Steam zakłada w folderze własny plik `steam_autocloud.vdf`; gra go pomija. Nowe pole zależne od sprzętu wpisuj do `settings.cfg`, nigdy do plików postaci.

**Demo i pełna gra** zapisują na dysku w tym samym folderze, więc na jednym komputerze postacie z dema są w pełnej grze od razu. Chmurę dwóch App ID
łączy pole `Shared cloud APP ID` (0 = wyłączone). Opis Valve nie mówi, w której aplikacji je wypełnić, i ostrzega, że nie zadziała, dopóki aplikacja
docelowa nie jest wydana. Ustal to z pomocą Steamworks przed premierą dema.

## Faza 7 — Steam Deck i Proton

- Preset **Linux** masz — Steam automatycznie rozpozna wersję Linuksową i uruchomi ją natywnie
  na Decku (najlepsza opcja, bez nakładu Proton).
- Zweryfikuj zgodność: w Steamworks **Decky** lub zwykły test na Steam Decku. Upewnij się, że:
  - sterowanie padakiem działa (mapowanie w Godot — sprawdź akcje pad w `actions.gd`),
  - `Forward+` (Vulkan, używany renderer) działa natywnie na Linuksie i pod Protonem, a karta trzyma 60 kl./s,
  - tekst jest czytelny przy małym oknie (HUD ma skalę — sprawdź `hud.gd`).

---

## Faza 8 — checklista przed premierą (podsumowanie)

- [ ] Steam Direct opłacony, konto bankowe + podatki zweryfikowane.
- [ ] Własny App ID podmieniony w `steam_net.gd` (`APP_ID`) i `steam_appid.txt`.
- [ ] Strona sklepowa kompletna i widoczna ≥2 tyg. przed premierą, a dla Next Fest przed 25 kwietnia 2027.
- [ ] Gra zapisana na Next Fest (do 25 kwietnia 2027), demo i strona wysłane do sprawdzenia (do 10 maja, najpóźniej 24 maja).
- [ ] Build Windows + Linux wyeksportowany, biblioteki `*.dll`/`*.so` obok binarki.
- [ ] W depotach jest zwykła paczka (`build/windows`, `build/linux`), nie debug (`…-debug`).
- [ ] Autorzy i licencje są w depocie (`LICENCJE.txt`: dziś robi go tylko `package_build.sh`, prosto do ZIP-a) i wyjaśniona jest licencja hełmu M1951 (`jaldmic_m1951_72`): oficjalna
      paczka MakeHuman hats04 podaje CC BY, a nagłówek pliku AGPL3 (wygląda na domyślny tekst starego eksportera). Potwierdzić u autora albo wymienić hełm.
- [ ] `steam_appid.txt` **wykluczony** z depotów (lub usunięty z folderu paczki).
- [ ] Upload przez SteamPipe zakończony, build ustawiony na `default`.
- [ ] Test instalacji ze Steam na czystym koncie (start, lobby, overlay F2, relay).
- [ ] *(Opcjonalnie)* Osiągnięcia dodane w panelu i wywoływane w grze.
- [ ] Chmura Steam ustawiona (faza 6a) i sprawdzona na dwóch komputerach.
- [ ] *(Opcjonalnie)* Steam Deck — zweryfikowana zgodność.

---

### Szybka ściąga — co i gdzie zmienić

| Co | Plik | Wartość |
|---|---|---|
| App ID (kod) | `prototype/scripts/steam_net.gd` | `const APP_ID := 480` → własny |
| App ID (test) | `prototype/steam_appid.txt` | `480` → własny (usuń z paczki!) |
| Nazwa gry | `prototype/project.godot` | `config/name="Dead Air '87 Prototype"` → finalna. Zapisy graczy od niej nie zależą |
| Folder zapisów | `prototype/project.godot` | `config/custom_user_dir_name="DeadAir87"` — **nie zmieniać**: gracze straciliby postacie, a chmura ścieżkę |
| Wersja/demo | `prototype/scripts/settings.gd` | `DEMO` / `STORE_URL` ustaw pod wydanie |
| Export | `prototype/export_presets.cfg` | presety Windows/Linux gotowe |
