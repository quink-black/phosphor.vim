vim9script

# ANSI SGR -> text property highlighting for the phosphor preview buffer.
#
# The SGR-to-highlight mapping and the 256-color/RGB conversions follow the
# design of AnsiEsc.vim by Charles E. Campbell (2004-2014, VIM LICENSE, vim.org
# script #302); see LICENSE-AnsiEsc. This is a clean-room rewrite in Vim9
# script: no AnsiEsc code is used.

const SGR_PAT = '\e\[\([0-9;]*\)m'
const NON_SGR_PAT = '\e\[[0-9;?]*[A-Za-z]'
# OSC 8 hyperlinks (the fork wraps image alt text in them), terminated by BEL
# or ST. The visible text between the open and close sequences is kept.
const OSC_PAT = '\e\]8;.\{-}\%(\%x07\|\e\\\)'

def StripNonSgr(text: string): string
  return text
    ->substitute(NON_SGR_PAT, '', 'g')
    ->substitute(OSC_PAT, '', 'g')
enddef

# Basic 16-color palette, xterm defaults. Blue 4 is xterm's documented
# #0000ee outlier rather than the #cd.. ramp the other colors follow, and
# bright blue is #5c5cff; the table is not a uniform ramp.
const BASIC_RGB = [
  [0, 0, 0], [205, 0, 0], [0, 205, 0], [205, 205, 0],
  [0, 0, 238], [205, 0, 205], [0, 205, 205], [229, 229, 229],
  [127, 127, 127], [255, 0, 0], [0, 255, 0], [255, 255, 0],
  [92, 92, 255], [255, 0, 255], [0, 255, 255], [255, 255, 255],
]

# 6x6x6 color cube levels.
const CUBE_LEVELS = [0, 95, 135, 175, 215, 255]

# style key -> style dict, populated during ParseLines.
var key_styles: dict<any> = {}

# style key -> text property type name.
var type_cache: dict<string> = {}

def NewStyle(): dict<any>
  return {fg: '', bg: '', attrs: []}
enddef

def IsPlain(style: dict<any>): bool
  return style.fg == '' && style.bg == '' && style.attrs->empty()
enddef

def AddAttr(style: dict<any>, attr: string)
  if style.attrs->index(attr) < 0
    style.attrs->add(attr)
  endif
enddef

