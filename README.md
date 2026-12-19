# phosphor.vim

Markdown preview for Vim, rendered by [glow](https://github.com/charmbracelet/glow)
in a split window. ANSI colors from glow are drawn with text properties, so the
preview buffer contains plain text: it wraps, yanks and searches cleanly.

![Markdown preview with image rendering](doc/preview.png)

No Vim plugin dependencies. Neovim is not supported.

## Requirements

- Vim 9.0+ with `+textprop`
- `glow` on `PATH`

## Install

vim-plug:

```vim
Plug 'quink-black/phosphor.vim'
```

or any plugin manager / `pack/*/opt` + `packadd`.

## Usage

Run `:PhosphorToggle` in a markdown buffer. The preview opens to the right by
default and re-renders 300 ms after you stop typing; set `g:phosphor_split` to
`horizontal` to stack it below the source with the full window width instead.
Unsaved edits preview live; the file on disk is never touched. One preview per
source buffer, in whichever tab you opened it.

Commands: `:PhosphorToggle`, `:PhosphorOpen`, `:PhosphorClose`,
`:PhosphorImages`.

## Key bindings

The plugin ships no mappings — binding keys is the vimrc's job. For the
conventional behavior:

```vim
augroup phosphor_keys
  autocmd!
  autocmd FileType markdown nnoremap <buffer> <F5>
        \ <Cmd>call phosphor#Toggle()<CR>
  autocmd FileType markdown nnoremap <buffer> <F6>
        \ <Cmd>call phosphor#ToggleImages()<CR>
augroup END
```

Use `<Cmd>call`, not a bare call: the `<Cmd>` body runs as a plain command
line, where a bare `phosphor#Toggle()` is E492.

## Images

`:PhosphorImages` toggles image rendering (off by default — every image runs
one chafa process, which stalls the preview). It needs a glow build with image
support (the `--image-max-rows` / `--image-preview` flags, e.g. the
[glow fork](https://github.com/quink-black/glow) on branch `feat/image-preview`)
plus [chafa](https://hpjansson.org/chafa/) on `PATH`. Point `g:phosphor_glow`
at the fork binary. Without those flags the toggle says so instead of
pretending to switch; without chafa, images render as alt text.

## Tables

glow expands every table to the width it is given, so a table with little
content stretches across the whole preview. With `g:phosphor_table_max_width`
set, phosphor adds `--table-max-width`, and a table whose natural width fits
the preview keeps that width; a wider table still shrinks and wraps. Phosphor
passes the flag only when the configured glow lists it in `--help`; a glow
without it is reported once and renders with the full width.

## Options

| Option | Default | Meaning |
| --- | --- | --- |
| `g:phosphor_glow` | `glow` | glow binary |
| `g:phosphor_style` | `dark` | glow style (`-s`) |
| `g:phosphor_term` | `xterm-256color` | TERM given to glow |
| `g:phosphor_debounce_ms` | `300` | re-render debounce |
| `g:phosphor_width_slack` | `8` | columns subtracted from window width for `-w` |
| `g:phosphor_split` | `vertical` | preview split: `vertical` (beside) or `horizontal` (below, full width) |
| `g:phosphor_images` | `v:false` | initial image rendering state |
| `g:phosphor_image_max_rows` | `40` | max terminal rows per rendered image |
| `g:phosphor_table_max_width` | `v:false` | keep a table at its natural width when it fits (`--table-max-width`) |

## How it works

glow renders to stdout with `TERM` pinned and `CLICOLOR_FORCE=1`; the output
is extremely escape-dense (every padding space wrapped), so it is normalized
first. The remaining SGR sequences are parsed, stripped from the text, and
each styled run becomes a text property pointing at a lazily defined highlight
group. Escape bytes never enter the preview buffer, which is why `wrap` and
yank behave normally.

## Tests

```sh
cd phosphor.vim
vim -N -u NONE -i NONE --cmd "set rtp^=$PWD" -S t/smoke.vim \
    -c 'if empty(v:errors) | qa! | else | cquit | endif'
vim -N -u NONE -i NONE --cmd "set rtp^=$PWD" -S t/glow_e2e.vim \
    -c 'if empty(v:errors) | qa! | else | cquit | endif'
vim -N -u NONE -i NONE --cmd "set rtp^=$PWD" -S t/images.vim \
    -c 'if empty(v:errors) | qa! | else | cquit | endif'
vim -N -u NONE -i NONE --cmd "set rtp^=$PWD" -S t/table_width.vim \
    -c 'if empty(v:errors) | qa! | else | cquit | endif'
```

`t/images.vim` and `t/table_width.vim` stub glow and chafa and narrow `$PATH`
to the stubs, so they pass with or without a fork build installed.

## License

MIT for the plugin itself (see LICENSE). The ANSI escape handling reuses the
design of AnsiEsc.vim by Charles E. Campbell (VIM LICENSE, vim.org script
#302), rewritten from scratch in Vim9 script; the original copyright notice
and license text are preserved in LICENSE-AnsiEsc.
