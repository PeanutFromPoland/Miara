# Architektura docelowa aplikacji Miara

> Status: architektura docelowa, aktualizacja 29 listopada 2026 r. Repozytorium zawiera klienta Flutter i backend FastAPI; poniższe decyzje opisują oczekiwane zachowanie, nie deklarację ukończenia wszystkich funkcji. Właściciel wskazuje obecnie emulator Androida, FastAPI i PostgreSQL lokalnie na komputerze dewelopera oraz skalę maksymalnie 10 użytkowników (ADR-026). Wdrożenie pozostaje on-premise (ADR-009–010), a podstawowym źródłem przepisów jest AniaGotuje.pl (ADR-012). Zgodność implementacji i pomiary wymagają osobnych dowodów.

## Cel i granice systemu

Miara pomaga użytkownikowi znaleźć przepis, oszacować jego wartości odżywcze, zaplanować posiłek i zapisać rzeczywiste spożycie. Zakres MVP określają [wymagania funkcjonalne](wymagania_funkcjonalne_i_przypadki_uzycia.md) RF-M01–RF-M22, w tym usuwanie konta dodane podczas ustaleń. Plan i dziennik są niezależnymi zbiorami. Wartości odżywcze są szacunkami z jawnych danych źródłowych. Brak danych pozostaje brakiem, a nie zerem. System nie wydaje diagnoz ani gwarancji bezpieczeństwa przy alergii.

Prototyp w `docs/prototyp-ui/` służy jako odniesienie dla nawigacji i języka interfejsu, lecz nie jest specyfikacją działania usług. Funkcje RF-R01–RF-R05 należą do etapu po MVP.

## Widok kontenerów

```mermaid
flowchart LR
    U[Użytkownik] --> M[Aplikacja Flutter]
    O[Operator] --> C[Konfiguracja serwera]
    M -->|HTTPS, token sesji| API[Własny serwer API]
    M -->|aparat| CAM[System telefonu]
    API --> DB[(Własna baza danych)]
    API --> REC[Publiczne strony przepisów / wyszukiwanie]
    API --> NUT[Zewnętrzne API żywieniowe]
    C --> AI[Adapter modelu AI]
    API --> AI
    AI --> OPENAI[OpenAI API]
    AI --> LM[LM Studio]
    M --> GOOGLE[Google, opcjonalne logowanie]
    API --> GOOGLE
```

Operator wybiera **jednego** dostawcę modelu przy inicjalizacji serwera: OpenAI API albo LM Studio (RF-M21). Strzałki do obu dostawców pokazują alternatywy konfiguracji, nie równoczesne wywołanie ani automatyczny fallback. Dostawca modelu nie jest źródłem wartości odżywczych.

| Element | Odpowiedzialność | Poza odpowiedzialnością |
| --- | --- | --- |
| Aplikacja Flutter Android (`app/`) | Widoki, walidacja wejścia, aparat, potwierdzenie OCR, lokalna baza, trwała kolejka zmian, stany offline, synchronizacji i sesji | Przechowywanie kluczy do API żywieniowego lub modelu AI; autorytatywne wyliczenia |
| Własny serwer Python/FastAPI (lokalnie u dewelopera) | Uwierzytelnianie i autoryzacja, pełny CRUD, orkiestracja integracji, obliczenia, ranking i audyt pochodzenia danych | Wymyślanie brakujących ilości lub wartości |
| Własna baza PostgreSQL (lokalnie u dewelopera, on-premise) | Trwałe dane konta, profilu, planu i dziennika, wersje przepisu oraz metadane źródeł | Zastępowanie zewnętrznej bazy żywieniowej |
| Adapter źródeł przepisów | Wyszukiwanie, odczyt dozwolonych stron, normalizacja i deduplikacja | Bezwarunkowe kopiowanie pełnych stron |
| Adapter danych żywieniowych | Dopasowanie produktu i zapis jednostki, daty oraz źródła | Wnioskowanie o wartościach z samej nazwy potrawy |
| Adapter modelu AI | Ekstrakcja/normalizacja wymagająca modelu, propozycje zmian i uzasadnienia | Ostateczna decyzja o alergenach i rachunek makroskładników |

## Podział serwera na moduły

