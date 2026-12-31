# Klipy animacji postaci — pochodzenie i podziękowania

- Biblioteka UAL (Quaternius, CC0): `run`, `jog`, `idle` (tylko odniesienie stóp), `crouch`, `kneel`, `push`, `work` (Interact), `down`, `getup`, `walk`,
  `zombie_walk`, `zombie_attack`, `throw_overhand` (OverhandThrow) — `art_src/animations/ual1/`, `ual2/`. Klipy `combat_*` są nasze (`art_src/animations/combat.blend`).
- **The 100STYLE Dataset – Ian Mason** (CC BY 4.0, https://www.ianxmason.com/100style/): `idle_swat` (postój), `crouch_run_toes`
  (marsz w kucaniu przodem), `run_back` (bieg tyłem: miednica, tułów i ręce z `Swat_BR`, nogi nasze), `crouch_back` (marsz w kucaniu tyłem `OnToesCrouched_BR`) i `run_limp`
  (bieg z utykaniem przy krytycznych ranach `LimpLeft_FR`). Zmiany: wycięta pętla, przeniesienie na nasz szkielet, obrót i obniżenie bioder — `art_src/animations/100style/SOURCE.md`.
