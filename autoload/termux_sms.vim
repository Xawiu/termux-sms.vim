" autoload/termux_sms.vim

let s:sms_dir = expand('~/.cache/termux_sms')

" Funkcja pomocnicza czyszcząca numer (spacje, nawiasy, polskie kierunkowe)
function! s:normalize_number(num)
    " 1. Usuwamy spacje, myślniki i nawiasy
    let l:clean = substitute(a:num, '[ -()]', '', 'g')
    " 2. Usuwamy polski prefiks (+48 lub 0048) z SAMEGO POCZĄTKU ciągu
    let l:clean = substitute(l:clean, '^\(+48\|0048\)', '', '')
    return l:clean
endfunction

" Główna funkcja pobierająca, mapująca i wyświetlająca SMS-y
function! termux_sms#fetch_and_show() abort
    if !isdirectory(s:sms_dir)
        call mkdir(s:sms_dir, 'p')
    else
        " Szybkie czyszczenie starych plików
        call system('rm -f ' . s:sms_dir . '/*.md')
    endif

    " 1. Pobieranie listy kontaktów do mapowania numerów na nazwy
    echohl Directory | echo "Budowanie mapy kontaktów z Termux API..." | echohl None
    let l:contacts_json = system('termux-contact-list')
    let l:contact_map = {}
    
    if v:shell_error == 0 && !empty(l:contacts_json)
        try
            let l:contacts_list = json_decode(l:contacts_json)
            for l:contact in l:contacts_list
                let l:name = get(l:contact, 'name', '')
                let l:phone_number = get(l:contact, 'number', '')
                
                if !empty(l:name) && !empty(l:phone_number)
                    let l:clean_phone = s:normalize_number(l:phone_number)
                    let l:contact_map[l:clean_phone] = l:name
                endif
            endfor
        catch
            echohl WarningMsg | echo "Nie udało się sparsować kontaktów (mapowanie pominięte)." | echohl None
        endtry
    endif

    " 2. Pobieranie wiadomości SMS
    echohl Directory | echo "Pobieranie wiadomości przez Termux API..." | echohl None
    let l:cmd = 'termux-sms-list -l ' . g:termux_sms_limit
    let l:raw_json = system(l:cmd)
    
    if v:shell_error != 0 || empty(l:raw_json)
        echohl ErrorMsg | echo "Błąd pobierania SMS." | echohl None
        return
    endif
    
    try
        let l:sms_list = json_decode(l:raw_json)
    catch
        echohl ErrorMsg | echo "Błąd: Zwrócone dane nie są poprawnym JSON-em." | echohl None
        return
    endtry
    
    let l:conversations = {}
    let l:last_active = {} 
    let l:name_to_number = {} " Słownik przechowujący numer docelowy do wysyłki
    
    " PĘTLA 1: Ustalamy nazwy, daty ostatnich wiadomości i czyste numery nadawców
    for l:msg in l:sms_list
        let l:raw_number = get(l:msg, 'number', 'Nieznany')
        let l:date = get(l:msg, 'received', '')
        
        let l:clean_num = s:normalize_number(l:raw_number)
        let l:display_name = get(l:contact_map, l:clean_num, l:raw_number)
        
        if !has_key(l:last_active, l:display_name)
            let l:last_active[l:display_name] = l:date
            let l:conversations[l:display_name] = []
            let l:name_to_number[l:display_name] = l:raw_number 
        elseif l:date > l:last_active[l:display_name]
            " ROZWIĄZANIE: Porównujemy daty jako stringi.
            " Jeśli obecna data jest młodsza (większa), nadpisujemy starą.
            let l:last_active[l:display_name] = l:date
        endif
    endfor

    let l:sms_list_reversed = reverse(copy(l:sms_list))
    
    " PĘTLA 2: Wypełniamy treść plików
    for l:msg in l:sms_list_reversed
        let l:raw_number = get(l:msg, 'number', 'Nieznany')
        let l:date = get(l:msg, 'received', '')
        let l:type = get(l:msg, 'type', '')
        let l:body = get(l:msg, 'body', '')
        
        let l:clean_num = s:normalize_number(l:raw_number)
        let l:display_name = get(l:contact_map, l:clean_num, l:raw_number)
        
        " Wykorzystanie formatowania Markdown: [Nazwa](tel:Numer)
        if l:display_name !=# l:raw_number
            let l:sender_info = '[' . l:display_name . '](tel:' . l:raw_number . ')'
        else
            let l:sender_info = '[' . l:raw_number . '](tel:' . l:raw_number . ')'
        endif
        
        let l:icon = l:type ==# 'sent' ? '➡️ [Ty]' : '⬅️ ' . l:sender_info
        
        call add(l:conversations[l:display_name], '**' . l:date . '** ' . l:icon)
        
        " Czyszczenie carriage return (\r) i dzielenie wielolinijkowych SMS-ów
        " Zapobiega to oznaczaniu plików jako binarne przez fern-preview
        let l:clean_body = substitute(l:body, '\r', '', 'g')
        let l:body_lines = split(l:clean_body, '\n', 1)
        call extend(l:conversations[l:display_name], l:body_lines)
        
        call add(l:conversations[l:display_name], '---')
        call add(l:conversations[l:display_name], '')
    endfor

    " Sortowanie plików na podstawie daty najnowszej wiadomości w wątku
    let l:sortable_contacts = []
    for [l:name, l:date] in items(l:last_active)
        call add(l:sortable_contacts, [l:date, l:name])
    endfor
    
    call sort(l:sortable_contacts)
    call reverse(l:sortable_contacts)
    
    " Zapis na dysk
    let l:idx = 1
    for l:item in l:sortable_contacts
        let l:name = l:item[1]
        let l:lines = l:conversations[l:name]
        
        " Wpychamy ukryty komentarz HTML na sam początek pliku, aby skrypt SMSReply wiedział gdzie wysłać
        let l:number_to_send = get(l:name_to_number, l:name, '')
        call insert(l:lines, '<!-- tel:' . l:number_to_send . ' -->')
        
        " Bezpieczna nazwa pliku (zostawiamy polskie znaki diakrytyczne)
        let l:safe_name = substitute(l:name, '[^a-zA-Z0-9+ąćęłńóśźżĄĆĘŁŃÓŚŹŻ]', '_', 'g')
        let l:safe_name = substitute(l:safe_name, '_\+', '_', 'g')
        let l:prefix = printf('%03d_', l:idx)
        let l:filepath = s:sms_dir . '/' . l:prefix . l:safe_name . '.md'
        
        call writefile(l:lines, l:filepath)
        let l:idx += 1
    endfor
    
    redraw!
    echo "Gotowe! Załadowano " . len(l:conversations) . " konwersacji."
    
    " 1. Uruchamiamy/aktywujemy panel boczny Fern (BEZ flagi -toggle)
    execute 'Fern ' . s:sms_dir . ' -drawer -width=35'
    
    " 2. Jeśli okno było już otwarte, musimy wymusić przeładowanie drzewa,
    "    aby Fern zobaczył nowe pliki i zaktualizowaną chronologię.
    if &filetype ==# 'fern'
        silent! execute "normal \<Plug>(fern-action-reload)"
    endif
