# Znacznik [E], [H] i [B] nad obiektem (INTERACT_KEY_PLAN)

Stan: **płaski znacznik od 1.7.847**. Wcześniej: narożniki wokół celu (`INTERACT_PLAN.md` I3), a od 1.7.699 do 1.7.846 zardzewiały
klawisz 3D owijany drutem kolczastym (PR #831, opis na końcu).

## Wygląd

Nad wybranym obiektem stoi **ciemny krążek z literą klawisza** i, przy czynnościach na przytrzymanie, **cienki okrągły pasek postępu**.
Pole, litera i krój są te same co klawisz w pasku akcji (`UiTheme.KEYCAP_BG` / `KEYCAP_FG`), kolor postępu jak w pasku pod napisem
(`UiTheme.OK`). Bez podpisu: nazwa akcji i koszt zostają w pasku akcji.

| Stan | Wygląd |
|---|---|
| pojawienie | po 0,15 s przy tym samym celu krążek rośnie z 0,85 do pełnej wielkości (0,14 s) |
| możliwa, naciśnięcie | sam krążek z literą, nieruchomy |
| możliwa, przytrzymanie | dookoła cichy tor paska — widać, że trzeba trzymać |
| naciśnięcie | krążek na chwilę maleje (0,88), litera błyska bursztynem |
| przytrzymanie | pasek rośnie od góry zgodnie z ruchem wskazówek zegara |
| koniec przytrzymania | pełny pasek rozchodzi się i gaśnie (0,28 s) — tylko po potwierdzeniu wyniku (`Interact.complete`) |
| niemożliwa | krążek i litera przygaszone, bez toru |
| [E] przy niemożliwej | czerwona obwódka i litera (0,32 s) |
| stanowisko celu ulepszeń | bursztynowa litera i obwódka (`UPGRADES_CLARITY_PLAN.md` E4) |

„Reduce effects”: bez ruchu (rośnięcia, zmniejszania i rozchodzenia), zostają kolory i pasek.

Rozmiar: średnica 4,4 px świata, najmniej 9 jednostek okna (18 px przy 720p) — w kamerze WIDE krążek nie maleje poniżej czytelności.
Dłuższa nazwa klawisza (`ESC`, `BACKSPACE`, `CIRCLE` na padzie PlayStation) rozciąga krążek w pigułkę, a pasek biegnie po jej obrysie;
litery nie maleją i nie ma skrótów.

## Plan obrazu

Znacznik jest częścią interfejsu: `interact_mark.gd` (`Control`) rysuje się w warstwie ekranu pasków życia i plakietek
(`view3d._bars_layer`, „WorldBars”) — **nad postaciami i pierwszym planem, pod HUD-em**, w rozdzielczości okna. Nie łapie poświaty, mgły,
światła ani skalowania obrazu 3D. Znika w oględzinach broni, na strzelnicy, pod raportem po akcji i z `--nohud`.

Szafa strzelnicy (`range_locker.gd`) ma przy tabliczce ten sam krążek z [F], jako płaski quad w scenie 3D tunelu.

## Położenie

- **Oś pozioma** = środek rzutu modeli celu (`view3d._target_box`), bez modelu — środek strefy `box` oferty.
- **Wysokość** = wierzch obiektu ze strefy oferty w płaszczyźnie gry: górna krawędź `box`, ale najwyżej `SURFACE_PX` = 11 px (ok. 0,9 m)
  nad jej spodem (podłogą); krążek 0,8 px nad nim. Efekt: nad blatem ławy, nad sejfem, nad zwłokami.
- Oferta może podać własny punkt `anchor` (px świata) — dla obiektów, gdzie reguła nie trafi.
- **Pozycja stała**: znacznik stoi w jednym miejscu obiektu i nie reaguje na położenie gracza.
- **Ratowanie**: pasek, odliczanie i imię nad powalonym stoją nad znacznikiem (`world_bars.gd` `DOWN_*`). Kto sam podnosi, widzi postęp
  na znaczniku, więc paska nad rannym nie ma (`Interact.held_subject`); tak samo przy Mimiku, który udaje powalonego.

## [H] i [B] — oględziny broni

| Akcja | Wiązanie | Gdzie |
|---|---|---|
| [H] oględziny | `inspect_weapon`, klawiatura `H` (pad: tylko gdy gracz przypisze przycisk) | broń na ziemi i na stojaku |
| [B] interakcja na padzie | `interact` → `JOY_BUTTON_B` | wszędzie tam, gdzie [E] |
| [B] przytrzymane — oględziny na padzie Classic | `Actions.inspect_by_hold()` (pad bez przycisku oględzin) | broń na ziemi i na stojaku (bez gabloty) |

- **Para [E] + [H]**: dwa krążki obok siebie (1,6 px odstępu), para wyśrodkowana na osi celu. Przy gablocie sam [E] — oba klawisze
  otwierają ten sam panel.
- **Broń zablokowana** (kryjówka, niekupiona): [E] przygaszony z odmową po naciśnięciu, [H] aktywny — oględziny mówią, czego brakuje.
- **Pad Classic**: jeden [B] bez toru (stuknięcie bierze broń). Przytrzymanie: pasek w 0,4 s, widoczny dopiero po 0,1 s, żeby szybkie
  stuknięcie nie migało paskiem; na końcu potwierdzenie i otwarcie oględzin.

Dane: oferta broni (`pickup.gd interact_offer`) ma `"alt": "inspect_weapon"`, gdy klawisz oględzin jest przypisany, i `"alt_hold": true`
na padzie Classic; postęp podaje `weapon_controller.pad_look_progress()` (0..1, −1 bez przytrzymania).

## Testy i zrzuty

- `tools/test_interact.gd` — położenie, obrys i długość paska, stany, odmowa tylko przy niemożliwej, potwierdzenie tylko po wyniku (nie po
  puszczeniu przy 50 / 93 / 99%), para [E] + [H], pad Classic, pasek ratowania nad znacznikiem przy każdym „Camera zoom”.
- `tools/shot_interact_key.gd` (`--ekeyshots=KATALOG`, `--ekeystation=GRUPA`, `--ekeyside=PX`, `--ekeylight`, `--ekeyquiet`) — zrzuty
  stanów w oknie na profilu QA.

## Decyzje

1. **Pozycja stała** — znacznik nie odsuwa się od gracza (od 1.7.699).
2. **Płaski krążek zamiast modelu 3D** (2026-12-13) — spójny z paskiem akcji, minimalny; model klawisza, drut kolczasty, wybuch i ich
   generatory usunięte.
3. **Nad postaciami** (2026-12-13) — zmiana wobec 1.7.699, gdzie klawisz stał między meblem a graczem i znikał za jego plecami.
4. **Bez podpisu** — nazwa akcji i koszt w pasku akcji.
5. **Bez pulsowania i kołysania** — przy ok. 20 px wyglądało jak mruganie (od 1.7.699).

## Historia: klawisz 3D (1.7.699–1.7.846)

Nakładka z Meshy (`key_cap.glb`) z literą `Label3D`, drut kolczasty jako pasek postępu (render z Blendera w `key_ring.png`), poświata,
wybuch z iskrami i czerwone zakłócenie w pięciu shaderach; arkusz inspiracji `art_src/ui/interact_key_ref.png`. Klawisz leżał w obrazie
świata 0,6 m przed płaszczyzną gry, więc gracz stojący w osi obiektu go zasłaniał, a litery powyżej jednej malały do nieczytelnych.
Kod i generatory są w historii gita przed 1.7.847 (`scripts/interact_mark3d.gd`, `tools/blender_key_cap.py`,
`tools/blender_barbed_ring.py`, `tools/gen_interact_key.py`).
