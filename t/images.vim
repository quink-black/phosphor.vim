vim9script

# Unit tests for the glow image flag probe and argument assembly, using stub
# glow/chafa binaries so no fork install is needed. Run from the repo root:
#   vim -N -u NONE -i NONE --cmd 'set rtp^=$PWD' -S t/images.vim \
#       -c 'if empty(v:errors) | qa! | else | cquit | endif'

test_override('autoload', 1)
set t_Co=256
runtime plugin/phosphor.vim

# Mode 'none': the upstream glow on PATH has no image flags, so Args() must
# not grow any image flag even with the toggle flipped on.
assert_equal('none', phosphor#glow#ImageMode())
assert_equal(['-s', 'dark', '-w', '80', '-'], phosphor#glow#Args(80))

def MakeStub(dir: string, name: string, body: list<string>)
  mkdir(dir, 'p')
  writefile(['#!/bin/sh'] + body, dir .. '/' .. name)
  setfperm(dir .. '/' .. name, 'rwxr-xr-x')
enddef

var FORK_HELP = [
  'usage: glow [flags]',
  '      --image-preview   render images as terminal art (requires chafa)',
  '      --image-max-rows int   maximum rows an image may occupy (0 for no limit)',
]

# The stub echoes its help line by line with the shell builtin: the flag
# lines must come out as text, not run as shell commands, and the stub must
# not depend on anything on PATH.
def ForkStub(dir: string)
  var body = ['#!/bin/sh']
  for l in FORK_HELP
    body->add('echo ' .. string(l))
  endfor
  MakeStub(dir, 'glow', body)
enddef

# Mode 'art': fork flags plus chafa on PATH. Images default off, so the flags
# suppress token injection; toggled on, they cap the art height instead.
var stub_art = tempname() .. '-phosphor-art'
ForkStub(stub_art)
MakeStub(stub_art, 'chafa', ['exit 0'])
var save_path = getenv('PATH')
setenv('PATH', stub_art .. ':' .. save_path)
g:phosphor_glow = stub_art .. '/glow'
assert_equal('art', phosphor#glow#ImageMode())
assert_equal(['-s', 'dark', '-w', '80', '--image-preview=false', '-'],
    \ phosphor#glow#Args(80))
g:phosphor_image_max_rows = 25
assert_equal(true, phosphor#glow#ToggleImages())
assert_equal(['-s', 'dark', '-w', '80', '--image-max-rows', '25', '-'],
    \ phosphor#glow#Args(80))
setenv('PATH', save_path)

# Mode 'off': fork flags but no chafa reachable on PATH (this machine has a
# real /usr/bin/chafa, so shrink PATH to the stub dir alone); token injection
# is suppressed regardless of the toggle state.
var stub_off = tempname() .. '-phosphor-off'
ForkStub(stub_off)
setenv('PATH', stub_off)
g:phosphor_glow = stub_off .. '/glow'
assert_equal('off', phosphor#glow#ImageMode())
assert_equal(['-s', 'dark', '-w', '80', '--image-preview=false', '-'],
    \ phosphor#glow#Args(80))
setenv('PATH', save_path)

delete(stub_art, 'rf')
delete(stub_off, 'rf')

if v:errors->empty()
  writefile(['PASS images'], '/dev/stderr')
else
  writefile(['FAIL images'] + v:errors, '/dev/stderr')
endif
