"""nor-gng: remove one EMPTY folder on the SD card over FTP (tools/switch_ftp.py has no rmdir). Run through
port/hw/redact_run.py from the GoW1 repo root.  usage: python -I ftp_rmd.py <sd folder>"""
import os, sys
sys.path.insert(0, os.path.join(os.getcwd(), 'tools'))
import switch_ftp as sf  # noqa: E402

s = sf.Switch(*sf.settings(sys.argv[:1]))
try:
    s.retry(lambda: s.ftp.rmd(sf.sd(sys.argv[1])))
    print('removed folder', sys.argv[1])
finally:
    s.close()
