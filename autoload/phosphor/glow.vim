vim9script

# Command construction and invocation of the external glow renderer.

# PATH does not change during a session; probe for the glow binary once.
var glow_checked = false
var glow_found = false

export def Available(): bool
  if !glow_checked
    glow_found = executable(get(g:, 'phosphor_glow', 'glow')) == 1
    glow_checked = true
  endif
  return glow_found
enddef

# Structured so image flags can be appended here later without touching the
# command line assembly.
export def Args(width: number): list<string>
  return ['-s', get(g:, 'phosphor_style', 'dark'), '-w', string(width), '-']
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