1. **Tożsamość i sesje** — rejestracja, logowanie hasłem lub Google, weryfikacja tokenu, wylogowanie i izolacja kont (RF-M01–M02).
2. **Profil** — CRUD celów, preferencji, wykluczeń i deklarowanych alergenów; walidacja zakresów (RF-M03).
3. **Odkrywanie przepisów** — kryteria niezależne od profilu, wyszukiwanie, deduplikacja, ekstrakcja i wersjonowanie źródła (RF-M04–M09).
4. **Dane żywieniowe i obliczenia** — dopasowanie produktu, przeliczenie ilości, sumy dla przepisu i porcji, kompletność oraz pochodzenie (RF-M10–M12).
5. **Dopasowanie i bezpieczeństwo wyniku** — ranking z wyjaśnieniem, wykryte wykluczenia i niepewność alergenów, obsługa braku wyników (RF-M13–M15).
6. **Plan i dziennik** — osobny CRUD i osobne sumy, zapis migawki wartości przy potwierdzeniu spożycia (RF-M16–M17, RF-M19).
7. **Etykieta produktu** — OCR jako szkic do poprawy i potwierdzenia przez użytkownika; nie tworzy wpisu automatycznie (RF-M18).
8. **Synchronizacja** — lokalny CRUD profilu, planu i dziennika, trwała kolejka i idempotentne wysyłanie, kontrola wersji, wybór użytkownika przy konflikcie oraz oznaczenie wieku danych i stanu synchronizacji (RF-M20).

Moduły mogą działać w jednym procesie serwera w MVP. Granice modułów i interfejsy adapterów powinny pozostać wyraźne, aby nie wiązać logiki domenowej z konkretnym dostawcą lub frameworkiem.

## Kluczowe przepływy

### Wyszukiwanie i oszacowanie

1. Aplikacja wysyła kryteria RF-M04; serwer waliduje je i tworzy żądanie wyszukiwania.
   Serwer od razu zwraca `202` i `search_id`. Zadanie trwa maksymalnie 5 minut. Klient obserwuje je krótkimi żądaniami; rozłączenie lub opuszczenie ekranu nie anuluje pracy. Stan i odnośniki do wyników są zachowane 30 dni od zakończenia.
2. Adapter pozyskuje strony z allowlisty, w pierwszej kolejności z podstawowego źródła `aniagotuje.pl` (ADR-012), zgodnie z warunkami i `robots.txt`; zapisuje URL, datę odczytu i minimalne metadane. Pełny tekst i zdjęcia nie są trwale kopiowane bez licencji/zgody lub potwierdzonej podstawy prawnej. Duplikaty są łączone po kanonicznym adresie i dozwolonych metadanych, bez ukrywania źródeł.
3. Agent wyodrębnia składniki, ilości, jednostki, porcje i ewentualnie proponuje zmianę. Każda propozycja zmian jest oddzielona od wersji źródłowej.
4. Adapter żywieniowy korzysta z bezpłatnego źródła wybranego z pierwszeństwem pokrycia polskich produktów markowych (ADR-021). Jednoznaczne dopasowania mogą być stosowane automatycznie. Wątpliwy wybór ma stan `requires_review` i wymaga potwierdzenia użytkownika przed użyciem; brak ilości albo danych ma stan `missing`.
5. Deterministyczny kalkulator oblicza sumy tylko z dopasowanych składników i jawnych przeliczników. Miary domowe wymagają zweryfikowanej podstawy dla konkretnego składnika. W MVP sumę użytych składników dzielimy na porcje albo rozdzielamy według znanej masy całego gotowego dania i masy spożytej, bez korekt strat obróbki i bez utożsamiania masy gotowego dania z sumą mas surowych składników (ADR-023). Wynik jest szacunkiem; niepełne dane zachowują oznaczenie częściowości zgodnie z ADR-020.
6. Przed podziałem na sekcje i rankingiem filtr profilu usuwa przepisy z rozpoznanym alergenem lub wykluczonym produktem. Ranking wyjaśnia dopasowanie do kryteriów; gdy nie ma potwierdzonych pełnych trafień kryteriów liczbowych, pokazuje oddzielną sekcję najbliższych propozycji z konkretnymi odstępstwami lub brakami danych. Sekcja ta nie obchodzi filtra wykluczeń i nie jest przedstawiana jako pełne dopasowanie. Niepewność alergenów nadal nie upoważnia do oznaczenia zgodności ani bezpieczeństwa (ADR-022).

### Plan i dziennik

Dodanie do planu zapisuje liczbę porcji, datę i wersję przepisu. Zmiana planu przelicza wyłącznie sumę planu. Potwierdzenie spożycia tworzy nowy wpis dziennika z faktyczną ilością i migawką wartości. Późniejsza edycja planu lub źródła przepisu nie zmienia historycznego wpisu dziennika. Edycja i usunięcie wpisu dziennika przeliczają wyłącznie sumę spożycia.

