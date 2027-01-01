extends Control
const Controller := preload("res://scripts/weapon_controller.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const UpgradeGuide := preload("res://scripts/stations/upgrade_guide.gd")
## Wspólny panel siedmiu stanowisk: broń i części, konserwacja, prasa, pirotechnika, pracownia, tokarka oraz szafki.
## Lista broni odpowiada operacjom stanowiska; szczegóły porównują bieżący montaż z podglądem i pokazują pracę drużyny.
## Odblokowania i złom są wspólne, montaż prywatny; zakupy i dostawy rozstrzyga serwer (scrap.gd).
## Otwiera go workshop.gd ([E] przy ławie). Na czas panelu akcje gry są wycięte z InputMap (Settings.block_game_input), więc panel
## czyta własne akcje menu z rejestru (actions.gd: menu_left/right/up/down, menu_accept, menu_back, menu_tab, menu_slot_1/2 —
## klawiatura i D-pad / A / B / RB). Mysz: kafel wybiera, przycisk kupuje.

const UiTheme := preload("res://scripts/ui_theme.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Codex := preload("res://scripts/codex.gd")
const Parts := preload("res://scripts/parts.gd")
const Throwables := preload("res://scripts/throwables.gd")
const ItemIcon := preload("res://scripts/item_icon.gd")
const PerkIcon := preload("res://scripts/perk_icon.gd")
const Perks := preload("res://scripts/perks.gd")
const GunIcon := preload("res://scripts/gun_icon.gd")
const GunStage := preload("res://scripts/gun_stage.gd")
const GunsmithPanel := preload("res://scripts/gunsmith_panel.gd")
const Look := preload("res://scripts/look.gd")
const Sprites := preload("res://scripts/sprites.gd")
const Char3D := preload("res://scripts/char3d.gd")
const Actions := preload("res://scripts/actions.gd")
const Ammo := preload("res://scripts/ammo.gd")
const WeaponDefinition := preload("res://scripts/weapon_def.gd")
const StationKit := preload("res://scripts/station_kit.gd")
const StationNoise := preload("res://scripts/station_noise.gd")
const VuMeter := preload("res://scripts/vu_meter.gd")
const SupplyArt := preload("res://scripts/station_supply_art.gd")
const NotePaletteRef := preload("res://scripts/note_palette.gd")
const SupplyView := preload("res://scripts/stations/supply_view.gd")
const ServiceView := preload("res://scripts/stations/service_view.gd")
const LabView := preload("res://scripts/stations/lab_view.gd")
const LockerView := preload("res://scripts/stations/locker_view.gd")
const CardFx := preload("res://scripts/stations/card_fx.gd")
const BenchView := preload("res://scripts/stations/bench_view.gd")
const DevBoard := preload("res://scripts/stations/dev_board.gd")
const LabArt := preload("res://scripts/station_lab_art.gd")

const GOLD := Color(0.95, 0.8, 0.4)
const COLS := 2
const TILE_W := 150.0
const TILE_H := 46.0
const DETAIL_W := 270.0
## Dodatkowe pola zmieniane przez części, poza podstawową kartą. Jednostki symulacji: 16 px = 1 m.
const PART_METRICS := {
	"ammo_per_shot": ["Ammo per shot", "%d", 1.0], "arc_deg": ["Swing half arc", "%.1f°", 1.0],
	"arm_dist": ["Arming distance", "%.2f m", 1.0 / 16.0], "auto": ["Automatic fire", "bool", 1.0],
	"blast_damage": ["Blast damage", "%.1f", 1.0], "blast_radius": ["Blast radius", "%.2f m", 1.0 / 16.0],
	"charge_time": ["Charge time", "%.2f s", 1.0], "cluster": ["Cluster bomblets", "%d", 1.0],
	"execute_frac": ["Finisher threshold", "%.0f%%", 100.0], "falloff_start": ["Damage falloff starts", "%.2f m", 1.0 / 16.0],
	"flash_light": ["Flash light", "%.2f", 1.0], "flash_size": ["Flash radius", "%.2f m", 1.0 / 16.0],
	"homing": ["Tracking turn rate", "%.1f°/s", 180.0 / PI], "homing_cone": ["Acquisition cone", "%.1f°", 1.0],
	"homing_range": ["Acquisition range", "%.2f m", 1.0 / 16.0], "ignite": ["Burn duration", "%.2f s", 1.0],
	"knock": ["Impact push speed", "%.2f m/s", 1.0 / 16.0], "patch_every": ["Fire patch interval", "%.2f s", 1.0],
	"patch_life": ["Fire patch duration", "%.2f s", 1.0], "pull": ["Pull speed", "%.2f m/s", 1.0 / 16.0],
	"shake": ["Camera shake", "%.2f", 1.0], "speed": ["Projectile speed", "%.2f m/s", 1.0 / 16.0],
	"stun": ["Stun duration", "%.2f s", 1.0], "suppressor": ["Suppressor fitted", "bool", 1.0],
	"wall_pierce": ["Wall penetration", "%.2f m", 1.0 / 16.0], "wear": ["Gun wear", "×%.2f", 1.0],
}
## Karta prasy: modyfikatory naboju (ammo.gd) jako porównanie z nabojem zwykłym — [etykieta, kierunek (1: więcej = lepiej), zapis dodawania].
const AMMO_FIELDS := {
	"damage": ["Damage", 1, "num"], "speed": ["Bullet speed", 1, "num"], "pen": ["Penetration", 1, "num"], "armor_pen": ["Armour bypass", 1, "pct"],
	"falloff_start": ["Full-damage range", 1, "m"], "cam_kick": ["Recoil", -1, "num"], "wear": ["Gun wear", -1, "num"], "ignite": ["Sets on fire", 1, "s"],
	"knock": ["Knock-back", 1, "num"], "stun": ["Stun", 1, "s"], "crit_mult": ["Headshot bonus", 1, "num"],
}
## Dźwięk udanej operacji przy stanowisku (obok potwierdzenia UI): [nagranie, liczba wariantów; 0 = jedno bez numeru].
const STATION_SOUNDS := {"bench": ["mech_mag_in", 3], "service": ["mech_bolt_fwd", 3], "press": ["reload_shell", 3], "pyro": ["item_pickup", 0],
	"lab": ["reload_cell", 2], "lathe": ["mech_bolt_back", 2], "locker": ["velcro", 2]}     # szafka: naszywka na rzep (I6)
## Pracownia i tokarka: droga części broni specjalnej od próbek do montażu.
const LAB_STEPS := ["SAMPLES", "RESEARCH", "SCHEMATIC", "LATHE", "BENCH"]
## Gniazda nazwane inaczej niż wspólne SLOT_NAMES — od E0 planu ulepszeń w parts.gd (Parts.slot_name).
const SLOT_LABELS := Parts.SLOT_LABELS
## Kolejność siatki: bronie od początku, potem do kupienia za złom, na końcu zablokowane do późniejszych stref.
const LIST := [Weapons.M83, Weapons.SPREAD12, Weapons.P64, Weapons.LR7, Weapons.HKM9, Weapons.SRUT8, Weapons.GNIEW4, Weapons.WIDMO1, Weapons.SOKOL6, Weapons.CIEGNO6, Weapons.MACZETA, Weapons.KILOF]

## Kontrolki kart (stations/station_widgets.gd) — aliasy, żeby panel, widoki i testy pisały `Tile`, `ui.Tile` jak dawniej.
const Widgets := preload("res://scripts/stations/station_widgets.gd")
const Coin := Widgets.Coin
const TierBar := Widgets.TierBar
const PaperBar := Widgets.PaperBar
const NewDot := Widgets.NewDot
const CardTile := Widgets.CardTile
const Tile := Widgets.Tile
const StockBar := Widgets.StockBar
const LevelBar := Widgets.LevelBar
const LookView := Widgets.LookView
const Look3DView := Widgets.Look3DView
const LookPortrait := Widgets.LookPortrait
const LookTile := Widgets.LookTile
const PerkTile := Widgets.PerkTile
const SupplyTile := Widgets.SupplyTile
const StationScrim := Widgets.StationScrim

var _open := false
var _stale := false                   ## dane się zmieniły, karta przeliczy się na końcu klatki (`_refresh_soon`)
var _page := 0                        ## 0 = ARMS (bronie i ulepszenia), 1 = SUPPLIES (granaty, miny, narzędzia), 2 = PERKS, 3 = LOOK, 4 = DEVELOPMENT (teczka ROZWÓJ)
var _mode := "bench"                  ## „bench" — ława (ARMS, SUPPLIES), „locker" — szafki osobiste (PERKS, LOOK); od 1.7.349, WORKSHOP_PLAN.md W1
## „service" — stół konserwacji (od 1.7.350, W2): zakładka ARMS bez części i zestawów, tylko czyszczenie i części eksploatacyjne broni
## „press" — prasa elaboracyjna (od 1.7.354, W4): zakładka SUPPLIES z samą amunicją specjalną, zamówienia zamiast zakupu (Scrap.request_order)
## „pyro" — stół pirotechniczny (od 1.7.355, W4b): granaty, miny, ładunki i naboje 40 mm, klawisze 1 / 2 zmieniają zapalnik (ustawienie drużyny)
## „lab" — pracownia elektroniki i próbek (od 1.7.357, W6a): zakładka ARMS z samymi częściami broni specjalnych do zbadania (Scrap.request_research)
## „lathe" — tokarka i szlifierka (od 1.7.358, W6b): części broni specjalnych ze schematów (Scrap.request_machining) i ostrzenie broni białej
const FIRST_PICK := "m83_drum75"        ## pierwszy zakup na ławie: po udanej 1.1 stać na niego, a M-83 ma każdy nowy gracz
## UPGRADES_CLARITY_PLAN.md E1: teczka ROZWÓJ (strona 4) na ławie, w pracowni i przy tokarce
const MODE_PAGES := {"bench": [0, 1, 4], "locker": [2, 3], "service": [0], "press": [1], "pyro": [1], "lab": [0, 4], "lathe": [0, 4]}
const PAGE_NAMES := ["ARMS", "SUPPLIES", "PERKS", "LOOK", "DEVELOPMENT"]
const MODE_GROUP := {"bench": "workshop", "locker": "locker_station", "service": "service_bench", "press": "press_bench", "pyro": "pyro_bench", "lab": "lab_bench",
	"lathe": "lathe_bench"}      ## grupa stanowiska: panel wiąże się przy otwarciu z jego węzłem i zamyka na `left_range` (station.gd)
var _station: Node2D                 ## stanowisko otwartego panelu (station.gd); jego `left_range` zamyka panel
var _open_ms := 0                    ## R5: chwila otwarcia panelu (Time.get_ticks_msec) — czas przy stanowisku do dziennika sesji
var _guide: Control                   ## E7 (UPGRADES_CLARITY_PLAN.md P7): karta „Jak ulepszać broń” przy pierwszej wizycie
var fonts_raised := 0                ## STATION_UX_PLAN.md S0: ile rozmiarów fontu podniósł filtr od otwarcia (test wypisuje — nowe karty nie z 8 pt)
var _first_act_ms := -1              ## R5: chwila pierwszej akcji (zakup, montaż, zamówienie, czyszczenie, perk, wygląd); -1 — jeszcze żadnej
var _reach_check := false            ## pierwsza klatka po otwarciu: sprawdzić, czy gracz w ogóle stoi w zasięgu stanowiska
const CARD_MAX_W := 0.64               ## R1.4: karta przy stanowisku z ujęciem zajmuje najwyżej tyle szerokości ekranu (reszta — stół)
const CARD_MAX_W_BENCH := 0.4          ## BENCH_WORLD_PLAN.md B1: karta ARMS z boku — broń w imadle w szerszym pasie obok
const BENCH_CARD_W := 570.0            ## stała szerokość karty ARMS (przed skalą): ta sama dla każdej broni, treść się w niej mieści
const CARD_EDGE := 24.0                ## odstęp karty z boku od krawędzi ekranu
const StationShot := preload("res://scripts/station_shot.gd")
const WorkBar := preload("res://scripts/stations/work_bar.gd")
const StripLabels := preload("res://scripts/stations/strip_labels.gd")
const MountJob := preload("res://scripts/mount_job.gd")
const CleanJob := preload("res://scripts/clean_job.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")
var _title: Label
var _sup_sel := 0
var _arms_body: HBoxContainer
var _sup_body: HBoxContainer
var _sup_tiles: Array = []            ## kafle zaopatrzenia (SupplyTile) — kolejność = _supply_kinds()
var _sup_grid: GridContainer          ## ława: siatka narzędzi
var _sup_left: VBoxContainer          ## lewa kolumna zaopatrzenia (siatka / regał / skrzynia)
var _shelves: VBoxContainer           ## prasa: regał, półka na kaliber
var _notch: Control                   ## prasa: ząbek etykiety partii pod wybranym pudełkiem
var _crate: PanelContainer            ## stół pirotechniczny: skrzynia z przegrodami
var _crate_grid: GridContainer
var _lid: PanelContainer              ## ramka karty zaopatrzenia (wieko skrzyni przy pirotechnice)
var _sup_paper: PanelContainer
var _s_main: VBoxContainer            ## karta zaopatrzenia: kolumna główna
var _s_side: VBoxContainer            ## karta zaopatrzenia: druga kolumna (prasa — porównanie i hałas)
var _s_blast: Control                 ## pirotechnika: schemat działania w skali
var _s_icon: ItemIcon
var _s_title: Label
var _s_tag: Label
var _s_text: Label
var _sup_note: Label                  ## podpowiedź pod siatką zaopatrzenia ławy: gdzie kupić granaty, miny i amunicję
var _s_fuse: VBoxContainer            ## stół pirotechniczny: przełącznik krótki / średni / długi zapalnik (ustawienie drużyny)
var _s_cmp: VBoxContainer             ## prasa: porównanie naboju z nabojem zwykłym
var _page_btns: Array[Button] = []
var _look_body: HBoxContainer
var _look_sel := 0
var _look_pal := 0                          ## wybrana paleta kolorów (Look.PALETTES) w zakładce LOOK
var _look_face := 0                         ## wybrana karnacja / twarz (Look.FACES) w zakładce LOOK
var _look_head := 0                         ## wybrany dodatek na głowę (Look.HEADS) w zakładce LOOK
var _look_back := 0                         ## wybrany dodatek na plecy (Look.BACKS) w zakładce LOOK
var _pal_row: HBoxContainer
var _pal_btns: Array = []
var _look_tiles: Array = []           ## szafka: wiersze strojów na kartce (locker_view.gd `outfit_rows`)
var _l_view: Control                  ## LookView (arkusz 2D)
var _l_view3: Control                 ## Look3DView (model 3D na żywo) — tworzony przy pierwszym użyciu
var _l_box: VBoxContainer
var _l_action: Button
var _perk_body: HBoxContainer
var _perk_sel := 0
var _perk_slot := 0
var _perk_tiles: Array = []           ## szafka: wiersze perków na kartce (locker_view.gd `perk_rows`)
var _p_action: Button
var _remembered: Dictionary = {}      ## osobny wybór broni dla każdego stanowiska
var _claiming := false
var _sel := 0
var _opt := 0                         ## kursor części w szczegółach broni (indeks w `_options`): klawisze 1 / 2 albo kliknięcie wiersza
var _clean_w := -1                    ## broń czyszczona teraz przy ławie (-1 — żadna); od 1.7.347 czyszczenie kosztuje czas, nie złom
var _clean_t := 0.0                   ## s od początku czyszczenia
var _clean_total := 0.0               ## s potrzebne na całe czyszczenie (Profile.clean_time w chwili startu)
var _mount_w := -1                    ## broń, w której ława w świecie montuje teraz część (SERVICE_WORK_PLAN.md E5); −1 — żadna
var _world_slots: Control             ## B1: nakładka etykiet gniazd broni w imadle
var _head: HBoxContainer              ## nagłówek karty: tabliczka, zakładki, złom
var _head2: HBoxContainer             ## B1: zakładki i złom pod tabliczką — karta ARMS z boku jest węższa niż nagłówek w jednym wierszu
var _glow_nodes: Array = []           ## B1: siatki wybranego gniazda na broni w imadle z poświatą
var _pulled: Dictionary = {}          ## B2: węzeł gniazda broni w imadle → położenie w gnieździe (część wysunięta przy przymiarce)
var _world_tag: PanelContainer        ## B2: karteczka zmian przy części na filcu
var _insp_on := false                 ## B3: oględziny w świecie — broń z imadła przed kamerą
var _insp_k := 0.0                    ## 0 — broń w imadle, 1 — przed kamerą
var _insp_yaw := 0.0
var _insp_pitch := 0.0
var _insp_gun: Node3D                 ## broń, dla której zapamiętano położenie w imadle
var _insp_base := Transform3D()
var _insp_center := Vector3.ZERO      ## środek obrysu broni w jej układzie
const INSP_TIME := 0.3                ## s — wyjęcie z imadła i odłożenie
const TAG_GAP := 8.0                  ## px między karteczką na filcu a etykietą gniazda
const INSP_FILL := 0.92               ## oglądana broń zajmuje tyle szerokości wolnego pasa (obrócona — mniej)
var _world_tag_text: RichTextLabel
var _glow_mat: ShaderMaterial
var _mount_t := 0.0                   ## s od startu montażu w świecie
var _mount_msg: Array = []            ## [tekst, kolor] komunikatu montażu — pokazany, gdy karta wróci
var _prev_mouse := Input.MOUSE_MODE_VISIBLE
var _card: PanelContainer
var _wallet: Label
var _tiles: Array = []
var _arms_paper: PanelContainer       ## karta szczegółów broni (na stole konserwacji formularz na podkładce)
var _jobs := {}                       ## stół konserwacji: wiersze czynności „clean” / „barrel” / „springs” / „sharpen” (Widgets.JobRow, K3)
var _arms_col: VBoxContainer          ## kolumna karty broni: zakładki teczki (konserwacja) i kartka
var _svc_tabs: HFlowContainer         ## stół konserwacji: zakładki teczki — bronie (W / S)
var _svc_head: Widgets.FormHead       ## nagłówek druku karty (konserwacja, pracownia)
var _svc_old := {}                    ## stół konserwacji: klucz broni → stan sprzed czyszczenia (przekreślony wpis), do zamknięcia karty
var _arms_left: VBoxContainer         ## lewa kolumna zakładki broni (kafle, kartka, rulony schematów, szlifierka)
var _arms_side: VBoxContainer         ## prawa kolumna pracowni / tokarki (słoje i odczyt / zlecenie)
var _arms_detail: VBoxContainer       ## zawartość karty broni (kolejność: akta, scena, tytuł…)
var _cork: Control                    ## pracownia: tablica korkowa z łańcuchem kroków
var _dossier_head: Label              ## pracownia: nagłówek akt Obiektu 86
var _redacted: Control                ## pracownia: linia akt z zaczernieniami
var _lab_board: PanelContainer        ## pracownia: tablica PROJEKTY pod kaflami (miejsca badań, schematy, co zostało na każdą broń)
var _lab_board_cap: Label
var _lab_board_rows: VBoxContainer
var _lab_tall := 0.0                  ## pracownia i konserwacja: największa wysokość treści od otwarcia panelu (karta nie skacze przy zmianie broni)
var _grind := false                   ## tokarka: zakładka SZLIFIERKA (LATHE_CLARITY_PLAN.md D1) — ostrze broni białej, kamera na szlifierce
var _printout: PanelContainer         ## pracownia: odczyt części na wydruku (PRINTOUT)
var _printout_head: Label
var _blueprint: Control               ## tokarka: rysunek części z drukarki
var _hold_clean := false              ## czyszczenie trzymane klawiszem: puszczenie przerywa
var _trig_down := {}                  ## STATION_UX_PLAN.md S1 (D6a): stan spustów pada (Actions.menu_trigger) — jedno pociągnięcie, jedno naciśnięcie
var _perk_paper: PanelContainer       ## szafka: kartka KSIĄŻECZKI WOJSKOWEJ (zakładka PERKI, LOCKER_CLARITY_PLAN.md K1)
var _d_stage: Control                 ## ława 3D: wybrana broń z częściami, część spod kursora świeci i wysuwa się z gniazda (gun_stage.gd)
var _d_title: Label
var _d_tag: Label
var _d_panel: VBoxContainer           ## karta stanowiska: konserwacja — paski stanu i zużycia, pracownia / tokarka — droga części
var _d_stats: GridContainer
var _d_tiers: VBoxContainer
var _d_text: Label
var _action: Button
var _msg: Label
var _hint: RichTextLabel              ## taśma z klawiszami pod kartą (StationKit.tape_text)
var _plate: StationKit.StationPlate   ## tabliczka znamionowa stanowiska w nagłówku (tytuł `_title` w środku)
var _drum_plate: StationKit.ScrapPlate  ## blacha licznika złomu (tylko na podkładce)
var _drum: StationKit.DrumCounter     ## licznik złomu z bębnami (`_wallet` zostaje jako ukryta etykieta z kwotą)
var _papers: Array = []               ## karty papierowe (PanelContainer) — pieczątka trafia na widoczną
var _s_vu: HBoxContainer              ## karta zaopatrzenia: VU-metr hałasu z podpisem (§5a)
var _s_vu_meter: VuMeter
var _s_vu_text: Label
var _knock_prev := 0.0                ## d7: poprzednia wartość knock_flash (zbocze = stuknięcie)
var _knock_label: Label               ## napis dźwięku z kierunkiem (nakładka poza układem karty)
var _msg_t := 0.0
var _bank_shown := -1                 ## kwota w portfelu na ekranie (odlicza do Scrap.bank po zakupie)
var _wallet_tween: Tween
var _workbench: GunsmithPanel
var _legacy_stage: GunStage
var _shade: StationScrim              ## tło pod kartą: winieta z wolnym pasem na stół albo pełna zasłona (R1.3)
## I2: przenikanie karty ławy ARMS pod koniec najazdu kamery na filc — od tej części StationShot.TIME karta zaczyna wchodzić
const REVEAL_FROM := 0.6
var _reveal_t := 0.0                  ## s od otwarcia (przenikanie karty ławy)
var _reveal_cut := false              ## karta ławy wchodzi przenikaniem (bez „Reduce effects”)
## Tryb pracy (SERVICE_WORK_PLAN.md E1): na czas czyszczenia karta zjeżdża za krawędź, kamera pokazuje stół, a na ekranie zostaje pasek faz
const SLIDE_TIME := 0.25
const FADE_TIME := 0.18                ## miękkie przejście treści karty (zmiana zakładki, broni, podzakładki teczki)
const FADE_FROM := 0.12                ## alfa, od której nowa treść wchodzi (nie od zera — bez mignięcia pustej karty)
var _fades := {}                       ## węzeł → Tween przejścia (nowe przejście tego samego węzła przerywa poprzednie)
var _slide := 0.0                     ## 0 — karta na miejscu, 1 — za krawędzią
var _card_rest := Vector2.ZERO        ## miejsce karty bez wysunięcia (pas kamery `focus_band` nie jedzie za kartą)
var _work_bar: WorkBar
var _strip_labels: StripLabels                ## podpisy części broni rozłożonej w świecie (STRIP_VIEW_PLAN.md)
var _strip_on := false                        ## oględziny części ([C] na karcie konserwacji)
var _strip_notes := {}                        ## wymiana lufy: „old” / „new” → dopiski pod podpisem
var _bench_slot := ""
var _session := 0
var _selection_revision := 0
var _pending_part: Dictionary = {}
var _buying := -1

var _v_supply = SupplyView.new(self)          # widok stanowiska (stations/supply_view.gd)
var _v_service = ServiceView.new(self)          # widok stanowiska (stations/service_view.gd)
var _v_lab = LabView.new(self)          # widok stanowiska (stations/lab_view.gd)
var _v_locker = LockerView.new(self)          # widok stanowiska (stations/locker_view.gd)
var _v_bench = BenchView.new(self)          # widok stanowiska (stations/bench_view.gd)
var _v_dev = DevBoard.new(self)          # teczka ROZWÓJ (stations/dev_board.gd, UPGRADES_CLARITY_PLAN.md E1)
var _dev_body: VBoxContainer
var _dev_tall := 0.0                  ## teczka: największa wysokość treści od otwarcia (karta nie skacze przy zmianie podzakładki)
var _v_fx = CardFx.new(self)          # efekty karty: portfel, udana operacja, pukanie (stations/card_fx.gd)

func _ready() -> void:
	add_to_group("workshop_ui")
	add_to_group("stick_menu")
	add_to_group("gun_cards")
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade = StationScrim.new()
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_shade)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UiTheme.station_box())
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.draw.connect(func() -> void:
		if _clipboard():
			Widgets.draw_clipboard(_card))
	add_child(_card)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	_card.add_child(root)
	# nagłówek: tytuł, portfel
	var head := HBoxContainer.new()
	_title = UiTheme.heading("WORKSHOP", 16, UiTheme.TEXT)
	_plate = StationKit.StationPlate.new(_title)
	head.add_child(_plate)
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(fill)
	for pi in PAGE_NAMES.size():
		var pb := Button.new()                                 # zakładki ARMS / SUPPLIES / PERKS / LOOK / DEVELOPMENT (Tab przełącza)
		pb.text = PAGE_NAMES[pi]
		pb.toggle_mode = true
		pb.focus_mode = Control.FOCUS_NONE
		pb.add_theme_font_size_override("font_size", 9)
		pb.pressed.connect(_set_page.bind(pi))
		head.add_child(pb)
		_page_btns.append(pb)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(10, 0)
	head.add_child(gap)
	_wallet = UiTheme.label("", 11, GOLD, HORIZONTAL_ALIGNMENT_RIGHT)       # kwota w tekście (ukryta): licznik bębnowy pokazuje ją cyframi
	_wallet.visible = false
	head.add_child(_wallet)
	_drum = StationKit.DrumCounter.new()
	_drum.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_drum_plate = StationKit.ScrapPlate.new(_drum)
	head.add_child(_drum_plate)
	root.add_child(head)
	_head = head
	_head2 = HBoxContainer.new()                             # B1: drugi wiersz nagłówka (zakładki i złom) przy wąskiej karcie ARMS
	_head2.alignment = BoxContainer.ALIGNMENT_END
	_head2.visible = false
	root.add_child(_head2)
	root.add_child(_rule())
	# korpus: siatka broni | szczegóły
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	root.add_child(_scroll_body(body))
	_arms_body = body
	_sup_body = _build_supplies()
	root.add_child(_scroll_body(_sup_body))
	_sup_body.get_parent().visible = false
	_sup_body.visible = false
	_perk_body = _build_perks()
	root.add_child(_scroll_body(_perk_body))
	_perk_body.get_parent().visible = false
	_perk_body.visible = false
	_look_body = _build_look()
	root.add_child(_scroll_body(_look_body))
	# STATION_UX_PLAN.md S0 (U7): szafka w szerokości kart z boku (BENCH_CARD_W), nie siatki kafli — dawniej 644 zamiast 570
	for b: Control in [_perk_body, _look_body]:
		(b.get_parent() as Control).custom_minimum_size.x = 0.0
	_look_body.get_parent().visible = false
	_look_body.visible = false
	_dev_body = _v_dev.build()
	root.add_child(_scroll_body(_dev_body))
	(_dev_body.get_parent() as Control).custom_minimum_size.x = 0.0     # teczka w szerokości karty ARMS (BENCH_CARD_W), nie siatki kafli
	_dev_body.get_parent().visible = false
	_dev_body.visible = false
	_build_arms(root, body)
	# Główna akcja zawsze pod ręką; przewija się treść, nie przycisk zakupu/montażu/odbioru.
	_action.reparent(root)                                   # SUPPLY_CLARITY_PLAN.md Z3: ten sam pasek akcji dla ARMS i zaopatrzenia
	for extra in [_p_action, _l_action]:
		extra.reparent(root)
		extra.visible = false
	root.add_child(_rule())
	_msg = UiTheme.label("", 9, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	root.add_child(_msg)
	var tape := PanelContainer.new()                     # taśma maskująca z klawiszami (§5): nazwy z rejestru akcji, klawisze w ramkach
	tape.add_theme_stylebox_override("panel", StationKit.tape_box())
	tape.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tape.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tape)
	_hint = RichTextLabel.new()
	_hint.bbcode_enabled = true
	_hint.fit_content = true
	_hint.scroll_active = false
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size.x = 606
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_font_size_override("normal_font_size", 8)
	_hint.add_theme_color_override("default_color", UiTheme.TEXT.darkened(0.08))
	_hint.text = StationKit.tape_text(_controls_hint())
	tape.add_child(_hint)
	_strip_labels = StripLabels.new()
	add_child(_strip_labels)
	_work_bar = WorkBar.new()
	_work_bar.stop_pressed.connect(_interrupt_clean)
	add_child(_work_bar)
	_guide = UpgradeGuide.new()
	add_child(_guide)
	_world_slots = Control.new()                             # B1: etykiety gniazd nad bronią w imadle (nakładka pełnego ekranu, bez skali karty)
	_world_slots.name = "WorldSlots"
	_world_slots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world_slots.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_world_slots.visible = false
	add_child(_world_slots)
	_v_service.build_labels()                                # K5: etykiety czynności nad bronią na stole konserwacji
	_v_supply.build_item_labels()                            # Z5: etykiety przedmiotów zaopatrzenia na blacie ławy
	_v_locker.build_world_labels()                           # LOCKER_CLARITY_PLAN.md K3: etykiety naszywek i stroju w szafce
	_v_lab.build_lathe_labels()                              # LATHE_CLARITY_PLAN.md L3: „TOKARKA n / 2” i zlecenia przy wałkach
	_world_tag = PanelContainer.new()                        # B2: karteczka zmian przy części leżącej na filcu
	_world_tag.add_theme_stylebox_override("panel", UiTheme.paper_box())
	_world_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world_tag_text = RichTextLabel.new()
	_world_tag_text.bbcode_enabled = true
	_world_tag_text.fit_content = true
	_world_tag_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	_world_tag_text.scroll_active = false
	_world_tag_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world_tag_text.add_theme_font_size_override("normal_font_size", 13)
	_world_tag_text.add_theme_font_size_override("bold_font_size", 13)      # nazwa części: bez tego drobniejsza niż reszta karteczki
	_world_tag_text.add_theme_color_override("default_color", UiTheme.INK)
	_world_tag.add_child(_world_tag_text)
	_world_tag.rotation_degrees = -2.0
	_world_tag.visible = false
	_world_slots.add_child(_world_tag)
	_knock_label = UiTheme.label("", 12, UiTheme.DANGER)
	_knock_label.modulate.a = 0.0
	add_child(_knock_label)
	Scrap.changed.connect(_refresh_soon)
	Scrap.purchase_result.connect(_on_result)
	Scrap.supply_result.connect(_on_supply_result)
	Scrap.fuse_result.connect(_v_supply._on_fuse_result)
	Scrap.part_result.connect(_on_part_result)
	Scrap.service_result.connect(_on_service_result)
	Scrap.order_result.connect(_on_order_result)
	Scrap.research_result.connect(_on_research_result)
	Scrap.geode_opened.connect(_on_geode_opened)
	Scrap.machining_result.connect(_on_machining_result)
	Profile.changed.connect(_refresh_soon)
	Arsenal.stock_changed.connect(_refresh_soon)
	multiplayer.server_disconnected.connect(_connection_lost)
	multiplayer.connection_failed.connect(_connection_lost)

