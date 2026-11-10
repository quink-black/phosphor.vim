vim9script

# End-to-end test: render t/fixtures/doc.md with the real glow binary and
# inspect the preview window. Run from the repo root:
#   vim -N -u NONE -i NONE --cmd 'set rtp^=$PWD' -S t/glow_e2e.vim \
#       -c 'if empty(v:errors) | qa! | else | cquit | endif'

test_override('autoload', 1)
set t_Co=256
runtime plugin/phosphor.vim

var ESC = nr2char(27)

# writefile() to /dev/stderr fails with E482 when stderr is not open as a
# file (e.g. under CI); fall back to stdout.
def Report(lines: list<string>)
  try
    writefile(lines, '/dev/stderr')
  catch
    writefile(lines, '/dev/stdout')
  endtry
enddef

execute 'edit t/fixtures/doc.md'
setfiletype markdown
var srcbuf = bufnr()

phosphor#Open()
var open_error = v:shell_error

var win: dict<any> = {}
for w in getwininfo()
  if get(w.variables, 'phosphor_srcbuf', -1) == srcbuf
    win = w
  endif
endfor
assert_false(win->empty(), 'preview window should exist')

var pbuf = win.bufnr
var text = getbufline(pbuf, 1, '$')->join("\n")
assert_equal(-1, stridx(text, ESC), 'preview buffer must not contain ESC')
assert_true(getbufinfo(pbuf)[0].linecount > 1, 'preview should have content')
assert_true(stridx(text, 'bold') >= 0, 'fixture text should be rendered')
assert_equal(false, getbufvar(pbuf, '&modifiable'), 'preview stays read-only')

var nprops = 0
for lnum in range(1, getbufinfo(pbuf)[0].linecount)
  for p in prop_list(lnum, {bufnr: pbuf})
    assert_match('^phosphor_', p.type)
    nprops += 1
  endfor
endfor
assert_true(nprops > 0, 'preview should carry phosphor_* text properties')
assert_equal(0, open_error, 'glow should exit cleanly')

# Shell metacharacters in user-set options must survive quoting: /bin/echo
# just prints its arguments, so the style value must come out intact and the
# shell must not see a syntax error.
g:phosphor_glow = '/bin/echo'
g:phosphor_style = "a';b"
var echoed = phosphor#glow#Render(['x'], 60, '/tmp')
assert_true(echoed->join(' ') =~ "a';b",
    \ 'option values survive shell quoting')
g:phosphor_glow = 'glow'
g:phosphor_style = 'dark'

# A second markdown buffer gets its own preview: the buffer name carries the
# source buffer number, so the second :file cannot hit E95 and abort Open()
# with an orphan window.
enew!
setfiletype markdown
call setline(1, ['# Second document'])
var srcbuf2 = bufnr()
phosphor#Open()
var win2: dict<any> = {}
for w in getwininfo()
  if get(w.variables, 'phosphor_srcbuf', -1) == srcbuf2
    win2 = w
  endif
endfor
assert_false(win2->empty(), 'second source buffer gets its own preview')
assert_match('^PhosphorPreview \d\+$', bufname(win2.bufnr),
    \ 'preview buffer is named after its source buffer')
var win1 = false
for w in getwininfo()
  if get(w.variables, 'phosphor_srcbuf', -1) == srcbuf
    win1 = true
  endif
endfor
assert_true(win1, 'first preview still open alongside the second')

# Close only tears down the current buffer's preview.
phosphor#Close()
var win2gone = true
var win1kept = false
for w in getwininfo()
  if get(w.variables, 'phosphor_srcbuf', -1) == srcbuf2
    win2gone = false
  elseif get(w.variables, 'phosphor_srcbuf', -1) == srcbuf
    win1kept = true
  endif
endfor
assert_true(win2gone, 'second preview closed')
assert_true(win1kept, 'first preview survives the second close')

execute 'buffer! ' .. srcbuf
phosphor#Close()
var win1gone = true
for w in getwininfo()
  if get(w.variables, 'phosphor_srcbuf', -1) == srcbuf
    win1gone = false
  endif
endfor
assert_true(win1gone, 'first preview closes from its own buffer')

# Pressing F5 must actually toggle the preview. The plugin ships no
# mappings, so the test binds the key the way a vimrc would; <Cmd>call, not
# a bare call, because the <Cmd> body runs as a plain command line.
setfiletype markdown
nnoremap <buffer> <F5> <Cmd>call phosphor#Toggle()<CR>
feedkeys("\<F5>", 'mx')
var f5win = false
for w in getwininfo()
  if get(w.variables, 'phosphor_srcbuf', -1) == bufnr()
    f5win = true
  endif
endfor
assert_true(f5win, 'F5 opens the preview')
feedkeys("\<F5>", 'mx')
var f5gone = true
for w in getwininfo()
  if get(w.variables, 'phosphor_srcbuf', -1) == bufnr()
    f5gone = false
  endif
endfor
assert_true(f5gone, 'F5 closes the preview')

# g:phosphor_split picks the direction. A horizontal split spans the whole
# screen width and stacks the preview, which is what wide tables need; the
# default keeps the side-by-side split.
def PreviewWin(): dict<any>
  for w in getwininfo()
    if get(w.variables, 'phosphor_srcbuf', -1) == bufnr()
      return w
    endif
  endfor
  return {}
enddef

assert_equal('vertical', g:phosphor_split, 'split defaults to vertical')

g:phosphor_split = 'horizontal'
phosphor#Toggle()
var hwin = PreviewWin()
assert_false(hwin->empty(), 'horizontal preview should exist')
assert_equal(&columns, hwin.width, 'horizontal split uses the full width')
assert_true(hwin.height < &lines, 'horizontal split stacks the windows')
phosphor#Toggle()

g:phosphor_split = 'vertical'
phosphor#Toggle()
var vwin = PreviewWin()
assert_false(vwin->empty(), 'vertical preview should exist')
assert_true(vwin.width < &columns, 'vertical split narrows the windows')
assert_true(vwin.height > &lines / 2, 'vertical split keeps full height')
phosphor#Toggle()

if v:errors->empty()
  Report(['PASS glow_e2e'])
else
  Report(['FAIL glow_e2e'] + v:errors)
endif
