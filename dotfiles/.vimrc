" Minimal, server-friendly vimrc: works on vim and vim-tiny, no plugins.
set nocompatible
syntax on
filetype plugin indent on
set number ruler showcmd laststatus=2
set expandtab shiftwidth=2 tabstop=2 softtabstop=2 autoindent
set incsearch hlsearch ignorecase smartcase
set backspace=indent,eol,start
set scrolloff=3
set encoding=utf-8
" Show trailing whitespace and tabs, which break YAML and Makefiles silently.
set list listchars=tab:>-,trail:~
" Never leave swap or backup files containing secrets in /etc.
set noswapfile nobackup nowritebackup
" Makefiles need real tabs.
autocmd FileType make setlocal noexpandtab
