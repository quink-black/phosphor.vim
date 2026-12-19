vim9script

# Unit tests for the --table-max-width probe and argument assembly, using stub
# glow binaries so no real glow install is needed. Run from the repo root:
#   vim -N -u NONE -i NONE --cmd 'set rtp^=$PWD' -S t/table_width.vim \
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
var TABLE_HELP = STOCK_HELP + [
  '      --table-max-width   keep a table at its natural width when it fits',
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

# Each scenario puts its own stub directory on PATH, so whichever glow happens
# to be installed cannot decide the outcome.
var stub_stock = tempname() .. '-phosphor-stock'
GlowStub(stub_stock, STOCK_HELP)
setenv('PATH', stub_stock)
g:phosphor_glow = stub_stock .. '/glow'
# A glow without the flag must never see it, even with the option on, and -w
# stays the preview width.
assert_equal(false, phosphor#glow#TableMaxWidthSupported())
g:phosphor_table_max_width = true
assert_equal(['-s', 'dark', '-w', '80', '-'], phosphor#glow#Args(80))
assert_equal(['-s', 'dark', '-w', '42', '-'], phosphor#glow#Args(42))

var stub_table = tempname() .. '-phosphor-table'
GlowStub(stub_table, TABLE_HELP)
setenv('PATH', stub_table)
g:phosphor_glow = stub_table .. '/glow'
assert_equal(true, phosphor#glow#TableMaxWidthSupported())
# Off by default: the flag appears only when the option asks for it.
g:phosphor_table_max_width = false
assert_equal(['-s', 'dark', '-w', '80', '-'], phosphor#glow#Args(80))
g:phosphor_table_max_width = true
assert_equal(['-s', 'dark', '-w', '80', '--table-max-width', '-'],
    \ phosphor#glow#Args(80))

setenv('PATH', save_path)
delete(stub_stock, 'rf')
delete(stub_table, 'rf')

if v:errors->empty()
  writefile(['PASS table_width'], '/dev/stderr')
else
  writefile(['FAIL table_width'] + v:errors, '/dev/stderr')
endif