endfunction
" ==============================================================================
" SILNIK WYSYŁANIA SMS (Edytor buforowy)
" ==============================================================================

" Otwiera poziomy split (okno) jako edytor wiadomości
function! termux_sms#open_composer(number) abort
    " Otwieramy okno na dole ekranu o wysokości 10 linii
    botright split
    resize 10
    
    let l:safe_num = substitute(a:number, '[^a-zA-Z0-9+]', '_', 'g')
    let l:bufname = 'SMS_do_' . l:safe_num
    
    " Czyścimy okno, tworzymy wirtualny plik
    execute 'enew'
    execute 'file ' . l:bufname
    
    " Ustawiamy właściwości "magicznego" bufora
    setlocal buftype=acwrite
    setlocal noswapfile
    setlocal bufhidden=wipe
    setlocal filetype=markdown
    
    " Zapisujemy numer jako zmienną lokalną powiązaną z tym oknem
    let b:sms_target_number = a:number
    
    " Przechwytujemy zdarzenie zapisu (:w) -> zamiast na dysk, wysyłamy SMS
    autocmd BufWriteCmd <buffer> call termux_sms#execute_send()
    
    " Dodatkowe skróty dla wygody (CTRL+s zapisuje/wysyła z trybu Normal i Insert)
    nnoremap <buffer> <C-s> :w<CR>
    inoremap <buffer> <C-s> <Esc>:w<CR>
    
    echohl Title | echo "Edytor SMS. Wpisz treść. Użyj :w (lub Ctrl+s), aby wysłać. Użyj :q! aby anulować." | echohl None
    
    " Wchodzimy od razu w tryb pisania
    startinsert
endfunction

" Funkcja wywoływana automatycznie przy próbie zapisu (:w)
function! termux_sms#execute_send() abort
    if !exists('b:sms_target_number')
        echohl ErrorMsg | echo "Błąd: Brak numeru docelowego w buforze." | echohl None
        return
    endif
    
    let l:number = b:sms_target_number
    " Pobieramy wszystkie linie tekstu z bufora i łączymy je ze znakami nowej linii
    let l:lines = getline(1, '$')
    let l:text = trim(join(l:lines, "\n"))
    
    if empty(l:text)
        echohl WarningMsg | echo "Wiadomość jest pusta, wysyłanie anulowane." | echohl None
        return
    endif
    
    echohl Directory | echo "Wysyłanie SMS..." | echohl None
    
    " shellescape radzi sobie natywnie z wieloliniowymi stringami w bashu
    let l:cmd = 'termux-sms-send -n ' . shellescape(l:number) . ' ' . shellescape(l:text)
    call system(l:cmd)
    
    if v:shell_error == 0
        " Ściągamy z bufora flagę "zmodyfikowany", aby :bdelete nie rzucało ostrzeżeń
        setlocal nomodified
        bdelete!
        
        echohl MoreMsg | echo "SMS wysłany pomyślnie!" | echohl None
        call termux_sms#fetch_and_show()
    else
        echohl ErrorMsg | echo "Błąd: Nie udało się wysłać SMS." | echohl None
    endif
endfunction

" Komenda Reply (odpalana klawiszem R w historii SMS)
function! termux_sms#reply() abort
    let l:first_line = getline(1)
    let l:match = matchlist(l:first_line, '^<!-- tel:\(.*\) -->$')
    
    if empty(l:match)
        echohl ErrorMsg | echo "Błąd: To nie jest plik konwersacji SMS (brak tagu w 1. linii)." | echohl None
        return
    endif
    
    " Odpalamy edytor z wydobytym numerem
    call termux_sms#open_composer(l:match[1])
endfunction

" Komenda SMSSend [numer]
function! termux_sms#send_new(number_arg) abort
    let l:number = trim(a:number_arg)
    
    if empty(l:number)
        call inputsave()
        echohl Question
        let l:number = input('Podaj numer telefonu (lub zostaw puste by anulować): ')
        echohl None
        call inputrestore()
    endif
    
    if empty(trim(l:number))
        redraw!
        echo "Anulowano."
        return
    endif
    
    " Odpalamy edytor na konkretny numer
    call termux_sms#open_composer(l:number)
endfunction
