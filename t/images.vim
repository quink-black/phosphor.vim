vim9script

# Unit tests for the glow image flag probe and argument assembly, using stub
# glow/chafa binaries so no real glow install is needed. Run from the repo root:
#   vim -N -u NONE -i NONE --cmd 'set rtp^=$PWD' -S t/images.vim \
#       -c 'if empty(v:errors) | qa! | else | cquit | endif'

test_override('autoload', 1)
set t_Co=256
runtime plugin/phosphor.vim

def MakeStub(dir: string, name: string, body: list<string>)
  mkdir(dir, 'p')
  writefile(body, dir .. '/' .. name)
  setfperm(dir .. '/' .. name, 'rwxr-xr-x')
enddef

var STOCK_HELP = [
  'usage: glow [flags]',
  '  -s, --style string   style name or JSON path (default "auto")',
  '  -w, --width uint     word-wrap at width',
]
var FORK_HELP = STOCK_HELP + [
  '      --image-preview   render images as terminal art (requires chafa)',
  '      --image-max-rows int   maximum rows an image may occupy (0 for no limit)',
]

# The stub echoes its help line by line with the shell builtin: the flag lines
# must come out as text, not run as shell commands, and the stub must not
# depend on anything on PATH.
def GlowStub(dir: string, help: list<string>)
  var body = ['#!/bin/sh']
  for l in help
    body->add('echo ' .. string(l))
  endfor
  MakeStub(dir, 'glow', body)
enddef

var save_path = getenv('PATH')

# Each scenario puts its own stub directory on PATH, so whichever glow and
# chafa happen to be installed cannot decide the outcome.
var stub_none = tempname() .. '-phosphor-none'
GlowStub(stub_none, STOCK_HELP)
MakeStub(stub_none, 'chafa', ['exit 0'])
setenv('PATH', stub_none)
g:phosphor_glow = stub_none .. '/glow'
# Mode 'none': no image flags, so Args() grows none even with the toggle on.
assert_equal('none', phosphor#glow#ImageMode())
assert_equal(true, phosphor#glow#ToggleImages())
assert_equal(['-s', 'dark', '-w', '80', '-'], phosphor#glow#Args(80))
assert_equal(false, phosphor#glow#ToggleImages())

# Mode 'art': fork flags plus chafa on PATH. Images default off, so the flags
# suppress token injection; toggled on, they cap the art height instead.
var stub_art = tempname() .. '-phosphor-art'
GlowStub(stub_art, FORK_HELP)
MakeStub(stub_art, 'chafa', ['exit 0'])
setenv('PATH', stub_art .. ':' .. save_path)
g:phosphor_glow = stub_art .. '/glow'
assert_equal('art', phosphor#glow#ImageMode())
assert_equal(['-s', 'dark', '-w', '80', '--image-preview=false', '-'],
    \ phosphor#glow#Args(80))
g:phosphor_image_max_rows = 25
assert_equal(true, phosphor#glow#ToggleImages())
assert_equal(['-s', 'dark', '-w', '80', '--image-preview', '--image-max-rows',
    \ '25', '-'], phosphor#glow#Args(80))

# Mode 'off': fork flags but no chafa reachable on PATH (this machine has a
# real /usr/bin/chafa, so PATH is the stub dir alone); token injection stays
# suppressed even with the toggle left on from the previous case.
var stub_off = tempname() .. '-phosphor-off'
GlowStub(stub_off, FORK_HELP)
setenv('PATH', stub_off)
g:phosphor_glow = stub_off .. '/glow'
assert_equal('off', phosphor#glow#ImageMode())
assert_equal(['-s', 'dark', '-w', '80', '--image-preview=false', '-'],
    \ phosphor#glow#Args(80))

setenv('PATH', save_path)
delete(stub_none, 'rf')
delete(stub_art, 'rf')
delete(stub_off, 'rf')

if v:errors->empty()
  writefile(['PASS images'], '/dev/stderr')
else
  writefile(['FAIL images'] + v:errors, '/dev/stderr')
endif