# ---------------------------------------------------------------- przekazane do widoków stanowisk (stations/*.gd)
# Te same nazwy, po które sięgają panel, widoki i testy; budowa i wypełnianie kart żyją w widokach (STATION_CARDS_PLAN.md E1, R0 / R0b).

func _build_arms(root: VBoxContainer, body: HBoxContainer) -> void:
	_v_bench._build_arms(root, body)
func _build_supplies() -> HBoxContainer:
	return _v_supply._build_supplies()
func _make_shelf(cal: String) -> Control:
	return _v_supply._make_shelf(cal)
func _arrange_supplies() -> void:
	_v_supply._arrange_supplies()
func _make_supply_tile(kd: String, idx: int) -> SupplyTile:
	return _v_supply._make_supply_tile(kd, idx)
func _build_supply_detail() -> Control:
	return _v_supply._build_supply_detail()
func _is_press_kind(k: String) -> bool:
	return _v_supply._is_press_kind(k)
func _is_pyro_kind(k: String) -> bool:
	return _v_supply._is_pyro_kind(k)
func _make_box_tile(kd: String, idx: int) -> SupplyTile:
	return _v_supply._make_box_tile(kd, idx)
func _make_bay_tile(kd: String, idx: int) -> SupplyTile:
	return _v_supply._make_bay_tile(kd, idx)
