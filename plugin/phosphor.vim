vim9script noclear

# phosphor.vim - markdown preview rendered by glow, colored with text props.
# Requires Vim 9.0+ with +textprop.

if !has('textprop') || exists('g:loaded_phosphor')
  finish
endif
g:loaded_phosphor = 1

g:phosphor_glow = get(g:, 'phosphor_glow', 'glow')
g:phosphor_style = get(g:, 'phosphor_style', 'dark')
g:phosphor_term = get(g:, 'phosphor_term', 'xterm-256color')
g:phosphor_debounce_ms = get(g:, 'phosphor_debounce_ms', 300)
g:phosphor_width_slack = get(g:, 'phosphor_width_slack', 8)
g:phosphor_mappings = get(g:, 'phosphor_mappings', true)
g:phosphor_images = get(g:, 'phosphor_images', false)
g:phosphor_image_max_rows = get(g:, 'phosphor_image_max_rows', 40)

command! -bar PhosphorToggle phosphor#Toggle()
command! -bar PhosphorOpen phosphor#Open()
command! -bar PhosphorClose phosphor#Close()
command! -bar PhosphorImages phosphor#ToggleImages()

augroup phosphor
  autocmd!
  autocmd TextChanged,TextChangedI *.md,*.markdown phosphor#Update()
  if g:phosphor_mappings
    # <ScriptCmd>, not <Cmd>: the <Cmd> body runs as a plain command line
    # where a bare phosphor#Toggle() is E492, while <ScriptCmd> executes in
    # this Vim9 script's context.
    autocmd FileType markdown nnoremap <buffer> <F5> <ScriptCmd>phosphor#Toggle()<CR>
    autocmd FileType markdown nnoremap <buffer> <F6> <ScriptCmd>phosphor#ToggleImages()<CR>
  endif
augroup END
