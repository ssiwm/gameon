extends RefCounted
## Dobór grafiki do karty na żądanie: `--gpufit` — jak przy pierwszym uruchomieniu, choć ustawienia są już zapisane, z przebiegiem pomiaru w dzienniku
## silnika; `--gpufit=3` udaje kartę trzy razy wolniejszą, `--gpufit=3,1920x1080` także inny ekran. Wynik zapisuje się jak prawdziwy, więc tylko
## z profilem QA. Woła to boot.gd (gotowa paczka albo `res://scenes/boot.tscn` ze źródeł): karta mierzy się, zanim powstanie main.gd z resztą flag.

const GpuProbe := preload("res://scripts/gpu_probe.gd")

static func apply(args := OS.get_cmdline_user_args()) -> void:
	for a in args:
		if a != "--gpufit" and not a.begins_with("--gpufit="):
			continue
		Settings.first_run = true
		DirAccess.remove_absolute(GpuProbe.MARK)
		GpuProbe.verbose = true
		GpuProbe.slow = maxf(a.get_slice("=", 1).to_float(), 0.0) if a.contains("=") else 1.0
		var px := a.get_slice(",", 1).split("x") if a.contains(",") else PackedStringArray()
		if px.size() == 2:
			GpuProbe.screen = Vector2i(int(px[0]), int(px[1]))
