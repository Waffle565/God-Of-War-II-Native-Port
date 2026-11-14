"""Privacy filter (gow2-iopn33): the console's address and the FTP login never reach a terminal or a run file.

  redact_run.py <command...>   runs the command, its stdout / stderr redacted (same streams, exit code kept)
  redact_run.py                filters stdin -> stdout

Redacts the host / user / password of port/switch/ftp_cred.txt and port/switch/bot_ip.txt (GoW1 repo root = the
working directory of the console scripts) and every IPv4 address (with an optional :port). Never prints them."""
import os
import re
import subprocess
import sys

ROOT = os.environ.get('GOW1_ROOT', r'C:\Users\lovas\Claude\God Of War')


def secrets():
    out = []
    for name in ('port/switch/ftp_cred.txt', 'port/switch/bot_ip.txt'):
        try:
            for line in open(os.path.join(ROOT, name), encoding='utf-8', errors='replace'):
                line = line.strip()
                if not line:
                    continue
                key, _, val = line.partition('=')
                if not _:
                    val = line.split(':')[0]
                elif key.strip() == 'port':
                    continue
                if len(val.strip()) >= 3:
                    out.append(val.strip())
        except OSError:
            pass
    return sorted(set(out), key=len, reverse=True)


SECRETS = secrets()
IPV4 = re.compile(rb'(?<![0-9])(?:[0-9]{1,3}\.){3}[0-9]{1,3}(?::[0-9]+)?(?![0-9])')


def redact(data: bytes) -> bytes:
    for s in SECRETS:
        data = data.replace(s.encode(), b'<redacted>')
    return IPV4.sub(b'<console>', data)


def main(argv):
    if len(argv) < 2:
        for line in iter(sys.stdin.buffer.readline, b''):  # line by line (no read-ahead)
            sys.stdout.buffer.write(redact(line))
            sys.stdout.buffer.flush()
        return 0
    cmd = argv[1:]
    if cmd[0] == 'python':
        cmd[0] = sys.executable  # (not a PATH / System32 lookup)
    try:
        p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    except OSError as e:
        sys.stderr.buffer.write(redact(str(e).encode()) + b'\n')
        return 127
    sys.stdout.buffer.write(redact(p.stdout))
    sys.stdout.buffer.flush()
    sys.stderr.buffer.write(redact(p.stderr))
    sys.stderr.buffer.flush()
    return p.returncode


if __name__ == '__main__':
    sys.exit(main(sys.argv))
