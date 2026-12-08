#!/usr/bin/env bash
# Tests ~/.local/bin/with-secrets against fake rbw and bws programs in a
# throwaway home. Never touches the real vault or the network.
# Usage: tests/with-secrets.sh
# shellcheck disable=SC2016  # single quotes are deliberate: the tested shell expands them
set -u

REPO="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export FAKE_HOME="$T/home" FAKE_LOG="$T/calls"
BIN="$FAKE_HOME/.local/bin"
TOKEN="0.fake-id.TOKENSECRET:a2V5"
mkdir -p "$BIN" "$T/work dir"

render() { # render PROJECT_ID_JSON > script
    chezmoi execute-template --source "$REPO" --config /dev/null --config-format toml \
        --override-data "$1" < "$REPO/home/dot_local/bin/executable_with-secrets.tmpl"
}
render '{"bws_dev_project_id":"proj-123"}' > "$BIN/with-secrets"
render '{}' > "$BIN/with-secrets-unset"

cat > "$BIN/rbw" <<EOF
#!/bin/sh
echo "rbw \$*" >> "$FAKE_LOG"
case "\$1" in
    unlocked) [ "\${FAKE_RBW:-}" != locked ] ;;
    get)
        [ "\${FAKE_RBW:-}" = noentry ] && { echo "rbw get: no entry found" >&2; exit 1; }
        [ "\$2" = bws-pcs ] && echo "$TOKEN" ;;
esac
EOF

cat > "$BIN/bws" <<EOF
#!/bin/sh
echo "bws \$* [server=\${BWS_SERVER_URL:-}] [cwd=\$PWD]" >> "$FAKE_LOG"
[ "\$BWS_ACCESS_TOKEN" = "$TOKEN" ] || { echo "bad token" >&2; exit 1; }
case "\${FAKE_BWS:-}" in
    expired) printf 'Error: \n   0: Received error message from server: [400 Bad Request] {"error":"invalid_client"}\n\nLocation:\n   main.rs:107\n' >&2; exit 1 ;;
    offline) printf 'Error: \n   0: error sending request $TOKEN\n   1: dns error\n' >&2; exit 1 ;;
    badid) printf "error: invalid value 'x' for '[PROJECT_ID]'\n\nFor more information, try '--help'.\n" >&2; exit 2 ;;
    garbage) echo "not json"; exit 0 ;;
esac
cat <<'JSON'
[{"key":"API_ONE","value":"one value"},
 {"key":"API_TWO","value":"two\"quote \$HOME 'x' é\nline2"},
 {"key":"UNASKED","value":"must-not-leak"},
 {"key":"V_NULL","value":null},{"key":"V_NUL","value":"a\u0000b"},{"key":"V_BAD","value":"\ud800"},
 {"key":"TWICE","value":"a"},{"key":"TWICE","value":"b"}]