func _look_code(i: int) -> int:
	return _v_locker._look_code(i)
func _build_look() -> HBoxContainer:
	return _v_locker._build_look()
func _select_palette(pi: int) -> void:
	_v_locker._select_palette(pi)
func _select_look(i: int) -> void:
	_v_locker._select_look(i)

func _act_look() -> void:
	_note_act()
	_v_locker._act_look()

func _refresh_look() -> void:
	_v_locker._refresh_look()
func _build_perks() -> HBoxContainer:
	return _v_locker._build_perks()
func _select_perk(i: int) -> void:
	_v_locker._select_perk(i)
func _perk_slot_of(id: String) -> int:
	return _v_locker._perk_slot_of(id)

func _act_perk() -> void:
	_note_act()
	_v_locker._act_perk()

func _refresh_perks() -> void:
	_v_locker._refresh_perks()

func _select_supply(i: int) -> void:
	if i != _sup_sel:
		Audio.play("ui_click", Audio.BUS_UI, -14.0)
	_sup_sel = i
	_refresh()

# ---------------------------------------------------------------- przekazane do stations/supply_view.gd

func _buy_selected_supply() -> void:
	_v_supply._buy_selected_supply()
func _sup_list() -> Array:
	return _v_supply._sup_list()
func _on_order_result(kind: String, ok: bool, reason: String) -> void:
	_v_supply._on_order_result(kind, ok, reason)
func _on_supply_result(kind: String, ok: bool, reason: String) -> void:
	_v_supply._on_supply_result(kind, ok, reason)
func _fill_noise(k: String) -> void:
	_v_supply._fill_noise(k)
func _fill_blast(k: String) -> void:
	_v_supply._fill_blast(k)
func _step_fuse(d: int) -> void:
	_v_supply._step_fuse(d)
func _set_fuse(k: String, ni: int) -> void:
	_v_supply._set_fuse(k, ni)
func _fill_fuse(k: String) -> void:
	_v_supply._fill_fuse(k)
func _ammo_rows(k: String) -> Array:
	return _v_supply._ammo_rows(k)

# ---------------------------------------------------------------- przekazane do stations/card_fx.gd

func _tick_wallet() -> void:
	_v_fx._tick_wallet()
func _success_fx(vol_db := -4.0, world := true) -> void:
	_v_fx._success_fx(vol_db, world)
func _hub_events() -> void:
	_v_fx._hub_events()

