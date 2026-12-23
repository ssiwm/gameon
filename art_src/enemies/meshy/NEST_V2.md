# Gniazdo v2 (ANIM_QUALITY_PLAN.md A6i, 1.7.732)

- `nest_v2.png` — koncept: Flux schnell lokalnie (`comfy_gen.image_flux`, 896 × 1152, ziarno 11). Prompt:

  > concept art of a single organic monster nest standing on the ground, side view, one tall bulbous egg sac about two meters high,
  > taller than wide, made of dark red wet raw flesh with thick swollen veins, partly covered by cracked grey brown bony shell plates
  > with short thorns like a crustacean carapace, several round translucent membranes and pores on the sac with a dim amber orange glow
  > of embryos inside, thick fleshy tentacle roots spreading from the base and gripping the ground, dripping slime,
  > eastern european 1980s post-apocalyptic horror, photorealistic, detailed wet organic texture, studio lighting,
  > plain light grey background, whole object visible, single object, nothing else in the image

- `nest_v2.glb` — Meshy image-to-3D: `meshy-7.1`, `geometry_resolution` 2k, PBR, tekstury 4k, remesh `triangle` 30 000,
  `symmetry_mode` auto (ok. 31k trójkątów). Spróbowane też ziarno 12 (gorsza bryła korzeni).
- Do gry: `python tools/prep_enemy3d.py --only=nest` (16k trójkątów, 2048 px, UV zachowane — maska żaru porów zależy od tekstury),
  `python tools/bake_enemy_ao.py --only=nest` (od 1.7.972: skóra Żyły z przepisu `enemy_skin.py` NEST — kolory, połysk, włókna, AO),
  potem import Godota i `tools/tex_vram.py`.
- Pory świecą własną maską (`enemy3d.gd` DEFORM_FRAG „nest”, kolor z przepisu NEST), a nie wspólną maską „oczu”; szczeliny dla żaru i kwasu to piksele ciemniejsze od mipa
  ok. 32× mniejszego (`enemy3d.gd`, `ember` / DEFORM_FRAG „nest”).