ADR-024 wymaga historii celów: bilans wcześniejszego dnia odnosi się do ówczesnego celu, a nowy cel obowiązuje od dnia zmiany w strefie konta, niezależnie od terminu synchronizacji. Nowe wykluczenie aktualizuje ocenę dzisiejszego i przyszłego planu, ale nie usuwa wpisów: pokazujemy ostrzeżenie oraz możliwość zamiany/usunięcia przez użytkownika. Historia spożycia i migawki pozostają zachowane. Niezgodność z profilem jest osobnym stanem od konfliktu wersji synchronizowanej operacji.

### OCR i tryb offline

Aparat lub wybrane zdjęcie z telefonu dostarczają obraz etykiety. OCR wykonuje się lokalnie i działa bez sieci już od pierwszego skanowania, bez wcześniejszego pobrania modułu (ADR-019). Wynik OCR jest szkicem; użytkownik sprawdza wartość, jednostkę odniesienia i spożytą ilość przed zapisem. Po zatwierdzeniu aplikacja zachowuje dane, usuwa swoją kopię obrazu i nie dołącza fotografii do synchronizacji; oryginał w galerii pozostaje nienaruszony. Wybór konkretnego silnika i jego testy pozostają do wykonania. Przy braku sieci aplikacja pokazuje dostępne dane i czas synchronizacji oraz umożliwia zmiany profilu, planu i dziennika, z zastrzeżeniem blokady po potwierdzonym odwołaniu sesji. Lokalny zapis i wpis do kolejki są atomowe; widok ma oznaczenie „Oczekuje na synchronizację”. Operacja serwerowa nie jest pozorowana jako zakończona.

Przy otwartej aplikacji — po uruchomieniu, powrocie na pierwszy plan lub odzyskaniu połączenia — klient odnawia dostęp do trwałej sesji i synchronizuje kolejkę zgodnie z zależnościami (ADR-018). Synchronizacja w tle nie jest wymagana. Nie ma automatycznego wylogowania po czasie; potwierdzone odwołanie sesji blokuje dostęp i synchronizację do ponownego logowania, z zachowaniem danych i niewysłanych zmian. Konflikt zachowuje lokalne zmiany i wymaga wyboru użytkownika; inne niezależne operacje są wykonywane dalej. Przy ręcznym wylogowaniu z niewysłanymi zmianami użytkownik wybiera synchronizację, powrót lub usunięcie zmian. Usunięcie całego konta wymaga połączenia i nie jest kolejkowane offline. Szczegóły cache, stanów widoków i ponowień określają [ustalenia API i stanów klienta](ustalenia-api-i-stany.md) oraz [kontrakt API](kontrakt-api.md).

## Reguły przekrojowe

- Każdy zasób konta jest sprawdzany po stronie serwera na podstawie sesji; identyfikator właściciela z żądania klienta nie rozstrzyga dostępu.
- Komunikacja sieciowa używa TLS. Sekrety dostawców pozostają na serwerze; klient przechowuje token w bezpiecznym magazynie platformy. Logi nie zawierają haseł, tokenów, zdjęć etykiet ani pełnych danych profilu.
- Operacje sieciowe mają timeout, limit prób i jawny stan błędu. Ponowienie zapisu wymaga idempotencji lub kontroli wersji.
- Pochodzenie wartości jest częścią modelu danych i odpowiedzi API: źródło, czas pozyskania, jednostka odniesienia, kompletność, wersja przeliczenia.
- Przed wdrożeniem należy ustalić mierzalne budżety czasu odpowiedzi, kosztu wywołań i zużycia baterii/danych; nie ma jeszcze pomiarów uzasadniających konkretne progi.
- Zmiany kontraktów i danych idą przez migracje oraz testy zgodności. Odpowiedzi AI i strony WWW traktuje się jako dane niezaufane.

## Otwarte decyzje architektoniczne

Python/FastAPI, PostgreSQL, Android i źródło podstawowe zostały wybrane. [Ustalenia API i stanów klienta](ustalenia-api-i-stany.md) rozstrzygają format danych, przebieg wyszukiwania, trwałość sesji, offline z zapisami, konflikty i stany UI. ADR-016–019 doprecyzowują konta Firebase, migrację, usuwanie, synchronizację na pierwszym planie i lokalne OCR z aparatu/galerii bez retencji obrazu po zatwierdzeniu. Otwarte pozostają m.in. szczegóły środowiska, produkcyjne użycie źródeł, baza żywieniowa, reguły kalkulatora, dobór i walidacja silnika OCR oraz pełna retencja/prywatność; wskazuje je [rejestr decyzji](decyzje-projektowe.md). Schematy, migracje i testy przyjętych reguł nadal wymagają implementacji.