func _clear_children(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()

## Cena kafla: przedmiot — sklep ławy, amunicja — partia w prasie.
func _sup_price(k: String) -> int:
	return Scrap.press_price(k) if Throwables.is_ammo(k) else Throwables.price_of(k)

## Rodzaje do kupienia (z ceną) w kolejności karuzeli: przedmioty, potem amunicja specjalna.
func _supply_kinds() -> Array:
	if _for_sale.is_empty():
		_for_sale.assign(Throwables.SHOP_ORDER.filter(func(k: String) -> bool: return Throwables.price_of(k) > 0))
		_for_sale.make_read_only()
	return _for_sale

static var _for_sale: Array = []             ## wynik `_supply_kinds`: dane stałe, a karta prasy pytała o nie setki razy na krok

func _set_page(p: int) -> void:
	if _mode == "lathe" and p != 4:
		var from_dev := _page == 4
		_page = 0
		if _lathe_has(false) and _lathe_has(true):
			_set_grind(p == 1)
		elif from_dev:
			Audio.play("ui_click", Audio.BUS_UI, -12.0, 1.1)
			_refresh()
		return
	if p == _page:
		_page_btns[p].set_pressed_no_signal(true)
		return
	_page = p
	if p == 4:
		_v_dev.enter()
	Audio.play("ui_click", Audio.BUS_UI, -12.0, 1.1)
	_refresh()
	soften(_page_content())

## Miękkie przejście: świeża treść karty wchodzi z niemal przezroczystej do pełnej w FADE_TIME (wygaszanie z „Reduce effects” —
## od razu). Nowe przejście tego samego węzła przerywa poprzednie; kolor modulacji zostaje, zmienia się tylko alfa.
func soften(node: CanvasItem) -> void:
	if node == null or not is_instance_valid(node):
		return
	var old: Tween = _fades.get(node)
	if old != null and old.is_valid():
		old.kill()
	if Settings.fx_mult() <= 0.0:
		node.modulate.a = 1.0
		return
	node.modulate.a = FADE_FROM
	var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(node, "modulate:a", 1.0, FADE_TIME)
	_fades[node] = tw

## Treść bieżącej strony karty (to, co podmienia [TAB]): ława ARMS — kolumna broni obok stojaka, pozostałe — przewijany korpus strony.
func _page_content() -> CanvasItem:
	if _page == 0 and _mode == "bench" and _workbench.world:
		return _workbench._middle
	var body: Control = [_arms_body, _sup_body, _perk_body, _look_body, _dev_body][clampi(_page, 0, 4)]
	return body.get_parent() as CanvasItem

## Karta „Jak ulepszać broń” na żądanie (przycisk „i” teczki ROZWÓJ albo [V]); zamyka ją [ENTER], [ESC] albo klik jak przy pierwszej wizycie.
func show_guide() -> void:
	_guide.show_card(_menu_key("menu_accept", Actions.pad_mode))
	_place_guide()
	Audio.play("ui_click", Audio.BUS_UI, -12.0, 1.1)

## [TAB] przy tokarce: TOKARKA → SZLIFIERKA (gdy obie mają broń) → ROZWÓJ i z powrotem.
func _lathe_cycle(d: int) -> void:
	var seq: Array = []
	if _lathe_has(false):
		seq.append("lathe")
	if _lathe_has(true):
		seq.append("grind")
	seq.append("dev")
	var cur := "dev" if _page == 4 else ("grind" if _grind else "lathe")
	var nxt := String(seq[posmod(maxi(0, seq.find(cur)) + d, seq.size())])
	if nxt == "dev":
		_set_page(4)
	elif nxt == cur:
		_refresh()
	else:
		_page = 0
		_set_grind(nxt == "grind")

## Tokarka (LATHE_CLARITY_PLAN.md D1): zakładki TOKARKA / SZLIFIERKA na przyciskach stron 0 i 1 — tylko te, na których jest broń z czynnością
## (D2); na start TOKARKA, gdy czeka schemat albo zlecenie, inaczej SZLIFIERKA, gdy któreś ostrze jest tępe.
func _lathe_tabs() -> void:
	var has_lathe := _lathe_has(false)
	var has_grind := _lathe_has(true)
	var both := has_lathe and has_grind
	for pi in 2:
		(_page_btns[pi] as Button).visible = both or (pi == 0 and (has_lathe or has_grind))      # E1: obok zakładki ROZWÓJ zawsze jedna zakładka tokarki
		(_page_btns[pi] as Button).text = ["LATHE", "GRINDER"][pi] if both else ("LATHE" if has_lathe else "GRINDER")
	var dull := false
	for w in LIST:
		if not _v_bench._lathe_ops(int(w), true).is_empty() and Profile.sharpen_time(String(Weapons.def(int(w)).key)) > 0.0:
			dull = true
	var jobs := not Scrap.schematics.is_empty() or not Scrap.lathe.is_empty()
	_grind = has_grind and (not has_lathe or (dull and not jobs))

## Czy zakładka tokarki (`grind` — szlifierki) ma choć jedną broń.
func _lathe_has(grind: bool) -> bool:
	for w in LIST:
		if not _v_bench._lathe_ops(int(w), grind).is_empty():
			return true
	return false

## Zmiana zakładki tokarki: przerwane ostrzenie, wybór od nowa (lista broni jest inna), karta mierzy wysokość od nowa.
func _set_grind(g: bool) -> void:
	if g == _grind or not _lathe_has(g):
		_refresh()
		return
	_stop_clean()
	_hold_clean = false
	_grind = g
	_lab_tall = 0.0
	_sel = _initial_selection()
	_opt = _first_part_opt()
	Audio.play("ui_click", Audio.BUS_UI, -12.0, 1.1)
	_refresh()

## Długie porównania i kolejki pozostają dostępne także w bazowej rozdzielczości 640×360.
func _scroll_body(body: Control) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(TILE_W * COLS + DETAIL_W + 50.0, 250.0)        # +14: marginesy papierowej karty
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	return scroll

# ---------------------------------------------------------------- zakładka ARMS (stations/bench_view.gd)

func _make_tile(w: int, idx: int) -> Tile:
	return _v_bench._make_tile(w, idx)
func _dress_tile(t: CardTile, icon: Control, title: String) -> void:
	_v_bench._dress_tile(t, icon, title)
func _add_price(t: CardTile) -> void:
	_v_bench._add_price(t)
func _add_bar(t: CardTile, bar: Control) -> void:
	_v_bench._add_bar(t, bar)
func _build_detail() -> Control:
	return _v_bench._build_detail()
func _options(w: int) -> Array:
	return _v_bench._options(w)
func _queue_summary(skip_batches := false) -> String:
	return _v_bench._queue_summary(skip_batches)
func _slot_label(key: String, slot: String) -> String:
	return _v_bench._slot_label(key, slot)
func _comparison_rows(d: RefCounted) -> Array:
	return _v_bench._comparison_rows(d)
func _paper_bar(label: String, frac: float, value: String, col: Color, cap := -1.0) -> void:
	_v_bench._paper_bar(label, frac, value, col, cap)
func _first_pick() -> String:
	return _v_bench._first_pick()
func _first_part_opt() -> int:
	return _v_bench._first_part_opt()
func _save_preset() -> void:
	_v_bench._save_preset()
func _refresh_detail(w: int) -> void:
	_v_bench._refresh_detail(w)
func _pick_slot(slot: String) -> void:
	_v_bench._pick_slot(slot)
func _move_slot(direction: int) -> void:
	_v_bench._move_slot(direction)
func _save_current_preset() -> void:
	_v_bench._save_current_preset()
func _present_committed(w: int, before: int) -> void:
	_v_bench._present_committed(w, before)
func _act_state(b: Button, st: String, price: int) -> void:
	_v_bench._act_state(b, st, price)
func _dress_action(b: Button) -> void:
	_v_bench._dress_action(b)
func _paper(inner: Control) -> PanelContainer:
	return _v_bench._paper(inner)
func _stamp(text := "") -> void:
	_v_bench._stamp(text)
func _paper_rule() -> ColorRect:
	return _v_bench._paper_rule()
func _ink_heading() -> Label:
	return _v_bench._ink_heading()
func _rule() -> ColorRect:
	return _v_bench._rule()

# ---------------------------------------------------------------- otwieranie

func is_open() -> bool:
	return _open

## `mode`: „bench" — ława warsztatu (bronie, części, zaopatrzenie), „locker" — szafki osobiste (perki, wygląd). Zakładki spoza trybu są ukryte.
## `cue` — stan napisu przy podejściu (station.gd `approach_cue`, STATION_UX_PLAN.md S2) do dziennika sesji; "" — otwarcie z kodu.
func open(mode := "bench", cue := "") -> void:
	if _open:
		return
	_open = true
	visible = true
	_mode = mode if MODE_PAGES.has(mode) else "bench"
	Scrap.note_station(_mode, cue)                         # dziennik sesji: które stanowiska drużyna naprawdę otwiera (plan układu kryjówki E0)
	_open_ms = Time.get_ticks_msec()
	fonts_raised = 0
	_first_act_ms = -1
	_reveal_t = 0.0
	_reveal_cut = _mode == "bench" and Settings.fx_mult() > 0.0
	_session += 1
	_lab_tall = 0.0
	_v_supply.press_tall = 0.0
	_dev_tall = 0.0
	_bench_slot = ""
	_title.text = {"locker": tr("LOCKER"), "service": tr("MAINTENANCE"), "press": tr("RELOADING PRESS"), "pyro": tr("PYROTECHNICS"), "lab": tr("LAB"), "lathe": tr("LATHE")}.get(_mode, tr("WORKSHOP"))
	_plate.set_station(_mode)
	_arrange_supplies()
	for pi in _page_btns.size():
		(_page_btns[pi] as Button).visible = (MODE_PAGES[_mode] as Array).has(pi) and (MODE_PAGES[_mode] as Array).size() > 1 and _mode != "locker"
		(_page_btns[pi] as Button).text = PAGE_NAMES[pi] if not (pi == 0 and _mode == "lab") else "LAB"
	_drum_plate.visible = _scrap_shown()
	_v_locker.tall = 0.0
	if _mode == "lathe":
		_lathe_tabs()
	_msg.text = ""
	_hint.text = StationKit.tape_text(_controls_hint())
	_sel = _initial_selection()
	_opt = _first_part_opt()
	_bank_shown = -1                                       # po otwarciu portfel od razu pokazuje stan, odlicza dopiero zmianę
	_page = int((MODE_PAGES[_mode] as Array)[0])
	var allowed := _sup_list()
	if not allowed.has(_sup_sel) and not allowed.is_empty():
		_sup_sel = int(allowed[0])
	_slide = 0.0
	_bind_station()
	_set_working(_mode)
	if _mode == "locker":
		_look_sel = Look.outfit_of(Profile.look) * COLS + Look.gender_of(Profile.look)
		_look_pal = Look.palette_of(Profile.look)
		_look_face = Look.face_of(Profile.look)
		_look_head = Look.head_of(Profile.look)
		_look_back = Look.back_of(Profile.look)
		_station_sound("locker_open", 1, -4.0)            # I6: drzwi szafki gracza otwierają się w świecie (station_state3d.gd)
	Settings.block_game_input(true)
	_prev_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE            # w grze celownik zastępuje kursor; panel potrzebuje myszy
	Audio.play("ui_click", Audio.BUS_UI, -10.0)
	_refresh()
	if _first_pick() != "" and _opt >= 0:
		_say(tr("Good first upgrade: 45 more rounds before you have to reload."), UiTheme.OK)
	if (_mode == "bench" or _mode == "lab") and Upgrades.guide_due():
		_guide.show_card(_menu_key("menu_accept", Actions.pad_mode))    # E7: raz na postać — pierwsza część z pracowni albo próbka
		_place_guide()

## E7: karta „Jak ulepszać broń” na środku, w skali karty stanowiska, ale zawsze cała na ekranie (od razu przy otwarciu i co klatkę).
func _place_guide() -> void:
	_guide.reset_size()
	var gs := minf(maxf(1.0, _card.scale.x), minf((size.x - 24.0) / maxf(1.0, _guide.size.x), (size.y - 24.0) / maxf(1.0, _guide.size.y)))
	_guide.scale = Vector2.ONE * gs
	_guide.position = ((size - _guide.size * gs) * 0.5).round()

## Wiąże panel ze stanowiskiem trybu (R0.2, K4): odejście od niego, śmierć albo uśpienie stanowiska wysyła `left_range` i panel się
## zamyka. Gracz poza zasięgiem w pierwszej klatce po otwarciu — panel zamyka się od razu, jak dawniej (`_reach_check`).
func _bind_station() -> void:
	_unbind_station()
	_station = get_tree().get_first_node_in_group(String(MODE_GROUP[_mode])) as Node2D
	if _station == null:
		return
	if _station.has_signal("left_range"):
		_station.connect("left_range", _on_left_range)
	_reach_check = true

func _unbind_station() -> void:
	if _station != null and is_instance_valid(_station) and _station.has_signal("left_range") and _station.is_connected("left_range", _on_left_range):
		_station.disconnect("left_range", _on_left_range)
	_station = null

## Stanowisko, na które patrzy kamera świata (R1, view3d.gd): otwarte stanowisko z ujęciem, poza ławą ARMS na cały ekran; inaczej null.
func focus_station() -> Node2D:
	if not _open or _station == null or not is_instance_valid(_station) or not _station.has_method("focus_frame"):
		return null
	return _station

## Wolny od karty pas ekranu (od–do w ułamku szerokości): tam kamera świata stawia stół. Ława ARMS (karta na cały ekran) — pusty pas.
func focus_band() -> Vector2:
	if not _open or size.x <= 0.0:
		return Vector2.ZERO
	var r := Rect2(_card_rest, _card.size * _card.scale)
	return Vector2(0.0, clampf(r.position.x / size.x, 0.0, 1.0)) if _card_right() else Vector2(clampf(r.end.x / size.x, 0.0, 1.0), 1.0)

## Trwa praca w świecie — czyszczenie na stole konserwacji albo montaż na ławie (E5): kamera w ujęciu pracy, karta zjechała, widać tylko
## pasek faz (D3).
func work_mode() -> bool:
	return _open and ((_mode in ["service", "lathe"] and _clean_w >= 0) or (_mode == "bench" and _mount_w >= 0) or _strip_on)   # L4: ostrzenie przy tarczy

## E5: montaż pokazuje ława w świecie — broń z modelem (od B4 także biała), stanowisko z ujęciem pracy (`shot.work`), ruch włączony (także przełącznik
## „Animacje” karty ARMS); inaczej cięcie (B4): broń w imadle od razu z nową częścią.
func world_mount_ok(w: int) -> bool:
	return Settings.fx_mult() > 0.0 and not (_workbench != null and _workbench.stage.reduced_motion) and _station != null and is_instance_valid(_station) and (_station.get("shot") as Dictionary).has("work") 		and Weapons.is_valid(w) and ResourceLoader.exists(GunModel.DIR + "gun_%s.glb" % String(Weapons.def(w).key)) 		and _local_player() != null

## Montaż zatwierdzony (stan profilu już zapisany): karta zjeżdża, kamera dojeżdża do imadła, ława w świecie zdejmuje starą część
## i osadza nową (station_state3d.gd, mount_table.gd); koledzy widzą to samo z `station_act`. Komunikat i pieczątka — po powrocie karty.
func _start_mount(w: int, before: int, after: int) -> void:
	_mount_w = w
	_mount_t = 0.0
	_mount_msg = [_msg.text, _msg.get_theme_color("font_color")]
	_msg.text = ""
	_strip_notes = _v_bench.swap_notes(w, before, after)
	_set_act(MountJob.act_string(w, before, after))

## Postęp montażu w świecie 0..1 (−1 — nie montujemy) — pasek faz.
func mount_frac() -> float:
	return MountJob.world_phase(_mount_t) if _mount_w >= 0 else -1.0

func _tick_mount(delta: float) -> void:
	if _mount_w < 0:
		return
	_mount_t += delta
	if _mount_t >= MountJob.WORLD_TIME:
		_end_mount()

## Koniec montażu (czas minął albo dowolny klawisz): ława kładzie części na miejsca (`gun|…`), karta wraca z pieczątką „ZAMONTOWANO”.
## `quiet` — zamknięcie panelu w trakcie: bez pieczątki i komunikatu.
func _end_mount(quiet := false) -> void:
	if _mount_w < 0:
		return
	var w := _mount_w
	_mount_w = -1
	_set_act(CleanJob.gun_act(w))
	if quiet:
		return
	_workbench.stamp_fitted()
	if not _mount_msg.is_empty() and String(_mount_msg[0]) != "":
		_say(String(_mount_msg[0]), _mount_msg[1])
	_refresh()

## Broń rozłożona na części u tego gracza (strip_view.gd) albo null — broń bez takiego widoku, inne stanowisko, jeszcze się wczytuje.
func _strip() -> Variant:
	var st = _bench_state()
	var v = st.get("strip") if st != null else null
	return v if v != null and is_instance_valid(v) else null

## Oględziny części ([C]): karta zjeżdża, broń ze stołu rozchodzi się przed kamerą.
func _strip_look(on: bool) -> void:
	var st = _bench_state()
	if on == _strip_on or (on and (st == null or _clean_w >= 0)):
		return
	var ok: bool = st != null and st.strip_look(on)
	_strip_on = on and ok
	if on and ok:
		_station_sound("mech_bolt_back", 2, -12.0)
	elif not on:
		_station_sound("mech_bolt_fwd", 3, -12.0)

## Taśma klawiszy oględzin.
func _strip_hint() -> String:
	var pad := Actions.pad_mode
	return StationKit.tape_order([StationKit.tape_entry("rows", tr("%s part") % _nav_cap(pad)),
		StationKit.tape_entry("act", tr("%s closer") % _cap("menu_accept", pad)), StationKit.tape_entry("extra", tr("%s names") % _cap("menu_details", pad)),
		StationKit.tape_entry("extra", tr("right stick: turn") if pad else tr("drag: turn")), StationKit.tape_entry("close", tr("%s back") % _cap("menu_back", pad))])

## Podpisy części w kadrze pracy: rzut tego samego kadru, w którym stoi kamera (view3d.gd prowadzi ją tą samą wagą, StationShot.TIME).
func _sync_strip(delta: float) -> void:
	var v = _strip()
	if v == null or not v.shown():
		_strip_labels.present(null, {}, "", {})
		_strip_on = _strip_on and v != null
		return
	if _strip_on:
		_strip_labels.pad_turn(delta)
	var w := int(LIST[_sel])
	var key := String(Weapons.def(w).key)
	var notes := {}
	if v.swap_new != "" and v.swap_new == v.swap_old:         # „Honed edge”: ta sama głownia, zmienia się krawędź
		notes = {v.swap_new: _strip_notes.get("new", [])}
	elif v.swap_new != "":
		notes = {v.swap_old: _strip_notes.get("old", []), v.swap_new: _strip_notes.get("new", [])}
	elif v.swap_old != "":                                    # część schodzi, a gniazdo zostaje puste: przy niej także to, co się zmienia
		notes = {v.swap_old: (_strip_notes.get("old", []) as Array) + (_strip_notes.get("new", []) as Array)}
	elif Settings.reliability_mult() > 0.0:
		notes = _v_service.wear_notes(v, key)
	_strip_labels.present(v, _station.focus_frame(size.x / maxf(size.y, 1.0), focus_band(), smoothstep(0.0, 1.0, v.k)), tr(String(Weapons.def(w).name)), notes)

## Postęp czyszczenia 0..1 (−1 — nie czyścimy): stół w świecie u czyszczącego idzie z panelem klatka w klatkę (station_state3d.gd).
func clean_frac() -> float:
	return clampf(_clean_t / maxf(_clean_total, 0.001), 0.0, 1.0) if _clean_w >= 0 else -1.0

## Przerwanie czyszczenia ([ENTER], [ESC], klik w pasek faz): broń się składa, karta wraca, postęp przepada.
func _interrupt_clean() -> void:
	if _clean_w < 0:
		return
	_hold_clean = false
	_stop_clean()
	_say(tr("Interrupted — start again to finish."), UiTheme.MUTED)
	_refresh()

## Strona karty przy stanowisku z ujęciem: z danych stanowiska (`shot.card`: „left” / „right”), domyślnie po prawej.
func _card_right() -> bool:
	if _station == null or not is_instance_valid(_station):
		return true
	return String((_station.get("shot") as Dictionary).get("card", "right")) != "left"

func _on_left_range() -> void:
	close()

## Zmiana mapy (view3d.gd `_release_guns`): zamknięta karta nie trzyma ostatnio oglądanej broni.
func drop_guns() -> void:
	if not _open:
		_workbench.stage.clear()
		_legacy_stage.clear()

func close() -> void:
	if not _open:
		return
	_v_service.hide_labels()
	_guide.dismiss()
	_v_supply.hide_items()                                   # Z5: blat ławy bez przedmiotów zaopatrzenia
	_v_locker.hide_world()                                   # K3: szafka pokazuje to, co gracz nosi
	_unbind_station()
	if _mode == "locker":
		_station_sound("locker_close", 1, -4.0)           # przed `_set_working("")` — dźwięk jeszcze przy szafkach
	_set_working("")
	# R5: ile gracz był przy stanowisku i po ilu sekundach zrobił pierwszą rzecz (-1 — nic) — czy zbliżenie kamery (R1) pomaga, czy spowalnia
	Scrap.note_station_end(_mode, (Time.get_ticks_msec() - _open_ms) / 1000.0, (_first_act_ms - _open_ms) / 1000.0 if _first_act_ms >= 0 else -1.0)
	_remembered[_mode] = _sel
	_svc_old.clear()
	_session += 1
	_end_mount(true)
	_strip_look(false)
	_strip_labels.present(null, {}, "", {})
	_insp_on = false
	_insp_k = 0.0
	if _insp_gun != null and is_instance_valid(_insp_gun):
		_insp_gun.transform = _insp_base                        # B3: broń wraca do imadła od razu
	_workbench.stage.set_rendering(false)
	_legacy_stage.set_rendering(false)
	_stop_clean()
	_open = false
	visible = false
	Settings.block_game_input(false)
	Input.mouse_mode = _prev_mouse
	Audio.play("ui_click", Audio.BUS_UI, -10.0)

func _process(delta: float) -> void:
	if not _open:
		return
	_msg_t = maxf(0.0, _msg_t - delta)
	if _msg_t <= 0.0:
		_msg.text = ""
	# panel zamyka się, gdy gracz odejdzie od stanowiska albo zginie (`left_range`, _bind_station), stanowisko zniknie albo misja się
	# zmieni (przerwane czyszczenie trzeba zacząć od nowa)
	if _station == null or not is_instance_valid(_station) or not NoiseMgr.safe_zone or (_reach_check and not bool(_station.get("local_in_range"))):
		close()
		return
	_reach_check = false
	tick_clean(delta)
	_tick_mount(delta)
	_hub_events()
	var hud := get_parent() as Control
	if hud != null:
		size = hud.size
	# Ława 3D ma stałą skalę ×1,4; pozostałe stanowiska dostają tyle samo, ile zmieści szerokość ekranu (dawniej ×1 — drobny tekst
	# w ~46% szerokości ekranu). Wysokość przewijanej treści liczona już w jednostkach skali, żeby karta nie wyszła poza ekran.
	var immersive := _mode == "bench" and _page == 0
	# R1.4: przy stanowisku z ujęciem na stół karta stoi z boku (CARD_MAX_W szerokości ekranu), a w wolnym pasie kamera świata
	# pokazuje stół (view3d.gd); od B1 (BENCH_WORLD_PLAN.md) także ława ARMS — broń w imadle zamiast podglądu. Skala nie schodzi poniżej ×1
	# (tekst ≥ 12 px, UI_PLAN.md).
	var aside := _station != null and _station.has_method("focus_frame")
	# SERVICE_CLARITY_PLAN.md K1: stół konserwacji jak ława — karta z boku tej samej szerokości, broń na płótnie w szerszym pasie obok
	# SUPPLY_CLARITY_PLAN.md Z1: zakładka ZAOPATRZENIE ławy też — ta sama karta i to samo ujęcie co ARMS (TAB nie rusza kamery)
	var sup_side := _mode == "bench" and _page == 1
	# LATHE_CLARITY_PLAN.md L1: tokarka też — tokarka (szlifierka) od frontu w szerszym pasie obok karty
	# LAB_CLARITY_PLAN.md P1: pracownia jak tokarka — biurko od frontu obok karty; PRESS_CLARITY_PLAN.md P1: prasa tak samo
	# PYRO_CLARITY_PLAN.md P1: stół pirotechniczny jak prasa
	# LOCKER_CLARITY_PLAN.md K1: szafka też — otwarta szafka gracza w szerszym pasie obok karty
	var side := immersive or (_mode == "service" and _page == 0) or sup_side or _mode in ["lathe", "lab", "press", "pyro", "locker"] or _page == 4
	var fit_w := size.x * (CARD_MAX_W_BENCH if side else CARD_MAX_W) if aside else size.x - 48.0
	# karta ARMS ma jedną szerokość dla każdej broni (dawniej rosła z treścią — M-83 z długim nabojem i kreskami szersza od reszty)
	_card.custom_minimum_size.x = BENCH_CARD_W if side else 0.0
	var card_scale := clampf(fit_w / maxf(1.0, _card.get_combined_minimum_size().x), 1.0, 1.4)
	for body in [_arms_body, _sup_body, _perk_body, _look_body, _dev_body]:
		var tall := clampf(size.y / card_scale - 156.0, 150.0, 400.0)      # 156: nagłówek z tabliczką, dźwignia, komunikat, taśma, odstępy
		if _mode in ["lab", "service", "lathe"] and body == _arms_body:
			_lab_tall = maxf(_lab_tall, body.get_combined_minimum_size().y)
			tall = minf(tall, maxf(150.0, _lab_tall))     # pracownia i konserwacja: karta na wysokość treści (dawniej ~1/4 pustego pasa nad przyciskiem)
		elif body == _dev_body and body.visible:
			# E1: teczka bez przewijania — karta na wysokość treści (największa od otwarcia), w granicach ekranu
			_dev_tall = maxf(_dev_tall, body.get_combined_minimum_size().y)
			tall = clampf(_dev_tall, 150.0, maxf(150.0, size.y / card_scale - 120.0))
			if _mode == "bench":
				# na ławie teczka ma wysokość karty BROŃ i ZAOPATRZENIA (wzór `bench_h`) — [TAB] nie zmienia rozmiaru karty
				var dev_over := maxf(60.0, _card.size.y - (body.get_parent() as Control).size.y)
				tall = clampf(size.y / card_scale - dev_over - 14.0, 150.0, 620.0)
		elif sup_side and body == _sup_body:
			# Z1: karta zaopatrzenia ma wysokość karty ARMS (ten sam wzór co `bench_h`) — góra karty i pasek akcji nie skaczą przy TAB
			var sup_over := maxf(118.0, _card.size.y - (body.get_parent() as Control).size.y)
			tall = clampf(size.y / card_scale - sup_over - 14.0, 150.0, 620.0)
		elif _mode in ["press", "pyro"] and body == _sup_body:
			# PRESS_CLARITY_PLAN.md P1: karta zamówienia na wysokość treści (jak pracownia), bez skoku przy zmianie kalibru
			_v_supply.press_tall = maxf(_v_supply.press_tall, body.get_combined_minimum_size().y)
			tall = minf(tall, maxf(150.0, _v_supply.press_tall))
		elif _mode == "locker" and body in [_perk_body, _look_body] and body.visible:
			# K1: karta szafki na wysokość treści — największa z obu zakładek (TAB nie przesuwa paska akcji)
			_v_locker.tall = maxf(_v_locker.tall, body.get_combined_minimum_size().y)
			tall = minf(tall, maxf(150.0, _v_locker.tall))
		(body.get_parent() as ScrollContainer).custom_minimum_size.y = tall
	var overhead := maxf(118.0, _card.size.y - _workbench.size.y)
	var bench_h := clampf(size.y / card_scale - overhead - 14.0, 190.0, 620.0)
	_workbench.custom_minimum_size = Vector2(440.0, bench_h) if _workbench.world else Vector2(clampf(size.x / card_scale - 34.0, 606.0, 1050.0), bench_h)
	_card.scale = Vector2.ONE * card_scale
	# Kontener sam się nie kurczy: po wyższej stronie (zaopatrzenie, inne stanowisko) karta ławy ×1,4 wychodziła poza ekran.
	if not _card.size.is_equal_approx(_card.get_combined_minimum_size()):
		_card.reset_size()
	var centered := ((size - _card.size * card_scale) * 0.5).round()
	if aside:
		var cw := _card.size.x * card_scale
		centered.x = roundf(size.x - cw - CARD_EDGE) if _card_right() else CARD_EDGE
		# STATION_UX_PLAN.md S0 (D3a): góra karty z boku w jednym miejscu na każdym stanowisku — wzrok nie szuka nagłówka na nowo
		# (dawniej środek wysokości wg treści: od 1% do 28% wysokości ekranu)
		centered.y = minf(StationKit.CARD_TOP, maxf(0.0, roundf(size.y - _card.size.y * card_scale)))
	_card_rest = centered
	if _guide.visible:
		_place_guide()
	_slide = move_toward(_slide, 1.0 if work_mode() else 0.0, 1.0 if Settings.fx_mult() <= 0.0 else delta / SLIDE_TIME)
	var out := (size.x - centered.x + 12.0) if _card_right() else -(centered.x + _card.size.x * card_scale + 12.0)
	_card.position = centered + Vector2(roundf(out * ease(_slide, 2.2)), 0.0)
	if _mount_w >= 0 and work_mode():
		_work_bar.show_progress(mount_frac(), size, false, "mount")
	elif _strip_on:
		_work_bar.show_progress(0.0, size, false, "look", _strip_hint())
	else:
		var sv = _strip()
		var apart: bool = sv != null and sv.mode == "clean"
		if apart and _mode == "lathe":
			_work_bar.full_ends = sv.job.sharpen_ends()
		_work_bar.show_progress(clean_frac() if work_mode() else -1.0, size, _hold_clean, ("sharpen_full" if apart and sv.job.full else "sharpen") if _mode == "lathe" else ("clean" if not apart
			else ("strip" if sv.job.full else "strip_field")), tr("%s names") % _cap("menu_details", Actions.pad_mode) if apart else "")
	_sync_strip(delta)
	_shade.full = not aside or focus_band().y - focus_band().x < StationShot.MIN_BAND
	_shade.card = Rect2(_card.position, _card.size * card_scale)
	_shade.queue_redraw()
	# I2: na ławie ARMS najpierw widać najazd kamery na prawdziwy filc ławy (z bronią gracza w imadle, I1), karta wchodzi pod koniec
	_reveal_t += minf(delta, 1.0 / 30.0)              # przycięcie przy otwarciu (budowa podglądu) nie przeskakuje przejścia
	var reveal := smoothstep(REVEAL_FROM, 1.0, _reveal_t / StationShot.TIME) if immersive and _reveal_cut else 1.0
	_card.modulate.a = reveal
	_shade.modulate.a = reveal * (1.0 - _slide)
	_world_slots.visible = immersive and _workbench.world and not work_mode() and reveal > 0.98
	_world_inspect(delta, immersive and not work_mode())
	var apart = _strip()                                       # broń wraca z rozłożenia do imadła — etykiety dopiero przy niej
	_world_slots.visible = _world_slots.visible and _insp_k <= 0.0 and not (apart != null and apart.shown())
	_world_glow(immersive and not work_mode() and _insp_k <= 0.0)
	_world_preview(immersive and not work_mode() and _insp_k <= 0.0)
	_v_service.sync_labels()
	_v_supply.sync_items()
	_v_locker.sync_world()
	_v_lab.sync_lathe_labels()

func _exit_tree() -> void:
	if _open:
		Settings.block_game_input(false)
		Input.mouse_mode = _prev_mouse

# ---------------------------------------------------------------- sterowanie

## Linia sterowania pod panelem: klawisze z rejestru akcji, a gdy jest pad — jego przyciski. Tekst podaje widok stanowiska (`hint`, R0b).
func _controls_hint() -> String:
	return _hint_view().hint(Actions.pad_mode)

## Widok, który opisuje sterowanie bieżącego stanowiska i zakładki.
func _hint_view() -> RefCounted:
	if _page == 4:
		return _v_dev
	match _mode:
		"bench":
			return _v_bench if _page == 0 else _v_supply
		"press", "pyro":
			return _v_supply
		"service":
			return _v_service
		"lab", "lathe":
			return _v_lab
		"locker":
			return _v_locker
	return _v_bench

## Klawisze nawigacji (strzałki / WASD albo D-pad) w ramce klawisza taśmy sterowania.
func _nav_cap(pad: bool) -> String:
	return StationKit.KEY_OPEN + ("D-PAD" if pad else Actions.cluster(["menu_up", "menu_left", "menu_down", "menu_right"]).to_upper()) + StationKit.KEY_CLOSE

## Nazwa klawisza oznaczona dla taśmy sterowania (StationKit.tape_text rysuje ją w ramce klawisza).
func _cap(id: String, pad: bool) -> String:
	return StationKit.KEY_OPEN + _menu_key(id, pad) + StationKit.KEY_CLOSE

func _menu_key(id: String, pad: bool) -> String:
	return Actions.text(id, true, Actions.DEV_PAD if pad else Actions.DEV_KEY).to_upper()

## Krok zaznaczenia z akcji menu (strzałki / WASD / D-pad): ±1 w poziomie, ±COLS w pionie, 0 = to nie nawigacja.
func _nav_step(event: InputEvent) -> int:
	if event.is_action_pressed("menu_left"):
		return -1
	if event.is_action_pressed("menu_right"):
		return 1
	if event.is_action_pressed("menu_up"):
		return -COLS
	if event.is_action_pressed("menu_down"):
		return COLS
	return 0

## Następny kafel w kierunku kroku wg położenia na ekranie (StationKit.spatial_step).
func _spatial_step(tiles: Array, vis: Array, cur: int, step: int) -> int:
	return StationKit.spatial_step(tiles, vis, cur, step)

## Krok `_nav_step` z zamienionymi osiami (STATION_UX_PLAN.md S1): ±1 ↔ ±COLS. Prasa i pirotechnika liczą krok jak dawniej (±1 — wiersz,
## ±COLS — zakładka), a klawisze idą tak, jak leżą elementy: W / S po wierszach, A / D po zakładkach.
func _transpose(step: int) -> int:
	if absi(step) == 1:
		return step * COLS
	return signi(step) if absi(step) == COLS else step

## Lewy drążek pada prowadzi zaznaczenie otwartej karty (input_setup.gd, grupa „stick_menu”).
func stick_open() -> bool:
	return _open

## Przytrzymany drążek powtarza kroki po wierszach i po siatce zaopatrzenia; zakładki i gniazda (poziomo) idą po jednym na wychylenie.
func stick_repeats(dir: Vector2i) -> bool:
	return dir.y != 0 or _strip_on or (_page == 1 and _mode not in ["press", "pyro"])

## Akcja menu z pociągnięcia spustu jako zdarzenie (LT / RT = 1 / 2 przy D6a); widoki czytają je przez `is_action_pressed` jak klawisz.
func _trigger_event(action: String) -> InputEventAction:
	var a := InputEventAction.new()
	a.action = action
	a.pressed = true
	return a

func _input(event: InputEvent) -> void:
	# S1 (D6a): spust pada daje akcję menu tylko przy wciśnięciu (zbocze); stan spustów liczy się także przy zamkniętym panelu
	var trig := Actions.menu_trigger(event, _trig_down)
	if _open and (event is InputEventJoypadButton or event is InputEventJoypadMotion) and Actions.pad_device >= 0 and event.device != Actions.pad_device:
		get_viewport().set_input_as_handled()              # akcje cudzego pada wycina input_setup.gd (`_bind_panel`); tu odpada „dowolny przycisk” (montaż, oględziny)
		return
	if trig != "":
		event = _trigger_event(trig)
	# I4: każdy klawisz, przycisk pada albo klik kończy montaż na ławie od razu; InputEventAction — spust albo krok lewego drążka
	var press := event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton or event is InputEventAction
	if _open and press and event.is_pressed() and not event.is_echo() and _guide.visible:
		if event is InputEventMouseButton or event.is_action_pressed("menu_accept") or event.is_action_pressed("menu_back"):
			_guide.dismiss()                               # E7: [ENTER] / [ESC] / klik zamyka kartę „Jak ulepszać broń”, reszta czeka
		get_viewport().set_input_as_handled()
		return
	if _open and press and event.is_pressed() and not event.is_echo() and _mount_w >= 0:
		_end_mount()                                       # E5: montaż w świecie — karta wraca; klawisz nic więcej nie robi (karty nie widać)
		get_viewport().set_input_as_handled()
		return
	if _open and _insp_on and event is InputEventMouseMotion and ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) != 0 \
			and get_local_mouse_position().x < focus_band().y * size.x:       # B3: przeciąganie po ławie obraca oglądaną broń
		var rel := (event as InputEventMouseMotion).relative
		_insp_yaw = wrapf(_insp_yaw + rel.x * 0.01, -PI, PI)
		_insp_pitch = clampf(_insp_pitch + rel.y * 0.008, -1.0, 1.0)
		get_viewport().set_input_as_handled()
		return
	if _open and _strip_on and event is InputEventMouse and not _work_bar.get_global_rect().has_point((event as InputEventMouse).position):
		_strip_labels.mouse(event)                         # oględziny części: najazd, obrót, przybliżenie
		get_viewport().set_input_as_handled()
		return
	if _open and _hold_clean and (event is InputEventKey or event is InputEventJoypadButton) and event.is_action_released("menu_accept"):
		_hold_clean = false
		if _clean_w >= 0:                                  # czynność w czasie trzymana klawiszem: puszczenie przerywa (ST-02)
			_stop_clean()
			_say(tr("Interrupted — hold to finish."), UiTheme.MUTED)
			_refresh()
		get_viewport().set_input_as_handled()
		return
	if not _open or not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventAction) or not event.is_pressed() or event.is_echo():
		return
	if (_strip_on or (work_mode() and _strip() != null)) and event.is_action_pressed("menu_details"):
		StripLabels.StripView.names_on = not StripLabels.StripView.names_on      # [V] — nazwy części
		get_viewport().set_input_as_handled()
		return
	if _strip_on:
		if not _strip_labels.key(event):
			_strip_look(false)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("menu_tab") or event.is_action_pressed("menu_tab_prev"):
		var pages: Array = MODE_PAGES[_mode]
		if _mode == "lathe":
			_lathe_cycle(1 if event.is_action_pressed("menu_tab") else -1)       # D1: TAB przełącza TOKARKA / SZLIFIERKA, E1: i ROZWÓJ
		else:
			_set_page(int(pages[posmod(pages.find(_page) + (1 if event.is_action_pressed("menu_tab") else -1), pages.size())]))
		get_viewport().set_input_as_handled()
		return
	var step := _nav_step(event)
	var accept := event.is_action_pressed("menu_accept")
	var back := event.is_action_pressed("menu_back")
	if work_mode():                                        # w trybie pracy karty nie widać: [ENTER] i [ESC] przerywają, reszta nic nie robi
		if accept or back:
			_interrupt_clean()
		get_viewport().set_input_as_handled()
		return
	if _page == 4:
		# E1: teczka ROZWÓJ — w górę / w dół broń, w lewo / w prawo część, 1 / 2 podzakładka, [ENTER] akcja przy tym stanowisku
		if _v_dev.key(event):
			pass
		elif event.is_action_pressed("menu_details"):
			show_guide()                                   # [V] — instrukcja ulepszeń (to samo co przycisk „i”)
		elif accept:
			_v_dev.act()
		elif back:
			close()
		get_viewport().set_input_as_handled()
		return
	if _mode == "bench" and _page == 0:
		# S1 (D5a): W / S część (lista wierszy), A / D gniazdo (kafle w rzędzie), 1 / 2 broń (przełącznik jak slot szafki)
		if event.is_action_pressed("menu_up") or event.is_action_pressed("menu_down"):
			_move_opt(-1 if event.is_action_pressed("menu_up") else 1)
		elif event.is_action_pressed("menu_left") or event.is_action_pressed("menu_right"):
			_move_slot(-1 if event.is_action_pressed("menu_left") else 1)
		elif event.is_action_pressed("menu_slot_1") or event.is_action_pressed("menu_slot_2"):
			_move(-1 if event.is_action_pressed("menu_slot_1") else 1)
		elif event.is_action_pressed("menu_inspect"):
			_inspect()
		elif event.is_action_pressed("menu_details"):
			_workbench._toggle_details()
		elif event.is_action_pressed("menu_alt"):
			_save_current_preset()
		elif accept:
			_act()
		elif back:
			if _insp_on:
				_insp_on = false                                     # B3: [ESC] odkłada broń do imadła, drugi zamyka kartę
			else:
				close()
	elif _page == 3:
		# LOCKER_CLARITY_PLAN.md D9: W / S strój, A / D kolor, 1 / 2 sylwetka
		if _v_locker.look_key(event):
			pass
		elif accept:
			if _v_locker.look_can_act():
				_act_look()
		elif back:
			close()
	elif _page == 2:
		# D9: W / S perk, 1 / 2 slot
		if _v_locker.perk_key(event):
			pass
		elif accept:
			_act_perk()
		elif back:
			close()
	elif _page == 1:
		var nxt := _spatial_step(_sup_tiles, _sup_list(), _sup_sel, step) if step != 0 and _mode not in ["press", "pyro"] else -1
		if _mode == "press" and step != 0:
			_v_supply.press_step(_transpose(step))                # S1: W / S — nabój, A / D — kaliber (zakładki leżą poziomo)
		elif _mode == "pyro" and step != 0:
			_v_supply.pyro_step(_transpose(step))                 # S1: W / S — przedmiot, A / D — grupa
		elif nxt >= 0:
			_sup_sel = nxt
			Audio.play("ui_click", Audio.BUS_UI, -14.0)
			_refresh()
		elif _mode == "pyro" and (event.is_action_pressed("menu_slot_1") or event.is_action_pressed("menu_slot_2")):
			_step_fuse(-1 if event.is_action_pressed("menu_slot_1") else 1)
		elif accept:
			_buy_selected_supply()
		elif back:
			close()
	elif _mode in ["service", "lathe", "lab"] and step != 0:
		# S1 (U4): zakładki broni leżą poziomo nad kartą — A / D broń; wiersze przyrządów i części pionowo — W / S
		if absi(step) == 1:
			_move(step)
		else:
			_move_opt(signi(step))
	elif step != 0:
		_move(step)
	elif _mode == "lab" and event.is_action_pressed("menu_details"):
		_v_lab.crack_geode()                                      # geoda z żyły (DIG_LOOT_PLAN.md K4)
	elif event.is_action_pressed("menu_alt"):
		_save_preset()
	elif (_mode == "service" or _mode == "lathe" and _grind) and event.is_action_pressed("menu_inspect"):
		_strip_look(true)                                         # STRIP_VIEW_PLAN.md E1: broń rozłożona na części
	elif accept:
		var ops2 := _options(int(LIST[_sel]))
		var timed := _opt >= 0 and _opt < ops2.size() and String(ops2[_opt]["slot"]) == "service" and String(ops2[_opt]["id"]) in ["clean", "sharpen"]
		_act()
		_hold_clean = timed and _clean_w >= 0
	elif back:
		close()
	get_viewport().set_input_as_handled()

