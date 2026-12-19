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
# 'vertical' (default) opens the preview beside the source; 'horizontal'
# stacks it below with the full window width, which wide tables need.
g:phosphor_split = get(g:, 'phosphor_split', 'vertical')
g:phosphor_images = get(g:, 'phosphor_images', false)
g:phosphor_image_max_rows = get(g:, 'phosphor_image_max_rows', 40)
g:phosphor_table_max_width = get(g:, 'phosphor_table_max_width', false)

command! -bar PhosphorToggle phosphor#Toggle()
command! -bar PhosphorOpen phosphor#Open()
command! -bar PhosphorClose phosphor#Close()
command! -bar PhosphorImages phosphor#ToggleImages()

# The plugin ships no key mappings; binding keys is the vimrc's job. The
# autocommands only cover behavior that needs no user decision.
augroup phosphor
  autocmd!
  autocmd TextChanged,TextChangedI *.md,*.markdown phosphor#Update()
augroup END
