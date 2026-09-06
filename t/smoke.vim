vim9script

# Unit test for autoload/phosphor/ansi.vim. No subprocess involved.
# Run from the repo root:
#   vim -N -u NONE -i NONE --cmd 'set rtp^=$PWD' -S t/smoke.vim \
#       -c 'if empty(v:errors) | qa! | else | cquit | endif'

test_override('autoload', 1)
runtime plugin/phosphor.vim
set t_Co=256

var ESC = "\e"

# writefile() to /dev/stderr fails with E482 when stderr is not open as a
# file (e.g. under CI); fall back to stdout.
def Report(lines: list<string>)
  try
    writefile(lines, '/dev/stderr')
  catch
    writefile(lines, '/dev/stdout')
  endtry
enddef

# Strip(): padding escapes collapse, empty pairs vanish, content survives.
var padded = ESC .. '[38;5;252m ' .. ESC .. '[0m'
    .. ESC .. '[38;5;252m' .. ESC .. '[0mX'
assert_equal(' X', phosphor#ansi#Strip(padded))

# ParseLines(): clean text, byte-column runs grouped by style key.
var raw = [ESC .. '[38;5;252mHello' .. ESC .. '[0m '
    .. ESC .. '[38;5;203;48;5;236;1mworld' .. ESC .. '[0m']
var res = phosphor#ansi#ParseLines(raw)
assert_equal(['Hello world'], res.lines)
assert_equal(-1, stridx(res.lines[0], ESC))
assert_equal([[1, 1, 1, 6]], res.runs['f252'])
assert_equal([[1, 7, 1, 12]], res.runs['f203_b236_b'])

# TypeFor(): highlight group and property type exist and point at each other.
var t1 = phosphor#ansi#TypeFor('f252')
assert_true(!prop_type_get(t1)->empty())
assert_equal('PhosphorF252', prop_type_get(t1).highlight)
assert_true(hlID('PhosphorF252') > 0)
assert_equal('252', synIDattr(hlID('PhosphorF252'), 'fg'))
phosphor#ansi#TypeFor('f203_b236_b')
assert_equal('203', synIDattr(hlID('PhosphorF203B236B'), 'fg'))
assert_equal('236', synIDattr(hlID('PhosphorF203B236B'), 'bg'))
assert_equal('1', synIDattr(hlID('PhosphorF203B236B'), 'bold'))

# Apply the runs to a scratch buffer with prop_add_list().
enew
setlocal buftype=nofile
setline(1, res.lines)
for k in res.runs->keys()
  prop_add_list({type: phosphor#ansi#TypeFor(k), bufnr: bufnr('%')},
      \ res.runs[k])
endfor
assert_equal(2, prop_list(1)->len())
assert_match('^phosphor_', prop_list(1)[0].type)
bwipe!

# Degrade path: on an 8-color terminal a 256-color fg maps to 0-7, and the
# OptionSet hook makes already-cached groups redefine on next use.
set t_Co=8
phosphor#ansi#TypeFor('f252')
assert_true(str2nr(synIDattr(hlID('PhosphorF252'), 'fg')) < 8,
    \ 't_Co change redefines cached groups')
var res8 = phosphor#ansi#ParseLines([ESC .. '[38;5;200mbright' .. ESC .. '[0m'])
phosphor#ansi#TypeFor('f200')
assert_true(hlID('PhosphorF200') > 0)
assert_true(str2nr(synIDattr(hlID('PhosphorF200'), 'fg')) < 8)
set t_Co=256

# Non-SGR escapes (e.g. EL, ED) never reach the preview text.
var res3 = phosphor#ansi#ParseLines(['a' .. ESC .. '[Kb' .. ESC .. '[2Jc'])
assert_equal(['abc'], res3.lines)

# OSC 8 hyperlinks are stripped, the visible payload text is kept.
var BEL = nr2char(7)
var res7 = phosphor#ansi#ParseLines(
    ['a' .. ESC .. ']8;id=1;pic.png' .. BEL .. 'the logo'
    .. ESC .. ']8;;' .. BEL .. 'b'])
assert_equal(['athe logob'], res7.lines)
assert_equal(-1, stridx(res7.lines[0], ESC))

# 24-bit color: hex key, ctermfg converted to the 256-color cube.
var res4 = phosphor#ansi#ParseLines(
    [ESC .. '[38;2;10;200;30mtrue' .. ESC .. '[0m', 'plain'])
assert_equal(['true', 'plain'], res4.lines)
assert_equal([[1, 1, 1, 5]], res4.runs['fx0ac81e'])
phosphor#ansi#TypeFor('fx0ac81e')
assert_equal('41', synIDattr(hlID('PhosphorFx0ac81e'), 'fg'))
assert_equal('#0ac81e', synIDattr(hlID('PhosphorFx0ac81e'), 'fg', 'gui'))

# The fork emits bare ESC[m resets; they normalize like ESC[0m and parse as
# reset.
var forkpad = ESC .. '[38;5;252m ' .. ESC .. '[m'
    .. ESC .. '[38;5;252m' .. ESC .. '[mX'
assert_equal(' X', phosphor#ansi#Strip(forkpad))

# Reverse video: attr 'inverse' in the highlight, key letter v, distinct
# from italic.
var resrev = phosphor#ansi#ParseLines([ESC .. '[7;38;5;1mrev' .. ESC .. '[m'])
assert_equal([[1, 1, 1, 4]], resrev.runs['f1_v'])
phosphor#ansi#TypeFor('f1_v')
assert_equal('1', synIDattr(hlID('PhosphorF1V'), 'inverse'))

# Attribute-only styles get a default-color segment so keys and highlight
# group names stay well formed.
var res6 = phosphor#ansi#ParseLines([ESC .. '[3mit' .. ESC .. '[0m'])
assert_equal(['fd_i'], res6.runs->keys())
phosphor#ansi#TypeFor('fd_i')
assert_equal('1', synIDattr(hlID('PhosphorFdI'), 'italic'))

# Truncated extended-color sequences consume the rest; their components are
# not re-parsed as standalone SGR codes (22 would clear bold, 4 underline).
var res5 = phosphor#ansi#ParseLines(
    [ESC .. '[1m' .. ESC .. '[38;2;22;4mgone' .. ESC .. '[0m'])
assert_equal(['gone'], res5.lines)
assert_equal(['fd_b'], res5.runs->keys(), 'truncated truecolor adds no styling')

# Near-white grays pick the nearer of the gray ramp top (238) and white.
phosphor#ansi#ParseLines([ESC .. '[38;2;240;240;240mgray' .. ESC .. '[0m'])
phosphor#ansi#TypeFor('fxf0f0f0')
assert_equal('255', synIDattr(hlID('PhosphorFxf0f0f0'), 'fg'))
phosphor#ansi#ParseLines([ESC .. '[38;2;250;250;250mgray' .. ESC .. '[0m'])
phosphor#ansi#TypeFor('fxfafafa')
assert_equal('231', synIDattr(hlID('PhosphorFxfafafa'), 'fg'))

if v:errors->empty()
  Report(['PASS smoke'])
else
  Report(['FAIL smoke'] + v:errors)
endif
