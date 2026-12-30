DEAD AIR '87 — build testowy {VERSION} (Windows)
=====================================================

Dziękujemy za pomoc w testach. To wczesna wersja gry: co-op dla 1–4 osób.

1. URUCHOMIENIE
---------------
- Rozpakuj CAŁY zip do zwykłego folderu (np. na pulpicie). Nie uruchamiaj gry z wnętrza archiwum.
- Uruchom dead-air-87.exe.
- Windows może pokazać okno „System Windows ochronił ten komputer" (plik nie jest podpisany):
  kliknij „Więcej informacji", potem „Uruchom mimo to".
- Przy pierwszym START Zapora Windows zapyta o dostęp do sieci, także wtedy, gdy grasz sam. Kliknij „Zezwól"
  („Zezwalaj na dostęp"): bez tego koledzy nie dołączą do ciebie po adresie IP.
- Wymagania: Windows 10 albo 11 (64-bit), karta graficzna z obsługą Vulkan albo DirectX 12.
- Graj w słuchawkach — dźwięk jest częścią rozgrywki.
- PŁYNNOŚĆ: laptop podłącz do zasilacza. W Windows wybierz plan zasilania „Wysoka wydajność" (Panel sterowania →
  Sprzęt i dźwięk → Opcje zasilania; czasem trzeba rozwinąć „Pokaż plany dodatkowe"). Jeśli takiego planu nie ma:
  Ustawienia → System → Zasilanie → Tryb zasilania → „Najlepsza wydajność". Na planie domyślnym procesor zwalnia
  i gra potrafi się przycinać. W ustawieniach gry (OBRAZ) nie zmieniaj opcji „Pełna szybkość procesora";
  wyłącz ją tylko wtedy, gdy grasz na baterii.
- GRAFIKA: przy pierwszym uruchomieniu gra mierzy kartę graficzną i sama dobiera ustawienia; zdanie o tym jest na pierwszym
  ekranie. Uruchom ją wtedy na ekranie, na którym zagrasz, i zamknij inne programy, które używają karty. Jeśli grałeś już
  w starszą wersję, zostają Twoje ustawienia i zdania nie będzie. Gdy obraz się przycina, zmniejsz w ustawieniach (OBRAZ)
  „Jakość efektów" i napisz nam o tym.
- PIERWSZE WCZYTANIE trwa dłużej, zwykle do minuty: karta graficzna przygotowuje grę. Obraz może stanąć
  na kilka sekund, a Windows może napisać „Nie odpowiada" — poczekaj, nie zamykaj gry. Następnym razem
  mapa wczyta się w kilkanaście sekund. Tak samo jest po aktualizacji sterownika karty. Dlatego przed pierwszą
  wspólną grą wczytaj misję sam (KAMPANIA, potem START): kogoś, komu obraz stoi za długo, gra rozłącza z hostem.

2. GRA W SIECI
--------------
Wszyscy gracze muszą mieć TEN SAM build. Numer wersji jest w stopce menu głównego: {VERSION}

Host wybiera w menu głównym KAMPANIA. Pozostali wybierają DOŁĄCZ (ramka „Łączność drużyny" po prawej).
Są dwa sposoby połączenia:

A) Przez Steam (przez internet, bez ustawiania routera)
   - Każdy włącza Steama i loguje się, najlepiej przed uruchomieniem gry. Pusta kropka „○ STEAM" w ramce
     „Łączność drużyny" znaczy, że gra nie jest połączona ze Steamem. Włącz go i zaloguj się, a gra połączy się
     sama, zwykle w kilka sekund, i pokaże „● STEAM". Nie uruchamiaj gry jako administrator: Steam jej wtedy
     nie obsłuży.
   - Wszyscy gracze są znajomymi hosta na Steamie. Kto nie jest, dodaje się wcześniej (w Steamie: Znajomi →
     Dodaj znajomego). Z konta, na którym wydano mniej niż 5 dolarów, Steam nie pozwala wysłać takiego
     zaproszenia. Wtedy wysyła je host.
   - Host: w odprawie „Dostęp" ustawia na ZNAJOMI (STEAM) i klika START. W grze naciska F2 (zaproszenie
     znajomych). Jeśli okno Steama się nie otworzy, ID lobby jest już w schowku — wyślij je pozostałym.
   - Pozostali: przyjmują zaproszenie w Steamie (przychodzi od hosta na czacie znajomych) albo wybierają DOŁĄCZ,
     rozwijają ZAAWANSOWANE, wklejają ID lobby i klikają DOŁĄCZ (STEAM). Gra musi być już włączona: Steam sam
     jej nie uruchomi.
   - W trakcie własnej gry zaproszenie też można przyjąć: gra powie, co przepadnie, i zapyta, czy ją przerwać.
     Przy pierwszym uruchomieniu dokończ PRZYGOTOWANIE i wybierz kryptonim, a gra dołączy sama.
   - Dołączanie może potrwać do minuty. Jeśli się nie uda, powód będzie na ekranie DOŁĄCZ. Spróbujcie jeszcze
     raz, a potem ty i host zróbcie plik ze zgłoszeniem (punkt 4): jest w nim powód, który podał Steam.
   - W Steamie gra jest widoczna jako „Spacewar" (testowy identyfikator) — to normalne.