# ---------------------------------------------------------------- przekazane do stations/bench_view.gd

func _move_opt(d: int) -> void:
	_v_bench._move_opt(d)
func _pick_opt(i: int) -> void:
	_v_bench._pick_opt(i)
func _move(d: int) -> void:
	_v_bench._move(d)
func _select(i: int) -> void:
	_v_bench._select(i)
func _arms_list() -> Array:
	return _v_bench._arms_list()
func _initial_selection() -> int:
	return _v_bench._initial_selection()
func _act() -> void:
	if _page == 1:
		_buy_selected_supply()                              # Z3: pasek akcji na zakładce zaopatrzenia kupuje / zamawia / odbiera
		return
	_v_bench._act()
func _on_result(w: int, ok: bool, reason: String) -> void:
	_v_bench._on_result(w, ok, reason)
func _on_part_result(id: String, ok: bool, reason: String) -> void:
	_v_bench._on_part_result(id, ok, reason)
func _service_advice(w: int) -> Dictionary:
	return StationKit.service_advice(w)

func _wear_ink(wear: float) -> Color:
	return _v_service._wear_ink(wear)
func _fill_service_panel(base: RefCounted, cur: RefCounted) -> void:
	_v_service._fill_service_panel(base, cur)
func _build_lab_lathe(left: VBoxContainer, body: HBoxContainer) -> void:
	_v_lab._build_lab_lathe(left, body)
