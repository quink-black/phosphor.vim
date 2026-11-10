vim9script

# Preview window management and render orchestration for phosphor.vim.

import autoload './phosphor/ansi.vim' as ansi
import autoload './phosphor/glow.vim' as glow

const PREVIEW_NAME = 'PhosphorPreview'
const SRC_VAR = 'phosphor_srcbuf'

# srcbuf -> pending debounce timer id.
var timers: dict<number> = {}

# The preview window for a source buffer, in any tab page. win_id2win() is
# current-tabpage only, so scan getwininfo() and match the window variable.
def FindPreview(srcbuf: number): dict<any>
  for w in getwininfo()
    if w.variables->has_key(SRC_VAR) && w.variables[SRC_VAR] == srcbuf
      return w
    endif
  endfor
  return {}
enddef

export def Open()
  if &filetype !=# 'markdown'
    echo 'phosphor: not a markdown buffer'
    return
  endif
  if !glow.Available()
    echo 'phosphor: glow not found on PATH'
    return
  endif
  var srcbuf = bufnr()
  if !FindPreview(srcbuf)->empty()
    return
  endif
  var curwin = win_getid()
  # A horizontal split gives glow the full terminal width; the vertical
  # default squeezes wide tables into half of it.
  if get(g:, 'phosphor_split', 'vertical') ==# 'horizontal'
    rightbelow new
  else
    rightbelow vnew
  endif
  setlocal buftype=nofile bufhidden=wipe noswapfile nomodifiable
  setlocal nonumber norelativenumber signcolumn=no
  # Wipe, not hide: the scratch buffer must vanish with its window, or the
  # next open hits E95 renaming a fresh buffer. The name carries the source
  # buffer number because previews for several markdown buffers live at the
  # same time; a shared name would make the second :file fail with E95 and
  # abort Open() with an orphan window FindPreview() cannot see.
  silent execute 'file ' .. fnameescape(PREVIEW_NAME .. ' ' .. srcbuf)
  var pwin = win_getid()
  setwinvar(pwin, SRC_VAR, srcbuf)
  win_gotoid(curwin)
  Render(srcbuf)
enddef

def CancelTimer(srcbuf: number)
  if timers->has_key(srcbuf)
    timer_stop(timers[srcbuf])
    timers->remove(srcbuf)
  endif
enddef

export def Close()
  var srcbuf = bufnr()
  CancelTimer(srcbuf)
  var win = FindPreview(srcbuf)
  if win->empty()
    return
  endif
  win_execute(win.winid, 'close')
enddef

export def Toggle()
  if FindPreview(bufnr())->empty()
    Open()
  else
    Close()
  endif
enddef

# Source buffers with an open preview, in any tab page, without duplicates.
# The image flag is global, so a toggle has to refresh every preview rather
# than the one belonging to bufnr(): that buffer is the preview itself when
# :PhosphorImages is run from the preview window.
def PreviewSources(): list<number>
  var srcs: list<number> = []
  for w in getwininfo()
    if w.variables->has_key(SRC_VAR) && srcs->index(w.variables[SRC_VAR]) < 0
      srcs->add(w.variables[SRC_VAR])
    endif
  endfor
  return srcs
enddef

# Flip image rendering and refresh the open previews synchronously; the echo
# comes first because a chafa render can take seconds on image-heavy
# documents.
export def ToggleImages(): bool
  if glow.ImageMode() ==# 'none'
    echo 'phosphor: ' .. get(g:, 'phosphor_glow', 'glow')
        .. ' has no image support; point g:phosphor_glow at a build with it'
    return glow.ImagesOn()
  endif
  var on = glow.ToggleImages()
  echo 'phosphor: image preview ' .. (on ? 'on' : 'off')
  for srcbuf in PreviewSources()
    Render(srcbuf)
  endfor
  return on
enddef

export def Update()
  var srcbuf = bufnr()
  if FindPreview(srcbuf)->empty()
    return
  endif
  CancelTimer(srcbuf)
  timers[srcbuf] = timer_start(get(g:, 'phosphor_debounce_ms', 300),
      \ (_) => Render(srcbuf))
enddef

export def Render(srcbuf: number)
  CancelTimer(srcbuf)
  var win = FindPreview(srcbuf)
  if win->empty()
    return
  endif
  if !bufexists(srcbuf)
    win_execute(win.winid, 'close')
    return
  endif
  if !bufloaded(win.bufnr)
    return
  endif
  # textoff covers number/sign/fold columns, so this is the text width.
  var width = max([20,
      \ win.width - win.textoff - get(g:, 'phosphor_width_slack', 8)])
  var dir = fnamemodify(bufname(srcbuf), ':p:h')
  var out = glow.Render(getbufline(srcbuf, 1, '$'), width, dir)
  if out->empty()
    return
  endif
  Apply(win.bufnr, ansi.ParseLines(out))
  # Keep the reading position stable across refreshes and the view pinned to
  # the left edge.
  win_execute(win.winid, 'noautocmd silent! normal! ' .. win.topline .. 'zt0')
enddef

def Apply(pbuf: number, res: dict<any>)
  var lines = res.lines->empty() ? [''] : res.lines
  var last = getbufinfo(pbuf)[0].linecount
  setbufvar(pbuf, '&modifiable', 1)
  prop_clear(1, last, {bufnr: pbuf})
  # deletebufline leaves exactly one empty line; setbufline replaces it and
  # appends the rest, so no leading blank line remains.
  deletebufline(pbuf, 1, last)
  setbufline(pbuf, 1, lines)
  setbufvar(pbuf, '&modifiable', 0)
  for key in res.runs->keys()
    prop_add_list({type: ansi.TypeFor(key), bufnr: pbuf}, res.runs[key])
  endfor
enddef
