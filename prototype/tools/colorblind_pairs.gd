extends RefCounted
## Wspólne dane filtra „Color vision” (scripts/colorblind_fx.gd) dla testu (tools/test_colorblind.gd) i dopasowania macierzy
## (tools/colorblind_fit.py, dostaje je zrzutem z testu): pary kolorów, które gracz musi odróżnić, oko, którym oceniamy, i granice.
##
## Kolory gry idą ze stałych w jej skryptach, nie z kopii: zmiana koloru w grze sama trafia do testu i do narzędzia. Dopisuj tylko parę,
## w której kolor coś znaczy dla gracza. Para mało różna już dla zdrowego oka (powalony kolega i P3 na rzucie mapy: oba czerwone) potrzebuje
## kształtu, a nie filtra.

const UiTheme := preload("res://scripts/ui_theme.gd")
const Hud := preload("res://scripts/hud.gd")
const Player := preload("res://scripts/player.gd")
const View3D := preload("res://scripts/view3d.gd")
const Hub3D := preload("res://scripts/view3d_hub.gd")
const WeaponView := preload("res://scripts/weapon_view.gd")
const Charger := preload("res://scripts/charger.gd")
const ExitFlare := preload("res://scripts/exit_flare.gd")
const Flare := preload("res://scripts/flare.gd")

const KEEP := 0.9                ## żadna para nie może po filtrze różnić się mniej niż tyle razy to, co bez filtra
const WORLD_MAX := 13.0          ## ΔE: najwięcej, o ile filtr wolno przesunąć barwę z WORLD, dla oka zdrowego i dla każdego z EYES (przy 12 deuteranopia traci ćwierć zysku, a ponad 13 nic nie przybywa)
const FRAME_MAX := 0.03          ## o tyle filtr wolno zmienić średnią jasność kadru z FRAMES

## Barwy świata, które po filtrze mają zostać wiarygodne (sRGB, próbki z kadrów 1.2, kryjówki, warsztatu i ekranu wyniku bez filtra).
const WORLD := {
	"skóra": Color(0.56, 0.36, 0.27), "skóra w cieniu": Color(0.33, 0.20, 0.16), "krew": Color(0.36, 0.03, 0.05), "krew w cieniu": Color(0.17, 0.02, 0.03),
	"drewno kolby": Color(0.38, 0.24, 0.06), "blat": Color(0.33, 0.18, 0.04), "ogień": Color(1.0, 0.62, 0.22), "żar": Color(0.95, 0.35, 0.10),
	"światło lampy": Color(1.0, 0.93, 0.17),
	"trawa": Color(0.18, 0.22, 0.10), "noc": Color(0.10, 0.14, 0.17),
}

## Kadry gry bez filtra: średnia barwa w świetle liniowym podzielona przez jasność kadru (`colorblind_fit.py --frame kadr.png`). Granicę wyznaczają
## skrajne: noc z czerwoną flarą i oliwkowa jaskinia Pijawki. Z tą jaskinią w FRAME_MAX mieści się ponad 95% losowych kadrów gry, bez niej połowa.
const FRAMES := {
	"las nocą z flarą": Vector3(2.42, 0.63, 0.52), "kryjówka": Vector3(2.18, 0.73, 0.23), "karta stanowiska": Vector3(1.69, 0.86, 0.34),
	"walka na 1.2": Vector3(2.20, 0.69, 0.49), "wynik misji": Vector3(0.98, 1.02, 0.85), "flara wyjścia": Vector3(0.39, 1.17, 1.06),
	"jaskinia Pijawki": Vector3(1.22, 0.99, 0.43),
}