func _dress_lab_lathe(w: int, o: Dictionary) -> void:
	_v_lab._dress_lab_lathe(w, o)
func _dress_lathe(w: int, o: Dictionary, key: String, part: bool) -> void:
	_v_lab._dress_lathe(w, o, key, part)
func _recolor_printout(root: Node) -> void:
	_v_lab._recolor_printout(root)
func _service_skin(on: bool) -> void:
	_v_service._service_skin(on)
func _fill_lab_chain(key: String, slot: String, id: String) -> void:
	_v_lab._fill_lab_chain(key, slot, id)

## Akcja na wybranej broni: kup broń (zablokowana), a odblokowanej — kup część pod kursorem, zamontuj ją albo wróć do fabrycznej.
## Pierwsza akcja w otwartym panelu (R5): zapamiętuje chwilę tylko raz na otwarcie.
func _note_act() -> void:
	if _open and _first_act_ms < 0:
		_first_act_ms = Time.get_ticks_msec()

# ---------------------------------------------------------------- przekazane do stations/lab_view.gd

func _samples_text(n: int) -> String:
	return _v_lab._samples_text(n)
func _on_machining_result(id: String, ok: bool, reason: String) -> void:
	_v_lab._on_machining_result(id, ok, reason)
func _on_research_result(id: String, ok: bool, reason: String) -> void:
	_v_lab._on_research_result(id, ok, reason)
