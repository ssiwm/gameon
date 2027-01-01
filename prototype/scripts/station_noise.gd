extends RefCounted
## Hałas na kartach stanowisk (STATION_CARDS_PLAN.md §5a): poziom Uwagi od ciszy po jednym magazynku ciągłym ogniem (`mag_level`), w tej samej
## skali co VU-metr w HUD (0–100). Liczony z danych gry i wygaszania NoiseMgr, nie wpisany ręcznie — `--workshoptest` porównuje go z NoiseMgr.

const UiTheme := preload("res://scripts/ui_theme.gd")
const DT := 1.0 / 60.0

## Uwaga po jednym magazynku `d` (WeaponDef po częściach i amunicji) ciągłym ogniem od ciszy: rozgrzanie jak w `Weapons.simulate_heat`,
## Uwaga spada przy tym o `NoiseMgr.DECAY_LOUD` na sekundę (strzelanie to aktywność). Broń bez magazynka (wiązka, biała) — 3 s ognia.
static func mag_level(d: RefCounted) -> float:
	var shots := int(d.mag) if int(d.mag) > 0 else -1
	var cool := maxf(0.02, float(d.cooldown))
	var seconds := 3.0 if shots < 0 else cool * float(shots)
	var heat := 0.0
	var cd := 0.0
	var t := 0.0
	var lvl := 0.0
	var fired := 0
	while t < seconds and (shots < 0 or fired < shots):
		heat = maxf(0.0, heat - float(d.heat_decay) * DT)
		lvl = maxf(0.0, lvl - NoiseMgr.DECAY_LOUD * DT)
		cd -= DT
		if cd <= 0.0:
			lvl += float(d.noise(heat))
			heat = minf(1.0, heat + float(d.heat_gain))
			cd += cool
			fired += 1
		t += DT
	return minf(lvl, 100.0)

## Progi skali dla `VuMeter.ticks`, takie same jak w HUD.
static func ticks() -> Array:
	return [
		[NoiseMgr.SLEEP_THRESHOLD / 100.0, Color(1, 1, 1, 0.35)],
		[NoiseMgr.UNEASY_THRESHOLD / 100.0, UiTheme.ACCENT],
		[NoiseMgr.AWAKE_THRESHOLD / 100.0, UiTheme.DANGER],
	]
