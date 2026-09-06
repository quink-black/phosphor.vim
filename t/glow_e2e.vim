vim9script

# End-to-end test: render t/fixtures/doc.md with the real glow binary and
# inspect the preview window. Run from the repo root:
#   vim -N -u NONE -i NONE --cmd 'set rtp^=$PWD' -S t/glow_e2e.vim \
#       -c 'if empty(v:errors) | qa! | else | cquit | endif'

test_override('autoload', 1)
set t_Co=256
runtime plugin/phosphor.vim

var ESC = nr2char(27)

execute 'edit t/fixtures/doc.md'
setfiletype markdown
var srcbuf = bufnr()

phosphor#Open()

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
assert_equal(0, v:shell_error, 'glow should exit cleanly')

# Close tears the window down.
phosphor#Close()
var still = false
for w in getwininfo()
  if get(w.variables, 'phosphor_srcbuf', -1) == srcbuf
    still = true
  endif
endfor
assert_false(still, 'preview window should be gone after close')

if v:errors->empty()
  writefile(['PASS glow_e2e'], '/dev/stderr')
else
  writefile(['FAIL glow_e2e'] + v:errors, '/dev/stderr')
endif
