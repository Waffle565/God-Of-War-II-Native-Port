#!/usr/bin/env python3
"""Replaces only this agent's section of docs/status.md (from its heading to the next '## ' heading or the file end)
with the text of a file. usage: status_section.py <heading prefix> <new section file>"""
import sys
p = 'docs/status.md'
s = open(p, encoding='utf-8', newline='').read()
head = sys.argv[1]
new = open(sys.argv[2], encoding='utf-8').read().rstrip('\n') + '\n'
i = s.index('\n' + head) + 1
j = s.find('\n## ', i + 1)
j = len(s) if j < 0 else j + 1
tail = s[j:]
s = s[:i] + new + ('\n' + tail if tail else '')
open(p, 'w', encoding='utf-8', newline='').write(s)
print('replaced', i, j)
