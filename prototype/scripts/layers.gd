extends RefCounted
## Warstwy fizyki 2D w jednym miejscu: wartości bitowe do `collision_layer`, `collision_mask` i zapytań (promień, punkt, kształt).
## Nazwy tych samych bitów w edytorze: project.godot `[layer_names]`. Zgodność ze scenami i brak liczb wpisanych na sztywno: tools/test_layers.gd.

const WORLD := 1                 ## bryła mapy, ściany, całe deski i drzwi: zatrzymuje ruch, kule i wzrok
const PLAYER := 1 << 1           ## ludzie i bot
const ENEMY := 1 << 2            ## wrogowie, gniazda, bossowie, Stalker
const PLATFORM := 1 << 4         ## kładki jednokierunkowe: niosą ruch z góry, kule i wzrok przechodzą
const OBJECT := 1 << 5           ## skrzynie, beczki, lampy, szyby: cele pocisków, a skrzynie i beczki także przeszkody
const DEBRIS := 1 << 6           ## odłamki i łuski (vfx.gd): widzą tylko podłogę, nikt nie widzi ich
const MOVE_ONLY := 1 << 7        ## rama okna i kratka szybu: zatrzymuje tylko ruch
const SOUND := 1 << 8            ## cała szyba: tłumi dźwięk (audio_director.gd)
const FIRE := 1 << 9             ## mur ognia (fire_patch.gd): widzą go tylko wrogowie z flagą `fire_shy`
const SUPPORT := 1 << 10         ## stemple: cel pocisków poza maskami ruchu
const BARS := 1 << 11            ## opuszczona krata areny (arena_gate.gd): zatrzymuje skrzynie i beczki, postacie zatrzymuje jej MOVE_ONLY

## Numery bitów dla `set_collision_mask_value` i `set_collision_layer_value` (liczone od 1).
const ENEMY_BIT := 3
const PLATFORM_BIT := 5
const FIRE_BIT := 10

## Gotowe maski.
const FLOOR := WORLD | PLATFORM                          ## wszystko, na czym się staje
const WALL := WORLD | MOVE_ONLY                          ## wszystko, co zatrzymuje ruch w bok, bez skrzyń
const BODY := WORLD | PLATFORM | OBJECT | MOVE_ONLY      ## ruch postaci (sceny player, bot_companion i enemy)
const SHOT_TARGET := ENEMY | OBJECT | SUPPORT            ## w co trafia pocisk poza bryłą i graczami
const OCCLUSION := WORLD | SOUND                         ## co tłumi dźwięk
