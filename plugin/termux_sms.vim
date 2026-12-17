" plugin/termux_sms.vim
" Zabezpieczenie przed podwójnym ładowaniem
if exists('g:loaded_termux_sms')
  finish
endif
let g:loaded_termux_sms = 1

" Limit pobieranych wiadomości
if !exists('g:termux_sms_limit')
  let g:termux_sms_limit = 500
endif

" Rejestracja komend głównych
command! -nargs=0 SMS call termux_sms#fetch_and_show()
command! -nargs=0 SMSReply call termux_sms#reply()
command! -nargs=0 SMSSend call termux_sms#send_new()

" Automatyczne bindowanie klawisza 'R' do odpisywania 
" TYLKO dla plików wygenerowanych przez ten plugin
augroup TermuxSMSBindings
    autocmd!
    autocmd BufRead,BufNewFile ~/.cache/termux_sms/*.md nnoremap <buffer> R :SMSReply<CR>
augroup END