func _on_geode_opened(res: Dictionary) -> void:
	_v_lab._on_geode_opened(res)

## Lokalny gracz (człowiek, którym steruje ten peer) albo null.
func _local_player() -> Node2D:
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_bot and p.is_multiplayer_authority():
			return p as Node2D
	return null

## R2: gracz pracuje przy stanowisku `m` ("" — odszedł). Replikowane (player.gd `station`) — koledzy widzą go przy stole.
func _set_working(m: String) -> void:
	var me := _local_player()
	if me != null:
		me.set("station", m)
		me.set("station_act", "")

## I1: czynność przy stanowisku — czyszczenie albo broń wybrana na stole konserwacji (clean_job.gd `act_string`, `gun_act`), "" — nic;
## koledzy widzą ją na stole (player.gd `station_act`, station_state3d.gd).
func _set_act(a: String) -> void:
	var me := _local_player()
	if me != null:
		me.set("station_act", a)

## Karta jako druk na podkładce (SERVICE_WORK_PLAN.md E2, E4): konserwacja, pracownia i strona ARMS ławy.
func _clipboard() -> bool:
	# Z1: ZAOPATRZENIE ławy na tej samej podkładce co ARMS; L2: karta zlecenia tokarki; PRESS_CLARITY_PLAN.md P1: karta zamówienia prasy
	return _mode in ["service", "lab", "bench", "lathe", "press", "pyro", "locker"]       # PYRO_CLARITY_PLAN.md P1; LOCKER_CLARITY_PLAN.md D1

## Ktoś dołączył (player.gd `_on_synced`): trwające czyszczenie broni palnej idzie jeszcze raz, z tym, ile już minęło.
func resend_act() -> void:
	if _clean_w >= 0 and work_mode():
		_v_service._send_act()

## Dźwięk stanowiska w świecie, słyszany przez całą drużynę (R2, player.gd `station_sound`); bez gracza — jak dawniej w interfejsie.
func _station_sound(key: String, variants: int, vol_db := -6.0, pitch := 1.0) -> void:
	var me := _local_player()
	if me != null and me.has_method("station_sound") and String(me.get("station")) != "":
		me.station_sound(key, variants, vol_db, pitch)
	elif variants > 0:
		Audio.play_variant(key, variants, Audio.BUS_UI, vol_db, pitch)
	else:
		Audio.play(key, Audio.BUS_UI, vol_db, pitch)

## Kontroler broni lokalnego gracza (masa ekwipunku w nagłówku ławy) albo null.
func _local_wc() -> Node:
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_bot and p.is_multiplayer_authority():
			return p.weapons
	return null

# ---------------------------------------------------------------- przekazane do stations/service_view.gd

func _start_clean(w: int) -> void:
	_v_service._start_clean(w)
func _stop_clean() -> void:
	_v_service._stop_clean()
func tick_clean(delta: float) -> void:
	_v_service.tick_clean(delta)
func _on_service_result(w: int, part: String, ok: bool, reason: String) -> void:
	_v_service._on_service_result(w, part, ok, reason)

func _say(text: String, col: Color) -> void:
	_msg.text = text
	_msg.add_theme_color_override("font_color", col)
	_msg_t = 3.0

# ---------------------------------------------------------------- odświeżanie

## Dane karty się zmieniły (złom, profil, zapas). Jeden zakup ogłasza to do trzech razy, a karta przelicza się raz: w odpowiedzi na zakup
## (`_on_…_result` woła `_refresh()`) albo, gdy to zakup kolegi, na końcu klatki.
func _refresh_soon() -> void:
	if _stale or not _open:
		return
	_stale = true
	_refresh_stale.call_deferred()

func _refresh_stale() -> void:
	if _stale:
		_refresh()

func _refresh() -> void:
	_stale = false
	_refresh_body()
	if _open:
		for b in [_action, _p_action, _l_action]:
			_dress_action(b)
		# BENCH_CLARITY_PLAN.md C4 / SERVICE_CLARITY_PLAN.md K4 / SUPPLY_CLARITY_PLAN.md Z4: taśma ławy, konserwacji i zaopatrzenia zależy od
		# tego, czy czynność jest możliwa — odświeżana razem z kartą (po pasku akcji)
		if (_mode == "bench" and _page == 0) or _mode in ["service", "lathe", "lab", "locker"] or _page == 1 or _page == 4:
			_hint.text = StationKit.tape_text(_controls_hint())
		# STATION_UX_PLAN.md S0 (D2a): po zbudowaniu treści żaden tekst karty, taśmy, komunikatu ani etykiet w świecie nie jest mniejszy niż
		# StationKit.CARD_MIN_PT — widoki stanowisk budują wiersze z literałami 7–10 pt, filtr je podnosi
		fonts_raised += StationKit.floor_fonts(self, StationKit.CARD_MIN_PT, _closed_pages())

## Strony karty schowane przez `_refresh_body`. Tylko ona je pokazuje, a zaraz po niej idzie filtr fontów, więc nic nie wchodzi na ekran
## z małym napisem; przeglądanie wszystkich ok. 800 kontrolek panelu co krok kursora trwało tyle, co reszta karty.
func _closed_pages() -> Array:
	var pages: Array = [_arms_body, _sup_body, _perk_body, _look_body, _dev_body].map(func(b: Control) -> Node: return b.get_parent())
	pages.append(_workbench)
	return pages.filter(func(p: Control) -> bool: return not p.visible)

func _refresh_body() -> void:
	if not _open:
		return
	_tick_wallet()
	for pi in _page_btns.size():
		var on_page := _page
		if _mode == "lathe" and _page != 4:
			on_page = int(_grind) if _lathe_has(false) and _lathe_has(true) else 0
		_page_btns[pi].set_pressed_no_signal(pi == on_page)
	var immersive := _mode == "bench" and _page == 0
	_workbench.visible = immersive
	_shade.visible = true                              # każde stanowisko przygasza scenę jak ława — uwaga na panelu
	_d_stage = _workbench.stage if immersive else _legacy_stage
	_legacy_stage.set_rendering(_page == 0 and not immersive and _mode != "service")      # konserwacja: broń leży na stole w świecie
	if immersive and not _workbench.world:
		_workbench.set_world(true, _world_slots, _world_anchor)        # B1: broń w imadle zamiast podglądu
	# Z1: ZAOPATRZENIE ławy ma nagłówek karty ARMS (dwa wiersze); tokarka (L2) — zakładki TOKARKA / SZLIFIERKA pod tabliczką
	# S0: pracownia też — tabliczka, zakładki i złom w 11 pt nie mieszczą się w jednym wierszu karty BENCH_CARD_W
	_header_rows((_mode == "bench" and _workbench.world) or _mode in ["lathe", "lab"])
	# taśma sterowania zawija się w wąskiej karcie: ława ARMS (dwa wiersze nagłówka), konserwacja (K1) i tokarka mają szerokość karty ARMS
	_hint.custom_minimum_size.x = 460.0 if _head2.visible or (_mode in ["service", "lab"] and _page == 0) or _mode in ["press", "pyro", "locker"] or _page == 4 else 606.0
	_workbench.stage.set_rendering(immersive and not _workbench.world)
	_hint.text = StationKit.tape_text(_controls_hint())
	if _card.get_meta(&"clipboard", not _clipboard()) != _clipboard():      # nowe tło przelicza całą kartę, także takie samo
		_card.set_meta(&"clipboard", _clipboard())
		_card.add_theme_stylebox_override("panel", Widgets.clipboard_box() if _clipboard() else UiTheme.station_box())
	if _drum_plate.plated != _clipboard():
		_drum_plate.plated = _clipboard()
	_drum_plate.visible = _scrap_shown()                      # S3.2: zakładka SZLIFIERKA zmienia się bez ponownego otwarcia
	_arms_body.visible = _page == 0 and not immersive
	_sup_body.visible = _page == 1
	_perk_body.visible = _page == 2
	_look_body.visible = _page == 3
	_dev_body.visible = _page == 4
	_action.visible = _page == 0 or _page == 1              # Z3: zakup zaopatrzenia z tego samego paska co ARMS (miejsce i wysokość)
	_p_action.visible = _page == 2
	_l_action.visible = _page == 3
	for body in [_arms_body, _sup_body, _perk_body, _look_body, _dev_body]:
		body.get_parent().visible = body.visible
	if _page == 4:
		_v_dev.refresh()
		_card.reset_size()
		return
	if _page == 3:
		_refresh_look()
		_card.reset_size()
		return
	if _page == 2:
		_refresh_perks()
		_card.reset_size()
		return
	if _page == 1:
		_refresh_supplies()
		_card.reset_size()
		return
	var arms := _arms_list()
	if not arms.is_empty() and not arms.has(_sel):
		_sel = _initial_selection()
	if not immersive:                                        # ława ma własny stojak w `_workbench`
		for i in _tiles.size():
			(_tiles[i] as Tile).visible = arms.has(i)
	_refresh_detail(int(LIST[_sel]))

func _refresh_supplies() -> void:
	_v_supply._refresh_supplies()

## Jawne oględziny nie oznaczają wyboru fabrycznego elementu do montażu.
func _connection_lost() -> void:
	_pending_part.clear()
	_buying = -1
	if _open:
		close()

func _inspect() -> void:
	var was := _opt
	_opt = -1
	_selection_revision += 1
	if _workbench.world and _mode == "bench" and _page == 0:      # B3: oględziny w świecie — [C] wyjmuje broń z imadła i odkłada
		_insp_on = not _insp_on or was >= 0
		_insp_yaw = 0.35
		_insp_pitch = 0.12
	_refresh()

# ---------------------------------------------------------------- B1: broń w imadle zamiast podglądu (BENCH_WORLD_PLAN.md)

## Broń w imadle ławy w świecie (station_state3d.gd przypięty do węzła ławy) albo null (headless, brak modeli).
func _bench_world_gun() -> Node3D:
	if _station == null or not is_instance_valid(_station) or not _station.has_meta("state3d"):
		return null
	var st = _station.get_meta("state3d")
	return st.bench_gun_node() if st != null and st.has_method("bench_gun_node") else null

