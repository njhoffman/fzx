#!/usr/bin/env python3
# lint-and.py [--fix]: assertion lines in test/*.bats joined by a top-level && (outside [[ ]], quotes and $( )).
# bats runs a test under errexit, which ignores a failure in any part of an && list but the last, so a false
# first check lets the test pass. Such a line ends in `|| false`; --fix appends it. Run by `just lint`.
import re, sys, glob, os
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
fix = '--fix' in sys.argv

def top_level_and(s):
    # the start of the part after the last top-level &&, or 0 for none
    i, n = 0, len(s); q = None; dbr = 0; par = 0; last = 0
    while i < n:
        c = s[i]
        if q == "'":
            if c == "'": q = None
        elif q == '$':  # $'...'
            if c == '\\': i += 1
            elif c == "'": q = None
        elif q == '"':
            if c == '\\': i += 1
            elif c == '"': q = None
            elif s.startswith('$(', i): par += 1; i += 1
            elif c == ')' and par: par -= 1
        else:
            if c == '\\': i += 1
            elif s.startswith("$'", i): q = '$'; i += 1
            elif c == "'": q = "'"
            elif c == '"': q = '"'
            elif s.startswith('$(', i): par += 1; i += 1
            elif c == '(' : par += 1
            elif c == ')' and par: par -= 1
            elif s.startswith('[[', i) and (i == 0 or s[i-1] in ' \t(!'): dbr += 1; i += 1
            elif s.startswith(']]', i) and dbr: dbr -= 1; i += 1
            elif s.startswith('&&', i) and not dbr and not par: last = i + 2
            elif c == '#' and (i == 0 or s[i-1] in ' \t') and not dbr and not par: break
        i += 1
    return last

start = re.compile(r'^\s*(\[\[? |grep -q|! )')
n = 0; files = {}
for f in sorted(glob.glob('test/*.bats')):
    lines = open(f).read().split('\n')
    intest = False; heredoc = None
    for i, l in enumerate(lines):
        s = l.rstrip()
        if heredoc:
            if s.strip() == heredoc: heredoc = None
            continue
        m = re.search(r"<<-?\s*['\"]?(\w+)['\"]?", s)
        if m and not s.strip().startswith('#'): heredoc = m.group(1)
        if s.startswith('@test'): intest = True; continue
        if s == '}': intest = False; continue
        if not intest or not start.match(s) or s.endswith('\\') or (i and lines[i-1].rstrip().endswith('\\')): continue
        if re.search(r'(\|\||&&)\s*(false|return 1|exit 1|fail.*)\s*$', s): continue
        last = top_level_and(s)
        # an && whose last part is no check is a condition (&& break, && bad+=(...)), not an assertion
        if not last or not start.match(s[last:].lstrip().split('||')[0]): continue
        n += 1; files[f] = files.get(f, 0) + 1
        if fix: lines[i] = s + ' || false'
        else: print(f'{f}:{i+1}: an && list of checks fails only on its last part: end it with || false')
    if fix: open(f, 'w').write('\n'.join(lines))
if n and not fix: sys.exit(1)