B) Po adresie IP (sieć lokalna albo wspólny VPN)
   - Host: w odprawie „Dostęp" zostaje na TYLKO JA / LAN, potem START.
   - Pozostali: DOŁĄCZ, w polu „Dołącz po IP (LAN)" adres IP hosta (np. 192.168.0.12) i przycisk DOŁĄCZ.
   - Gra używa portu 8910 (UDP). Przez internet bez Steama host musi przekierować ten port
     na routerze albo wszyscy muszą być w jednej sieci VPN.

Koledzy i wrogowie nagle stanęli w miejscu? Urwało się połączenie z hostem albo gra mu się zamknęła. Poczekaj do pół
minuty: gra sama wróci do ekranu DOŁĄCZ i napisze, co się stało. Potem możesz dołączyć jeszcze raz.

3. STEROWANIE
-------------
F1 w grze pokazuje listę klawiszy. Zmienisz je w ustawieniach, w zakładce STEROWANIE. Gra obsługuje też pada.

4. PO TEŚCIE — CO ODESŁAĆ
-------------------------
- Numer wersji: {VERSION}
- Plik ze zgłoszeniem — od KAŻDEGO gracza (najważniejszy jest plik hosta). Gra zrobi go sama:
  1. W menu głównym otwórz USTAWIENIA, a w trakcie gry naciśnij Esc.
  2. Na dole po lewej kliknij ZGŁOŚ PROBLEM i poczekaj kilka sekund.
  3. Otworzy się folder z zaznaczonym plikiem DeadAir87_report_….zip. Dołącz ten plik do wiadomości.
  Zrób go po każdej wspólnej grze: obejmuje tylko pięć ostatnich uruchomień i te, po których gra padła.
  Gra niczego sama nie wysyła. W pliku nie ma adresów IP, kont Steam ani nazwy użytkownika Windows.
  Są w nim nazwy podzespołów komputera, ustawienia gry i przebieg misji.
- Gra zawiesiła się albo sama się zamknęła? Uruchom ją jeszcze raz i zrób plik tak samo. Będzie w nim ślad
  po tej awarii.
- Zamyka się znowu? Napisz do nas i poproś o wersję debug (osobny zip z „debug" w nazwie). Rozpakuj ją do
  osobnego folderu i zagraj na niej tę samą misję. Ta wersja działa wolniej, ale gdy trafi na błąd, zapisuje,
  gdzie się zdarzył, i zwykle gra dalej, zamiast się zamknąć. Po grze zrób plik ze zgłoszeniem tak samo,
  a potem wróć do zwykłej wersji. Zapisy i ustawienia są wspólne dla obu wersji, więc nic nie stracisz. Możesz
  też grać z osobami, które mają zwykłą wersję o tym samym numerze. Wersję debug poznasz po napisie „debug"
  pod numerem wersji na dole menu głównego.
- Gra w ogóle się nie uruchamia? Wyślij foldery „sessions" i „logs" z miejsca
  %APPDATA%\DeadAir87\
  (wklej tę ścieżkę w pasek adresu Eksploratora). W tych plikach może być nazwa użytkownika Windows.
- Plan albo tryb zasilania Windows, na którym grałeś, i czy laptop był podłączony do zasilacza.
- Czy przy zamykaniu gry pulpit Windows mignął, zrobił się czarny albo zniknął na chwilę pasek zadań?
- Opis błędu: co robiłeś, co się stało, ilu było graczy i kto był hostem.
  Zrzut ekranu albo nagranie bardzo pomagają.
- Kilka zdań o postępie (każdy gracz):
  1. Na co wydałeś złom i czy wiedziałeś, na co zbierasz?
  2. Czy zauważyłeś perki i szafki osobiste? Czy założyłeś perk po awansie?
  3. Czy wiesz, do czego służą próbki?
  4. Czy chciałeś zacząć od innej misji niż ta, którą dała gra?
  5. Czy powtórka misji była nudna, a jeśli tak — która i za którym razem?
  6. Czy brakowało ci światła? Czy znalazłeś baterie 4,5 V albo ładowarkę (B1) i czy wiedziałeś, skąd je brać?
  7. Czy rozbijałeś coś celowo (skrzynie, lampy, okna, deski, kratki, zamurowania, stemple w tunelach)?
     Czy było to przyjemne i czy hałas był wart tego, co zyskałeś?
  8. Czy zabiłeś deskami jakieś przejście albo zawaliłeś tunel za sobą? Jeśli nie — czy wiedziałeś, że się da?
  9. Czy kopałeś w strefach wydobycia (znak z kilofem przy ścianie)? Co znalazłeś i czy było warte
     hałasu, obudzonych stworów i ryzyka zawału? Czy zauważyłeś szczeliny, dzwonienie metalu albo ślady na skanerze?
 10. Czy znalazłeś taśmę albo geodę? Czy wiedziałeś, gdzie odsłuchać taśmę (ARCHIWUM w menu pauzy)
     i gdzie rozbić geodę (PRACOWNIA w kryjówce)? Czy rzadki łup (jaśniejsza poświata, iskra) rzucał się w oczy?
