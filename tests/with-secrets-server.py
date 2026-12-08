#!/usr/bin/python3 -I
"""Tests the server version of with-secrets with a fake bws.

usage: sudo tests/with-secrets-server.py RENDERED_WITH_SECRETS

Only for a throwaway machine: it needs root and replaces /usr/local/bin/bws,
/etc/with-secrets.json and the stored token.
"""

import json
import os
import pty
import pwd
import shutil
import subprocess
import sys
import tempfile

BWS = "/usr/local/bin/bws"
TOOL = "/usr/local/bin/with-secrets"
TOKEN_FILE = "/etc/credstore.encrypted/bws-token"
TOKEN = "0.fake-token"
USER = "wstest"
FAKE_BWS = f"""#!/usr/bin/python3 -I
import json, os, sys
if os.environ.get("BWS_ACCESS_TOKEN") != "{TOKEN}":
    sys.exit("Error:\\n   0: {{\\"error\\":\\"invalid_client\\"}}")
if sys.argv[-1] != "project-id" or os.environ.get("BWS_SERVER_URL") or os.getuid() != 0:
    sys.exit("error: wrong call")
print(json.dumps([dict(key="A_KEY", value="a value"), dict(key="B_KEY", value="b"),
                  dict(key="TWICE", value="1"), dict(key="TWICE", value="2")]))
"""

failed = 0


def check(name, ok, detail=""):
    global failed
    failed += not ok
    print(("ok   " if ok else "FAIL ") + name + ("" if ok else f": {detail}"))


def run(*args, sudo_user=USER, uid=None, **env):
    base = {"PATH": "/usr/sbin:/usr/bin:/sbin:/bin", "HOME": "/root", **env}
    if sudo_user:
        base["SUDO_USER"] = sudo_user
    return subprocess.run([TOOL, *args], env=base, capture_output=True, text=True, user=uid, cwd="/")


def setup(*answers):
    """Answer the questions of --setup on a real terminal and return what it showed."""
    pid, fd = pty.fork()
    if pid == 0:
        os.execve(TOOL, [TOOL, "--setup"], {"PATH": "/usr/bin:/bin"})
    shown = b""
    for prompt, answer in zip((b"project ID: ", b"(not shown): "), answers):
        while prompt not in shown:
            shown += os.read(fd, 1024)
        os.write(fd, answer.encode() + b"\n")
    try:
        while chunk := os.read(fd, 1024):
            shown += chunk
    except OSError:  # the program closed the terminal
        pass
    return os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1]), shown.decode()


shutil.copy(sys.argv[1], TOOL)
os.chmod(TOOL, 0o755)
with open(BWS, "w") as f:
    f.write(FAKE_BWS)
os.chmod(BWS, 0o755)
for path in ("/etc/with-secrets.json", TOKEN_FILE):
    if os.path.exists(path):
        os.remove(path)
if USER not in [u.pw_name for u in pwd.getpwall()]:
    subprocess.run(["useradd", "-m", USER], check=True)
uid = pwd.getpwnam(USER).pw_uid

r = run("A_KEY", "--", "true")
check("says how to set up when nothing is stored", r.returncode == 125 and "--setup" in r.stderr, r.stderr)
r = subprocess.run([TOOL, "--setup"], input="project-id\n" + TOKEN, capture_output=True, text=True)
check("--setup refuses without a terminal", r.returncode == 125 and "terminal" in r.stderr, r.stderr)
code, shown = setup("project-id", "0.wrong")
check("--setup rejects a wrong token and stores nothing",
      code == 125 and "rejected" in shown and not os.path.exists(TOKEN_FILE), shown)
code, shown = setup("project-id", TOKEN)
check("--setup accepts the right token", code == 0 and "Stored" in shown, shown)
check("--setup shows the names, not the values or the token",
      "A_KEY" in shown and "a value" not in shown and TOKEN not in shown, shown)
mode = os.stat(TOKEN_FILE).st_mode & 0o777
check("the token file is root's and private", mode == 0o600 and os.stat(TOKEN_FILE).st_uid == 0, oct(mode))
with open(TOKEN_FILE) as f:
    check("the token file is encrypted", TOKEN not in f.read())
r = subprocess.run(["cat", TOKEN_FILE], user=uid, capture_output=True)
check("a normal user can't read it", r.returncode != 0)
r = run("A_KEY", "--", "true", uid=uid)
check("a normal user can't run it without sudo", r.returncode == 125 and "sudo" in r.stderr, r.stderr)

r = run("A_KEY", "--", "/usr/bin/python3", "-c",
        "import os,json; print(json.dumps([dict(os.environ), os.getresuid(), os.getresgid(), os.getgroups()]))")
env, uids, gids, groups = json.loads(r.stdout or "[{},0,0,0]")
check("the command gets the named secret", env.get("A_KEY") == "a value", r.stderr)
check("and no other secret, and not the token", "B_KEY" not in env and TOKEN not in r.stdout, r.stdout)
check("it runs as the sudo user, with no way back to root", uids == [uid] * 3 and 0 not in gids + groups, str((uids, gids, groups)))
check("HOME and USER are that user's", env.get("HOME") == f"/home/{USER}" and env.get("USER") == USER, str(env))
r = run("A_KEY", "--", "true", sudo_user="")
check("without sudo it wants --user", r.returncode == 125 and "--user" in r.stderr, r.stderr)
r = run("--user", "nobody", "A_KEY", "B_KEY", "--", "sh", "-c", 'echo "$(id -un) $A_KEY $B_KEY"', sudo_user="")
check("--user picks another user", r.stdout == "nobody a value b\n", r.stdout + r.stderr)
r = run("--user", "root", "A_KEY", "--", "id", "-u")
check("--user root stays root", r.stdout == "0\n", r.stdout + r.stderr)
r = run("--user", "nosuchuser", "A_KEY", "--", "true")
check("an unknown user is an error", r.returncode == 125 and "no such user" in r.stderr, r.stderr)
r = run("NOPE", "--", "true")
check("a missing secret is an error", r.returncode == 125 and "'servers' project: NOPE" in r.stderr, r.stderr)
r = run("TWICE", "--", "true")
check("a doubled secret is an error", r.returncode == 125 and "more than one" in r.stderr, r.stderr)
r = run("A_KEY", "--", "true", BWS_SERVER_URL="https://example.invalid")
check("a stray BWS_SERVER_URL is ignored", r.returncode == 0, r.stderr)
r = run("A_KEY", "--", "sh", "-c", "exit 7")
check("the exit status is the command's", r.returncode == 7)

unit = tempfile.mkdtemp()
os.chmod(unit, 0o777)
r = subprocess.run(["systemd-run", "--wait", "--quiet", "--collect", TOOL, "--user", USER, "A_KEY", "--",
                    "sh", "-c", f'echo "$(id -un) $A_KEY" > {unit}/out'], capture_output=True, text=True) \
    if os.path.isdir("/run/systemd/system") else None
if r is None:
    print("skip works as a systemd service: systemd isn't running here")
else:
    with open(f"{unit}/out") if os.path.exists(f"{unit}/out") else open(os.devnull) as f:
        check("works as a systemd service", f.read() == f"{USER} a value\n", r.stderr)

print(f"\n{'all passed' if not failed else f'{failed} failed'}")
sys.exit(failed > 0)
