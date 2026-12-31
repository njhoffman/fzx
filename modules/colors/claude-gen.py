#!/usr/bin/env python3
"""Write claude-themes.tsv: the colors of Claude Code's built-in themes, for the colors module's claude mode.

  claude-gen.py CLI.JS CLAUDE VERSION > claude-themes.tsv

Claude Code documents its color tokens but not their values. The releases up to 2.1.112 are plain JavaScript: CLI.JS
is that release's cli.js (npm pack @anthropic-ai/claude-code@2.1.112). Later ones are compiled, and hold the values
without their tokens: a value that CLAUDE (the installed program, of VERSION) no longer has gets a "?" after it.
"""
import mmap
import re
import sys

BASES = ['dark', 'light', 'dark-daltonized', 'light-daltonized', 'dark-ansi', 'light-ansi']
TOKENS = '''claude|the brand accent: the spinner, the assistant's label
text|the default text
inverseText|text on colored backgrounds, such as status badges
inactive|hints, timestamps, disabled items
subtle|faint borders, dividers and symbols
suggestion|autocomplete, and the selection in pickers
permission|the border of permission prompts
remember|memory and CLAUDE.md
success|status: success
error|status: error
warning|status: warning, and auto mode
merged|a merged pull request
promptBorder|the border of the input box
planMode|plan mode
autoAccept|accept-edits mode
bashBorder|the input box's border while typing a ! command
ide|the IDE connection
fastMode|fast mode
effortUltra|the ultracode tag on the input box's border
diffAdded|diff: background of added lines
diffRemoved|diff: background of removed lines
diffAddedDimmed|diff: added lines in the diff after an edit is refused
diffRemovedDimmed|diff: removed lines in the diff after an edit is refused
diffAddedWord|diff: the words added in a line
diffRemovedWord|diff: the words removed from a line
userMessageBackground|behind your messages
userMessageBackgroundHover|behind your message under the mouse, or expanded (fullscreen)
bashMessageBackgroundColor|behind ! commands
memoryBackgroundColor|behind # memory entries
selectionBg|text selected with the mouse (fullscreen)
composerSidebarBackground|the panel beside the conversation (fullscreen)
rate_limit_fill|/usage: the used part of the meter
rate_limit_empty|/usage: the rest of the meter
briefLabelYou|the "You" label
briefLabelClaude|the "Claude" label
claudeShimmer|the spinner's lighter shade of claude
warningShimmer|the spinner's lighter shade of warning
permissionShimmer|the spinner's lighter shade of permission
promptBorderShimmer|the spinner's lighter shade of promptBorder
inactiveShimmer|the spinner's lighter shade of inactive
fastModeShimmer|the spinner's lighter shade of fastMode'''.split('\n')
AGENTS = 'red blue green yellow purple orange pink cyan'.split()
RAINBOW = 'red orange yellow green blue indigo violet'.split()


def tables(js):
    out = {}
    for x in re.finditer(r'promptBorderShimmer:"', js):
        a, b = js.rfind('{', 0, x.start()), js.find('}', x.start())
        var = re.search(r'([\w$]+)=$', js[a - 40:a])
        if not var:
            continue
        name = re.search(r'case"([\w-]+)":return ' + re.escape(var[1]) + r'(?![\w$])', js)
        out[name[1] if name else 'dark'] = dict(re.findall(r'([\w$]+):"([^"]*)"', js[a:b]))
    return out


def main():
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    with open(sys.argv[1], encoding='utf8', errors='replace') as f:
        themes = tables(f.read())
    missing = [b for b in BASES if b not in themes]
    if missing:
        sys.exit(f'claude-gen: no table for {", ".join(missing)}')
    with open(sys.argv[2], 'rb') as f:
        m = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)
        now = {x.group().decode().replace(' ', '') for x in re.finditer(rb'rgb\(\d{1,3}, ?\d{1,3}, ?\d{1,3}\)', m)}
    rows = [t.split('|', 1) for t in TOKENS]
    rows += [[f'{c}_FOR_SUBAGENTS_ONLY', f'a subagent with color: {c}'] for c in AGENTS]
    rows += [[f'rainbow_{c}{s}', f'the word ultrathink in the input box{", its shimmer" if s else ""}']
             for c in RAINBOW for s in ('', '_shimmer')]
    print("# Claude Code's built-in themes: token, what it colors, its value in each (- : not known).")
    print(f'# Written by claude-gen.py: values of 2.1.112; "?" after one: not among the values of {sys.argv[3]}.')
    print('\t'.join(['#token', 'description'] + BASES))
    for token, desc in rows:
        cells = []
        for b in BASES:
            v = themes[b].get(token, '-').replace(' ', '')
            if v.startswith('rgb('):
                v = '#%02x%02x%02x' % tuple(map(int, v[4:-1].split(','))) + ('' if v in now else '?')
            cells.append(v)
        print('\t'.join([token, desc] + cells))


main()