JSON
EOF
chmod +x "$BIN"/*

PASS=0 FAIL=0
ok() { # ok DESCRIPTION CONDITION...
    local what="$1"; shift
    if "$@"; then PASS=$((PASS + 1)); echo "ok   $what"
    else FAIL=$((FAIL + 1)); echo "FAIL $what"; echo "     rc=$RC out=[$OUT] err=[$ERR]"; fi
}
run() { # run [VAR=x...] with-secrets args...   -> RC OUT ERR
    : > "$FAKE_LOG"
    OUT="$(cd "$T/work dir" && env -i HOME="$FAKE_HOME" PATH="$BIN:/usr/bin:/bin" "$@" 2> "$T/err")"; RC=$?
    ERR="$(cat "$T/err")"
}
has() { [[ "$1" == *"$2"* ]]; }
lacks() { [[ "$1" != *"$2"* ]]; }
fails_with() { [ "$RC" = "$1" ] && has "$ERR" "$2" && [ -z "$OUT" ]; }
same() { [ "$1" = "$2" ]; }

# ── The command's environment ────────────────────────────────────────────────
run KEEP=me BWS_ACCESS_TOKEN=inherited with-secrets API_ONE -- env
ok "adds only the named secret, drops the token" \
    same "$(sort <<< "$OUT")" "$(printf '%s\n' "API_ONE=one value" "HOME=$FAKE_HOME" KEEP=me "PATH=$BIN:/usr/bin:/bin" | sort)"
ok "project ID goes to bws; no token in any argument" \
    eval 'has "$(cat "$FAKE_LOG")" "secret list proj-123" && lacks "$(cat "$FAKE_LOG")" TOKENSECRET'
run with-secrets API_ONE API_TWO -- sh -c 'printf "%s|%s" "$API_ONE" "$API_TWO"'
ok "several secrets, special characters intact" same "$OUT" "one value|two\"quote \$HOME 'x' é
line2"
run API_ONE=old with-secrets API_ONE -- printenv API_ONE
ok "secret replaces an inherited variable" same "$OUT" "one value"
run BWS_SERVER_URL=https://evil.example with-secrets API_ONE -- true
ok "inherited BWS_SERVER_URL is not used" has "$(cat "$FAKE_LOG")" "[server=]"

# ── Running the command ──────────────────────────────────────────────────────
run with-secrets API_ONE -- printf '<%s>' "a b" "" '$HOME; *' -- --x
ok "arguments with spaces, empties and -- intact" same "$OUT" '<a b><><$HOME; *><--><--x>'
run with-secrets API_ONE -- sh -c 'exit 42'
ok "returns the command's exit code" same "$RC" 42
run with-secrets API_ONE -- pwd
ok "keeps the working directory" same "$OUT" "$T/work dir"
ok "runs bws from home, not the project" has "$(cat "$FAKE_LOG")" "[cwd=$FAKE_HOME]"
run sh -c 'echo piped | with-secrets API_ONE -- cat'
ok "stdin reaches the command" same "$OUT" piped
run with-secrets API_ONE -- grep SigIgn /proc/self/status
ok "SIGPIPE is not left ignored" eval '(( (0x${OUT##*[[:space:]]} & 0x1000) == 0 ))'
run PATH=/usr/bin:/bin "$BIN/with-secrets" API_ONE -- printenv API_ONE
ok "finds rbw and bws without the zsh PATH" same "$OUT" "one value"
run with-secrets API_ONE -- no-such-command
ok "unknown command: 127" fails_with 127 "command not found: no-such-command"
run with-secrets API_ONE -- /etc/passwd
ok "command that can't run: 126" fails_with 126 "cannot run /etc/passwd"

# ── Clear failures ───────────────────────────────────────────────────────────
run FAKE_RBW=locked with-secrets API_ONE -- echo ran
ok "rbw locked" fails_with 125 "rbw is locked"
ok "rbw locked: never asks rbw for the entry" lacks "$(cat "$FAKE_LOG")" "rbw get"
run FAKE_RBW=noentry with-secrets API_ONE -- echo ran
ok "rbw entry missing" fails_with 125 "could not read the rbw entry 'bws-pcs'"
run FAKE_BWS=expired with-secrets API_ONE -- echo ran
ok "token expired" fails_with 125 "it has expired"
run FAKE_BWS=offline with-secrets API_ONE -- echo ran
ok "other bws error, token scrubbed" eval 'fails_with 125 "dns error" && lacks "$ERR" TOKENSECRET'
run FAKE_BWS=badid with-secrets API_ONE -- echo ran
ok "mistyped project ID" fails_with 125 "invalid value 'x' for '[PROJECT_ID]'"
run FAKE_BWS=garbage with-secrets API_ONE -- echo ran
ok "bws returns junk" fails_with 125 "isn't a list of secrets"
run with-secrets API_ONE NOPE_A NOPE_B -- echo ran
ok "missing names, all listed" fails_with 125 "not in the 'dev' project: NOPE_A, NOPE_B"
run with-secrets TWICE -- echo ran
ok "name exists twice" fails_with 125 "more than one secret in the 'dev' project is named: TWICE"
for name in V_NULL V_NUL V_BAD; do
    run with-secrets "$name" -- echo ran
    ok "unusable value: $name" fails_with 125 "the value of $name can't be put in an environment variable"
done
run with-secrets API_ONE -- true
ok "an unusable value doesn't block other names" same "$RC" 0
run with-secrets API_TWO UNASKED TWICE -- echo ran
ok "failures never print a value" lacks "$ERR" must-not-leak
run with-secrets-unset API_ONE -- echo ran
ok "no project ID on this machine" fails_with 125 "Run \`chezmoi init --prompt\`"
run with-secrets BWS_ACCESS_TOKEN -- echo ran
ok "refuses to hand out the token variable" fails_with 125 "not a usable secret name"
run with-secrets 'A=b' -- echo ran
ok "refuses a malformed name" fails_with 125 "not a usable secret name"
for args in "" "API_ONE" "API_ONE --" "-- echo ran"; do
    # shellcheck disable=SC2086
    run with-secrets $args
    ok "usage error: '$args'" fails_with 125 "usage:"
done
mv "$BIN/bws" "$T/bws.off"
run with-secrets API_ONE -- echo ran
ok "bws not installed" fails_with 125 "bws is not installed"

ok "nothing written to the home folder" \
    same "$(find "$FAKE_HOME" -type f -printf '%f\n' | sort | xargs)" "rbw with-secrets with-secrets-unset"

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" = 0 ]