def RemoveAttr(style: dict<any>, attr: string)
  style.attrs = style.attrs->filter((_, v) => v !=# attr)
enddef

def ApplyParams(style: dict<any>, params: string)
  var codes = split(params, ';', true)
  var i = 0
  while i < len(codes)
    var c = str2nr(codes[i])
    if c == 0
      style.fg = ''
      style.bg = ''
      style.attrs = []
    elseif c == 1
      AddAttr(style, 'bold')
    elseif c == 3
      AddAttr(style, 'italic')
    elseif c == 4
      AddAttr(style, 'underline')
    elseif c == 7
      AddAttr(style, 'inverse')
    elseif c == 9
      AddAttr(style, 'strikethrough')
    elseif c == 22
      RemoveAttr(style, 'bold')
    elseif c == 23
      RemoveAttr(style, 'italic')
    elseif c == 24
      RemoveAttr(style, 'underline')
    elseif c == 27
      RemoveAttr(style, 'inverse')
    elseif c == 29
      RemoveAttr(style, 'strikethrough')
    elseif c >= 30 && c <= 37
      style.fg = string(c - 30)
    elseif c == 39
      style.fg = ''
    elseif c >= 40 && c <= 47
      style.bg = string(c - 40)
    elseif c == 49
      style.bg = ''
    elseif c >= 90 && c <= 97
      style.fg = string(c - 90 + 8)
    elseif c >= 100 && c <= 107
      style.bg = string(c - 100 + 8)
    elseif c == 38 || c == 48
      if i + 1 < len(codes) && str2nr(codes[i + 1]) == 5 && i + 2 < len(codes)
        var n = string(str2nr(codes[i + 2]))
        if c == 38
          style.fg = n
        else
          style.bg = n
        endif
        i += 2
      elseif i + 4 < len(codes) && str2nr(codes[i + 1]) == 2
        var hex = printf('#%02x%02x%02x', str2nr(codes[i + 2]),
              \ str2nr(codes[i + 3]), str2nr(codes[i + 4]))
        if c == 38
          style.fg = hex
        else
          style.bg = hex
        endif
        i += 4
      else
        # Truncated 38/48 sequence: the remaining parameters belong to the
        # missing color components, not to standalone SGR codes; drop them.
        i = len(codes)
      endif
    endif
    i += 1
  endwhile
enddef

def ColorFrag(prefix: string, color: string): string
  if color == ''
    return ''
  endif
  return prefix .. (color[0] == '#' ? 'x' .. color[1 : ] : color)
enddef

# One letter per attribute for the style key; inverse gets 'v' because
# italic already took 'i'.
def AttrKey(attr: string): string
  return attr ==# 'inverse' ? 'v' : attr[0]
enddef

def StyleKey(style: dict<any>): string
  var key = ColorFrag('f', style.fg)
  var bgfrag = ColorFrag('b', style.bg)
  if bgfrag != ''
    key ..= '_' .. bgfrag
  endif
  if key == '' && !style.attrs->empty()
    # Attribute-only style with default colors still needs a color segment
    # so the key and group name stay well-formed.
    key = 'fd'
  endif
  for a in sort(copy(style.attrs))
    key ..= '_' .. AttrKey(a)
  endfor
  return key
enddef

def AddRun(runs: dict<any>, style: dict<any>, range: list<number>)
  var key = StyleKey(style)
  if !key_styles->has_key(key)
    key_styles[key] = deepcopy(style)
  endif
  if runs->has_key(key)
    runs[key]->add(range)
  else
    runs[key] = [range]
  endif
enddef

# Collapse the padding escape pairs glow's dark style wraps around every
# padding space, and drop zero-width empty pairs. Keeps the spaces themselves,
# so padding alignment is preserved. The reset side of a pair is `\e[0m` from
# upstream glow and the bare `\e[m` from the fork, hence [0]* in the pattern.
# The patterns are line-local.
def Normalize(line: string): string
  return line
    ->substitute('\e\[[0-9;]*m \e\[[0]*m', ' ', 'g')
    ->substitute('\e\[[0-9;]*m\e\[[0]*m', '', 'g')
enddef

# Normalize() applied to a whole rendered document. The patterns are
# line-local, so mapping Normalize() over the lines is equivalent and keeps
# one source of truth.
export def Strip(raw: string): string
  return split(raw, "\n", 1)->mapnew((_, l) => Normalize(l))->join("\n")
enddef

# Normalize and split rendered lines into clean text plus byte-column runs
# grouped by style key. Columns are byte columns because text properties
# address bytes; the escape sequences are pure ASCII, so a run's length is
# the same in the raw and cleaned line.
export def ParseLines(raw: list<string>): dict<any>
  var lines: list<string> = []
  var runs: dict<any> = {}
  var lnum = 0
  for line in raw
    lnum += 1
    var srcline = Normalize(line)
    var clean = ''
    var col = 1
    var prev = 0
    var style = NewStyle()
    while true
      var m = matchstrpos(srcline, SGR_PAT, prev)
      if m[1] < 0
        break
      endif
      var seg = StripNonSgr(strpart(srcline, prev, m[1] - prev))
      clean ..= seg
      if seg != '' && !IsPlain(style)
        AddRun(runs, style, [lnum, col, lnum, col + strlen(seg)])
      endif
      col += strlen(seg)
      prev = m[2]
      ApplyParams(style, strpart(srcline, m[1] + 2, m[2] - m[1] - 3))
    endwhile
    var tail = StripNonSgr(strpart(srcline, prev))
    clean ..= tail
    if tail != '' && !IsPlain(style)
      AddRun(runs, style, [lnum, col, lnum, col + strlen(tail)])
    endif
    lines->add(clean)
  endfor
  return {lines: lines, runs: runs}
enddef

def Ansi2Gui(n: number): string
  if n < 16
    var rgb = BASIC_RGB[n]
    return printf('#%02x%02x%02x', rgb[0], rgb[1], rgb[2])
  elseif n < 232
    var c = n - 16
    return printf('#%02x%02x%02x', CUBE_LEVELS[c / 36],
          \ CUBE_LEVELS[(c % 36) / 6], CUBE_LEVELS[c % 6])
  else
    var gray = 8 + 10 * (n - 232)
    return printf('#%02x%02x%02x', gray, gray, gray)
  endif
enddef

def Rgb2Cterm(rgb: string): number
  var r = str2nr(rgb[1 : 2], 16)
  var g = str2nr(rgb[3 : 4], 16)
  var b = str2nr(rgb[5 : 6], 16)
  if r == g && g == b
    if r < 8
      return 16
    endif
    # Grays past the ramp top (238, index 255) go to whichever of 238 and
    # white (231) is nearer.
    if r >= 247
      return 231
    elseif r > 238
      return 255
    endif
    return 232 + float2nr(round((r - 8.0) / 10.0))
  endif
  return 16 + 36 * float2nr(round(r * 5.0 / 255.0))
      \ + 6 * float2nr(round(g * 5.0 / 255.0))
      \ + float2nr(round(b * 5.0 / 255.0))
enddef

def NearestBasic(rgb: string, count: number): number
  var r = str2nr(rgb[1 : 2], 16)
  var g = str2nr(rgb[3 : 4], 16)
  var b = str2nr(rgb[5 : 6], 16)
  var best = 0
  var bestd = 999999999
  for i in range(count)
    var p = BASIC_RGB[i]
    var d = (p[0] - r) * (p[0] - r) + (p[1] - g) * (p[1] - g)
        \ + (p[2] - b) * (p[2] - b)
    if d < bestd
      bestd = d
      best = i
    endif
  endfor
  return best
enddef

# Terminal color index for a parsed color: palette index, 256-color cube
# index, or nearest basic color when the terminal cannot show more.
# t_* options are strings, so &t_Co needs str2nr before comparing.
def CtermIndex(color: string, rgb: string): string
  var tco = str2nr(&t_Co)
  var is_index = color[0] != '#'
  if tco >= 256
    return is_index ? color : string(Rgb2Cterm(rgb))
  endif
  var count = tco >= 16 ? 16 : 8
  return string(NearestBasic(rgb, count))
enddef

def ColorRgb(color: string): string
  return color[0] == '#' ? color : Ansi2Gui(str2nr(color))
enddef

# Key segments cannot collide: color fragments start with f/b and carry the
# value, attribute fragments are a single letter. split() drops a leading
# empty item, so a background-only key still yields a valid group name.
def GroupFor(key: string): string
  var name = 'Phosphor'
  for part in split(key, '_')
    name ..= toupper(part[0]) .. part[1 : ]
  endfor
  return name
enddef

def DefineHighlight(gname: string, key: string)
  var style = key_styles[key]
  var cmd = 'hi ' .. gname
  if style.fg != ''
    var rgb = ColorRgb(style.fg)
    cmd ..= ' ctermfg=' .. CtermIndex(style.fg, rgb) .. ' guifg=' .. rgb
  endif
  if style.bg != ''
    var rgb = ColorRgb(style.bg)
    cmd ..= ' ctermbg=' .. CtermIndex(style.bg, rgb) .. ' guibg=' .. rgb
  endif
  if !style.attrs->empty()
    var attrs = join(sort(copy(style.attrs)), ',')
    cmd ..= ' cterm=' .. attrs .. ' gui=' .. attrs
  endif
  execute cmd
enddef

# Return the text property type name for a style key, defining the highlight
# group and property type on first use. Types are global: buffer-local types
# would be destroyed together with the wipable preview buffer, and defining a
# type twice is an error. The cache is keyed per terminal palette because a
# group defined under one t_Co keeps stale cterm colors after it changes;
# OptionSet does not fire for t_* options, so redefinition has to be lazy.
export def TypeFor(key: string): string
  var cachekey = key .. '@' .. str2nr(&t_Co)
  if type_cache->has_key(cachekey)
    return type_cache[cachekey]
  endif
  var tname = 'phosphor_' .. key
  var gname = GroupFor(key)
  DefineHighlight(gname, key)
  if prop_type_get(tname)->empty()
    prop_type_add(tname, {highlight: gname})
  endif
  type_cache[cachekey] = tname
  return tname
enddef