## Oko z zaburzeniem. Wpis: [nazwa, siła, macierz] albo [nazwa, siła, macierz A, macierz B, normalna]; macierze wierszami, w świetle liniowym.
## Machado, Oliveira i Fernandes 2009: osobna macierz na siłę zaburzenia. Brettel, Viénot i Mollon 1997 (liczby z libDaltonLens): dwie
## półpłaszczyzny, A po stronie normalnej, a siłę poniżej 1 daje przejście od obrazu do pełnego zaburzenia. Dla tritanopii sam Machado
## odsyła do Brettela. Połowa siły ma znaczenie: większość graczy ma postać łagodną i filtr dobrany pod skrajność nie może jej szkodzić.
const EYES := {
	"PROTANOPIA": [
		["Machado 100%", 1.0, [0.152286, 1.052583, -0.204868, 0.114503, 0.786281, 0.099216, -0.003882, -0.048116, 1.051998]],
		["Machado 60%", 1.0, [0.385450, 0.769005, -0.154455, 0.100526, 0.829802, 0.069673, -0.007442, -0.022190, 1.029632]],
		["Brettel 100%", 1.0, [0.14980, 1.19548, -0.34528, 0.10764, 0.84864, 0.04372, 0.00384, -0.00540, 1.00156],
			[0.14570, 1.16172, -0.30742, 0.10816, 0.85291, 0.03892, 0.00386, -0.00524, 1.00139], [0.00048, 0.00393, -0.00441]],
		["Brettel 60%", 0.6, [0.14980, 1.19548, -0.34528, 0.10764, 0.84864, 0.04372, 0.00384, -0.00540, 1.00156],
			[0.14570, 1.16172, -0.30742, 0.10816, 0.85291, 0.03892, 0.00386, -0.00524, 1.00139], [0.00048, 0.00393, -0.00441]],
	],
	"DEUTERANOPIA": [
		["Machado 100%", 1.0, [0.367322, 0.860646, -0.227968, 0.280085, 0.672501, 0.047413, -0.011820, 0.042940, 0.968881]],
		["Machado 60%", 1.0, [0.498864, 0.674741, -0.173604, 0.205199, 0.754872, 0.039929, -0.011131, 0.030969, 0.980162]],
		["Brettel 100%", 1.0, [0.36477, 0.86381, -0.22858, 0.26294, 0.64245, 0.09462, -0.02006, 0.02728, 0.99278],
			[0.37298, 0.88166, -0.25464, 0.25954, 0.63506, 0.10540, -0.01980, 0.02784, 0.99196], [-0.00281, -0.00611, 0.00892]],
		["Brettel 60%", 0.6, [0.36477, 0.86381, -0.22858, 0.26294, 0.64245, 0.09462, -0.02006, 0.02728, 0.99278],
			[0.37298, 0.88166, -0.25464, 0.25954, 0.63506, 0.10540, -0.01980, 0.02784, 0.99196], [-0.00281, -0.00611, 0.00892]],
	],
	"TRITANOPIA": [
		["Brettel 100%", 1.0, [1.01277, 0.13548, -0.14826, -0.01243, 0.86812, 0.14431, 0.07589, 0.80500, 0.11911],
			[0.93678, 0.18979, -0.12657, 0.06154, 0.81526, 0.12320, -0.37562, 1.12767, 0.24796], [0.03901, -0.02788, -0.01113]],
		["Brettel 60%", 0.6, [1.01277, 0.13548, -0.14826, -0.01243, 0.86812, 0.14431, 0.07589, 0.80500, 0.11911],
			[0.93678, 0.18979, -0.12657, 0.06154, 0.81526, 0.12320, -0.37562, 1.12767, 0.24796], [0.03901, -0.02788, -0.01113]],
	],
}

## [nazwa, kolor, kolor] każdej pary, którą gracz musi odróżnić.
static func pairs() -> Array:
	var out := []
	for i in 4:
		for j in range(i + 1, 4):
			out.append(["HUD P%d – P%d" % [i + 1, j + 1], Hud.SLOT_COLORS[i], Hud.SLOT_COLORS[j]])
			out.append(["nazwy nad postaciami P%d – P%d" % [i + 1, j + 1], Player.BODY_COLORS[i], Player.BODY_COLORS[j]])
	out.append(["interfejs OK – DANGER", UiTheme.OK, UiTheme.DANGER])
	out.append(["interfejs OK – ACCENT", UiTheme.OK, UiTheme.ACCENT])
	out.append(["interfejs ACCENT – DANGER", UiTheme.ACCENT, UiTheme.DANGER])
	out.append(["interfejs CALM – ACCENT", UiTheme.CALM, UiTheme.ACCENT])
	out.append(["interfejs CALM – DANGER", UiTheme.CALM, UiTheme.DANGER])
	for t in [["nikt", "część", 0, 1], ["część", "wszyscy", 1, 2], ["nikt", "wszyscy", 0, 2]]:
		out.append(["lampa ON AIR %s – %s" % [t[0], t[1]], Hub3D.LD_STATE_COLORS[t[2]], Hub3D.LD_STATE_COLORS[t[3]]])
	for t in [["stoi", "rozruch", 0, 1], ["rozruch", "pracuje", 1, 2], ["stoi", "pracuje", 0, 2]]:
		out.append(["generator %s – %s" % [t[0], t[1]], View3D.GEN_LAMP[t[2]], View3D.GEN_LAMP[t[3]]])
	out.append(["ładowarka czeka – ładuje", Charger.LAMP_IDLE, Charger.LAMP_ON])
	out.append(["skaner wróg – reszta", View3D.SCAN_HOT, View3D.SCAN_CALM])
	out.append(["skaner drobnica – cenna znajdźka", View3D.SCAN_FIND, View3D.SCAN_FIND_RARE])
	for t in [["trafienie", "krytyk", 0, 1], ["krytyk", "zabójstwo", 1, 2], ["trafienie", "zabójstwo", 0, 2]]:
		out.append(["celownik %s – %s" % [t[0], t[1]], WeaponView.CONFIRM_COL[t[2]], WeaponView.CONFIRM_COL[t[3]]])
	out.append(["flara wyjścia – flara gracza", ExitFlare.COL_CVD, Flare.COL])             # przy włączonym filtrze flara wyjścia jest cyjanowa
	out.append(["flara wyjścia – flara spadochronowa", ExitFlare.COL_CVD, Flare.CHUTE_COL])
	# czerwony sygnał i jego ciemne tło: oko z protanopią widzi czerwień ciemno, a filtr dobrany do samych par barw jeszcze ją przyciemniał
	out.append(["DANGER na karcie HUD", UiTheme.DANGER, UiTheme.DECK_BG])
	out.append(["P3 na karcie HUD", Hud.SLOT_COLORS[2], UiTheme.DECK_BG])
	out.append(["nazwa P3 w nocy", Player.BODY_COLORS[2], WORLD["noc"]])
	out.append(["celownik zabójstwo w nocy", WeaponView.CONFIRM_COL[2], WORLD["noc"]])
	out.append(["generator stoi w nocy", View3D.GEN_LAMP[0], WORLD["noc"]])
	return out
