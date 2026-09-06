vim9script

# Command construction and invocation of the external glow renderer.

# PATH does not change during a session; probe for the glow binary once.
var glow_checked = false
var glow_found = false

# Image support state. 'art': the glow fork's image flags and chafa are both
# present. 'off': the flags exist but chafa does not, so --image-preview=false
# stops token injection and images render as alt text. 'none': this glow has
# no image flags at all and must not see any. Rendering is opt-in via
# ToggleImages(): every rendered image runs one chafa process, which stalls
# the preview on image-heavy documents.
var image_modes: dict<string> = {}
var images_on = get(g:, 'phosphor_images', false)

export def Available(): bool
  if !glow_checked
    glow_found = executable(get(g:, 'phosphor_glow', 'glow')) == 1
    glow_checked = true
  endif
  return glow_found
enddef

def Probe(bin: string): string
  var help = system(shellescape(bin) .. ' --help 2>&1')
  if help !~# 'image-max-rows'
    return 'none'
  elseif executable('chafa')
    return 'art'
  elseif help =~# 'image-preview'
    return 'off'
  endif
  return 'none'
enddef

# Image capability of the configured glow binary. Keyed by the binary path so
# pointing g:phosphor_glow at a different build re-probes.
export def ImageMode(): string
  var bin = get(g:, 'phosphor_glow', 'glow')
  if !image_modes->has_key(bin)
    image_modes[bin] = Probe(bin)
  endif
  return image_modes[bin]
enddef

export def ToggleImages(): bool
  images_on = !images_on
  return images_on
enddef

export def ImagesOn(): bool
  return images_on
enddef

def ImageFlagArgs(): list<string>
  var mode = ImageMode()
  if mode ==# 'none'
    return []
  endif
  if !images_on || mode ==# 'off'
    # 'off' has no chafa, so enabling preview would only add a failing chafa
    # run per image; the flag also stops token injection when preview is off.
    return ['--image-preview=false']
  endif
  # Explicit rather than left to the fork's default: GLOW_IMAGE_PREVIEW and
  # glow's config file both outrank that default. Cap the art height too: a
  # tall image would push the rest of the document out of the preview window.
  return ['--image-preview', '--image-max-rows',
      \ string(get(g:, 'phosphor_image_max_rows', 40))]
enddef

export def Args(width: number): list<string>
  var args = ['-s', get(g:, 'phosphor_style', 'dark'), '-w', string(width)]
  args->extend(ImageFlagArgs())
  args->add('-')
  return args
enddef

# Run glow on the source lines, fed through stdin so unsaved edits preview
# and the file on disk is never touched. The document arrives on stdin, so
# glow has no file to resolve relative image paths against and falls back to
# the working directory; run it next to the file. TERM is pinned to
# xterm-256color and CLICOLOR_FORCE keeps glow emitting colors when its
# stdout is a pipe, as with systemlist().
# Returns [] and echoes an error when glow fails.
# The command line is POSIX shell (the cd && env-prefix form); Windows is not
# a target. Every argument goes through shellescape(), so user-set options
# cannot break out of the command line.
export def Render(src: list<string>, width: number, dir: string): list<string>
  var cmd = 'cd ' .. shellescape(dir) .. ' && '
      .. 'TERM=' .. shellescape(get(g:, 'phosphor_term', 'xterm-256color'))
      .. ' CLICOLOR_FORCE=1 '
      .. shellescape(get(g:, 'phosphor_glow', 'glow'))
      .. ' ' .. Args(width)->mapnew((_, a) => shellescape(a))->join(' ')
  var out = systemlist(cmd, src)
  if v:shell_error != 0
    echo 'phosphor: glow exited with status ' .. v:shell_error
    return []
  endif
  return out
enddef
