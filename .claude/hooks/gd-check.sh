#!/usr/bin/env bash
# Hook PostToolUse (Edit|Write): po zmianie pliku .gd odpala projekt headless i ostrzega o błędach
# parsowania/kompilacji. Tylko ostrzega — zawsze kończy się kodem 0 i nigdy nie blokuje.
# Nie wymaga jq (na Windows bywa niedostępny): JSON parsuje i buduje przez python/python3, z fallbackiem na jq.

pick_python() {
  local cand
  for cand in python python3; do
    if command -v "$cand" >/dev/null 2>&1 && "$cand" -c "import json" >/dev/null 2>&1; then
      printf '%s\n' "$cand"
      return 0
    fi
  done
  return 1
}

PY=$(pick_python || true)
payload=$(cat)

if [ -n "$PY" ]; then
  f=$(printf '%s' "$payload" | PYTHONUTF8=1 "$PY" -c '
import json, sys
try:
    d = json.load(sys.stdin)
    p = (d.get("tool_input") or {}).get("file_path") or ""
    if isinstance(p, str):
        sys.stdout.write(p)
except Exception:
    pass
' 2>/dev/null)
elif command -v jq >/dev/null 2>&1; then
  f=$(printf '%s' "$payload" | jq -r '.tool_input.file_path // empty' 2>/dev/null)
else
  exit 0
fi

case "$f" in *.gd) ;; *) exit 0 ;; esac
command -v godot >/dev/null 2>&1 || exit 0
cd "${CLAUDE_PROJECT_DIR:-.}/prototype" 2>/dev/null || exit 0

out=$(timeout 20 godot --headless --path . --quit-after 2 2>&1 \
  | grep -a -E "SCRIPT ERROR|Parse Error|Compile Error|Failed to load script" | head -8)
[ -z "$out" ] && exit 0

base=$(basename "$f")
msg="Godot: błędy skryptów po edycji ${base}:
${out}"

if [ -n "$PY" ]; then
  PYTHONUTF8=1 "$PY" -c '
import json, sys
m = sys.argv[1]
print(json.dumps({
    "systemMessage": m,
    "hookSpecificOutput": {
        "hookEventName": "PostToolUse",
        "additionalContext": m,
    },
}, ensure_ascii=False))
' "$msg"
elif command -v jq >/dev/null 2>&1; then
  jq -n --arg m "$msg" '{systemMessage: $m, hookSpecificOutput: {hookEventName: "PostToolUse", additionalContext: $m}}'
fi
exit 0