## Węzły gniazda `slot` w broni w imadle (części zamontowane w profilu) — [broń, węzły].
func _world_slot_nodes(slot: String) -> Array:
	var gun := _bench_world_gun()
	var w := int(LIST[_sel])
	if gun == null or not Weapons.is_valid(w):
		return [null, []]
	var key := String(Weapons.def(w).key)
	if String(gun.get_meta("key")) != key:                 # wybrana broń jeszcze się wczytuje, w imadle leży poprzednia (`_vise_waits`)
		return [null, []]
	var ids := Parts.decode(key, Profile.fit_code(w))
	return [gun, MountJob.slot_targets(gun, key, MountJob.slot_id(ids, slot), slot)]

## Punkt ekranu (układ panelu) gniazda `slot` broni w imadle z rzutu bieżącego kadru kamery świata; INF — poza kadrem albo brak broni.
func _world_anchor(slot: String) -> Vector2:
	var pair := _world_slot_nodes(slot)
	var gun: Node3D = pair[0]
	if gun == null or size.y <= 0.0:
		return Vector2(INF, INF)
	var p := Vector3.ZERO
	var n := 0
	for node in pair[1]:
		for mi in ([node] if node is MeshInstance3D else []) + (node as Node).find_children("*", "MeshInstance3D", true, false):
			p += (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb().get_center()
			n += 1
	if n > 0:
		p /= float(n)
	else:                                                   # gniazdo bez podzespołu: lufa i wylot na osi przewodu, mechanizm w przekroju bryły
		var w := int(LIST[_sel])
		var key := String(Weapons.def(w).key)
		p = gun.global_transform * GunStage.slot_point(gun, key, Parts.decode(key, Profile.fit_code(w)), slot)
		if not p.is_finite():
			return Vector2(INF, INF)
	var aspect := size.x / size.y
	var fr: Dictionary = _station.focus_frame(aspect, focus_band(), 0.0)
	var q := StationShot.project(p, fr, aspect)
	if q.z <= 0.0:
		return Vector2(INF, INF)
	return Vector2((q.x + 1.0) * 0.5 * size.x, (1.0 - q.y) * 0.5 * size.y)

## Poświata wybranego gniazda na broni w imadle (jak w podglądzie: krawędzie świecą, tekstura czytelna); `on` = false — zdejmuje.
func _world_glow(on: bool) -> void:
	var want: Array = []
	if on and _workbench.world:
		want = _world_slot_nodes(_bench_slot)[1]
	var same := want.size() == _glow_nodes.size()
	if same:
		for i in want.size():
			same = same and want[i] == _glow_nodes[i]
	if same:
		return
	for node in _glow_nodes:
		if is_instance_valid(node):
			for mi in ([node] if node is MeshInstance3D else []) + (node as Node).find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).material_overlay = null
	_glow_nodes = want
	if want.is_empty():
		return
	if _glow_mat == null:
		_glow_mat = ShaderMaterial.new()
		_glow_mat.shader = PipeWarm.shader(GunStage.GLOW_SHADER)
		_glow_mat.set_shader_parameter("strength", 0.3)        # pod ciepłą lampą ławy duża część (bęben) świeciła na biało
	for node in want:
		for mi in ([node] if node is MeshInstance3D else []) + (node as Node).find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_overlay = _glow_mat

## Licznik złomu w nagłówku tylko tam, gdzie karta coś kosztuje: bez szafki (LOCKER_CLARITY_PLAN.md D1) i bez szlifierki (STATION_UX_PLAN.md
## S3.2 — ostrzenie jest darmowe). Tokarka, jej ROZWÓJ i konserwacja zostają: części, badania, lufy i sprężyny kosztują złom.
func _scrap_shown() -> bool:
	return _mode != "locker" and not (_mode == "lathe" and _grind and _page != 4)

## Nagłówek w dwóch wierszach (B1, wąska karta ARMS): zakładki i licznik złomu schodzą pod tabliczkę; inne stanowiska — jeden wiersz.
func _header_rows(two: bool) -> void:
	if _head2.visible == two:
		return
	var from := _head if two else _head2
	var to := _head2 if two else _head
	for n in _page_btns + [_wallet, _drum_plate]:
		if n.get_parent() == from:
			from.remove_child(n)
			to.add_child(n)
	_head2.visible = two

## Stan stanowiska ławy w świecie (station_state3d.gd) albo null.
func _bench_state() -> Variant:
	if _station == null or not is_instance_valid(_station) or not _station.has_meta("state3d"):
		return null
	return _station.get_meta("state3d")

## B2: część pod kursorem karty — id części (z modelem albo bez) wybranej w zamówieniu, która nie jest teraz zamontowana; "" — nic.
func _preview_part() -> String:
	var w := int(LIST[_sel])
	if not Weapons.is_valid(w) or _opt < 0:
		return ""
	var ops := _options(w)
	if _opt >= ops.size():
		return ""
	var o: Dictionary = ops[_opt]
	var slot := String(o["slot"])
	var id := String(o["id"])
	if id == "" or slot in ["preset", "service"] or Profile.fitted(String(Weapons.def(w).key), slot) == id:
		return ""
	return id

## B2: przymiarka na ławie — wybrana część leży na filcu z karteczką zmian, obecna część gniazda wysuwa się lekko z broni.
func _world_preview(on: bool) -> void:
	var st = _bench_state()
	var id := _preview_part() if on and _workbench.world else ""
	if st != null:
		st.set_bench_preview(id)
	# wysunięcie obecnej części gniazda (jak PULL_M w podglądzie)
	var want := {}
	if id != "":
		var dir: Vector3 = MountJob.PULL_DIR.get(_bench_slot, Vector3.UP)
		for node in _world_slot_nodes(_bench_slot)[1]:
			var d := dir
			if _bench_slot != "feed" and ((node as Node3D).get_parent().global_transform.basis * d).normalized().y < -0.5:
				d = -d                                           # broń odwrócona w imadle (B4): wysuwa się w górę
			want[node] = d * 0.025
	for node in _pulled.keys():
		if not want.has(node):
			if is_instance_valid(node):
				(node as Node3D).position = _pulled[node]
			_pulled.erase(node)
	for node in want:
		if not is_instance_valid(node):
			continue
		if not _pulled.has(node):
			_pulled[node] = (node as Node3D).position
		(node as Node3D).position = (_pulled[node] as Vector3) + (want[node] as Vector3)
	# karteczka zmian przy części na filcu
	var pn: Node3D = st.preview_node() if st != null and id != "" else null
	_world_tag.visible = pn != null and _world_slots.visible
	_workbench.felt_tag = _world_tag.visible                 # BENCH_CLARITY_PLAN.md C5: bez karteczki zmiany stoją przy etykiecie gniazda
	if not _world_tag.visible:
		return
	var rec := {}
	for r in (_workbench._payload.get("options", []) as Array):
		if int(r["index"]) == _opt:
			rec = r
	var role := String(rec.get("role", ""))
	# S3.1 (D9a): nazwa, rola i dwie zmiany; cena, stan zakupu i [ENTER] są na pasku akcji tuż pod kartą (do 1.7.869 karteczka je powtarzała)
	var lines: Array = ["[b]%s[/b]%s" % [String(rec.get("name", id)), ("  [color=#%s]%s[/color]" % [UiTheme.INK_MUTED.to_html(false), role]) if role != "" else ""]]
	for d in (rec.get("delta", []) as Array).slice(0, 2):
		var k := int(d[2])                                   # różnica względem obecnego montażu (BENCH_CLARITY_PLAN.md C1); 0 — zmiana bez oceny
		var col: Color = UiTheme.INK_GAIN if k > 0 else (UiTheme.INK_COST if k < 0 else UiTheme.INK_MUTED)
		lines.append("[color=#%s]%s%s %s[/color]" % [col.to_html(false), "▲ " if k > 0 else ("▼ " if k < 0 else ""), d[0], d[1]])
	_world_tag_text.text = "\n".join(lines)
	var box := AABB()
	var first := true
	for mi in pn.find_children("*", "MeshInstance3D", true, false) + ([pn] if pn is MeshInstance3D else []):
		var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	var aspect := size.x / maxf(size.y, 1.0)
	var fr: Dictionary = _station.focus_frame(aspect, focus_band(), 0.0)
	var q := StationShot.project(box.get_center() + Vector3(0.0, 0.0, box.size.z * 0.5), fr, aspect)
	var at := Vector2((q.x + 1.0) * 0.5 * size.x, (1.0 - q.y) * 0.5 * size.y)
	_world_tag.reset_size()
	_world_tag.position = _tag_place(at)

## Miejsce karteczki: pod środkiem części `at`, a gdy zachodzi na etykietę gniazda pod bronią (magazynek, mechanizm) — pod nią; bez miejsca
## na dole — obok niej, po stronie, po której się mieści.
func _tag_place(at: Vector2) -> Vector2:
	var sz := _world_tag.size
	var lo := Vector2(6.0, 6.0)
	var hi := Vector2(focus_band().y * size.x - sz.x - 6.0, size.y - sz.y - 6.0)
	var pos := Vector2(at.x - sz.x * 0.5, at.y + 26.0).clamp(lo, hi)
	for h in _workbench._hotspots:
		var b: Button = h["button"]
		var label := Rect2(b.position, b.size)
		if not b.visible or not _tag_box(pos).intersects(label.grow(TAG_GAP - 1.0)):
			continue
		var tilt := _tag_box(Vector2.ZERO)                      # karteczka leży krzywo: prawy górny róg wystaje ponad `pos`
		var below := label.end.y + TAG_GAP - tilt.position.y
		if below <= hi.y:
			pos.y = below
		else:
			var right := label.end.x + TAG_GAP
			pos.x = right if right <= hi.x else maxf(lo.x, label.position.x - TAG_GAP - tilt.end.x)
	return pos

## Prostokąt karteczki na ekranie razem z przechyleniem.
func _tag_box(pos: Vector2) -> Rect2:
	return Transform2D(_world_tag.rotation, pos) * Rect2(Vector2.ZERO, _world_tag.size)

## B3: oględziny w świecie — broń wychodzi z imadła i unosi się przed kamerę (INSP_TIME), mysz (przeciąganie po ławie) i prawa gałka pada
## obracają ją wokół środka; [C] albo [ESC] odkłada. Wybór części kończy oględziny. Przy „Reduce effects” bez przejścia.
func _world_inspect(delta: float, on: bool) -> void:
	var gun := _bench_world_gun()
	if gun != _insp_gun:                                    # nowa broń w imadle (zmiana wyboru, przebudowa stołu)
		_insp_gun = gun
		_insp_k = 0.0
		if gun != null:
			_insp_base = gun.transform
			var box := AABB()
			var first := true
			for mi in gun.find_children("*", "MeshInstance3D", true, false):
				var b: AABB = GunModel._xf_in(mi as Node3D, gun) * (mi as MeshInstance3D).get_aabb()
				box = b if first else box.merge(b)
				first = false
			_insp_center = box.get_center()
	if _opt >= 0:
		_insp_on = false
	var want := 1.0 if _insp_on and on and gun != null else 0.0
	var k0 := _insp_k
	_insp_k = want if Settings.fx_mult() <= 0.0 else move_toward(_insp_k, want, delta / INSP_TIME)
	if gun == null or not is_instance_valid(gun):
		return
	if _insp_k <= 0.0:
		if k0 > 0.0:
			gun.transform = _insp_base
		return
	var pad := Actions.pad_look()
	if pad.length() > 0.25:
		_insp_yaw = wrapf(_insp_yaw + pad.x * 2.2 * delta, -PI, PI)
		_insp_pitch = clampf(_insp_pitch + pad.y * 1.6 * delta, -1.0, 1.0)
	var aspect := size.x / maxf(size.y, 1.0)
	var fr: Dictionary = _station.focus_frame(aspect, focus_band(), 0.0)
	var eye: Vector3 = fr["eye"]
	var cam: Basis = fr["basis"]
	var parent := gun.get_parent() as Node3D
	var band := focus_band()
	var th := tan(deg_to_rad(float(fr["fov"]) * 0.5))
	var u := (band.x + band.y) - 1.0                        # środek wolnego pasa w −1…1 — broń nie wchodzi pod kartę
	var frac := maxf(0.2, band.y - band.x)
	var length: float = GunStage.stable_bounds(String(Weapons.def(int(LIST[_sel])).key)).size.x
	var dist := maxf(0.35, length / (INSP_FILL * frac * 2.0 * th * aspect))
	var target := eye + cam * Vector3(u * th * aspect * dist, 0.0, -dist)
	var turn := Basis(Vector3.UP, _insp_yaw) * Basis(Vector3.RIGHT, _insp_pitch)
	var b := turn * _insp_base.basis
	var world := Transform3D(b, target - b * _insp_center)
	var local := parent.global_transform.affine_inverse() * world
	var s := smoothstep(0.0, 1.0, _insp_k)
	gun.transform = Transform3D(_insp_base.basis.slerp(local.basis, s), _insp_base.origin.lerp(local.origin, s))
