# Backlog wykonawczy MVP Miary

Aktualizacja **30 listopada 2026**. Źródłem zakresu są [wymagania RF-M01–RF-M22](wymagania_funkcjonalne_i_przypadki_uzycia.md), [ustalenia API i stanów klienta](ustalenia-api-i-stany.md) oraz przyjęte ADR-016–026 w [rejestrze decyzji](decyzje-projektowe.md). Rozmowa interaktywna została wstrzymana na polecenie właściciela.

Zachowano identyfikatory **T-01–T-26**, aktualizując ich pozostały zakres, i dodano **T-27–T-34**. Poniższy dokument zastępuje wcześniejszą wersję backlogu; to jedna kolejka prac, bez drugiego zestawu tych samych zadań.

## Stan wyjściowy i zasady pracy

- Istnieją klient Flutter, backend FastAPI, migracja startowa, kontenery/CI oraz testy nawigacji, transportu, kontraktu, readiness i części API. Ich obecność nie oznacza odbioru nowych ustaleń.
- Dziś, Profil, Plan i Dziennik używają danych konta z lokalnego API oraz SQLite. Dostęp z Firebase, pełna zgodność kontraktu i odbiór na Androidzie są nadal w toku.
- Środowisko właściciela: emulator Androida, lokalne FastAPI i PostgreSQL, skala do 10 użytkowników. Nie wskazano telefonu do pomiarów sprzętowych.
- Wszystkie zadania mają właściciela **do przypisania** i termin **nieustalony**. Odbiór zamykanych zadań jest zapisywany w kartach wraz z dowodami.
- **P0:** blokuje przepływ, integralność danych lub odbiór MVP. **P1:** również wymagane do odbioru, lecz może być realizowane później lub równolegle.
- Zależności są warunkami odbioru. Prace na atrapach mogą rozpocząć się wcześniej, jeśli granica i kontrakt są ustalone. Testy powstają wraz z funkcją; T-24 zbiera dowody i domyka pokrycie.
- Po wykonaniu wpisz wynik, test/PR/commit i ograniczenia. Samo zaznaczenie checkboxa lub istnienie pliku nie jest dowodem działania.

## Otwarte sprawy po przerwaniu rozmowy

30 listopada 2026 właściciel potwierdził lokalny dostęp do API i wybrał krótką kolejkę. Termin demonstracji pozostaje otwarty.

| Sprawa | Stan | Wpływ |
| --- | --- | --- |
| Termin MVP/demonstracji | Nieustalony | T-26; brak dat i obietnicy harmonogramu |
| Dostęp do backendu | Lokalny: pętla zwrotna komputera i emulator Androida | T-26. Compose publikuje API na `127.0.0.1`, emulator używa `10.0.2.2`. |
| Zajęty model | Krótka kolejka z widocznym oczekiwaniem | T-34 przewiduje jedno aktywne zadanie i maksymalnie trzy oczekujące. T-25 mierzy obciążenie. |

Nie wstrzymuje to pracy nad kontraktem, stanem globalnym, Firebase, danymi i podstawowymi przepływami lokalnymi.

## Kolejność realizacji

| Etap | Rezultat | Zadania w kolejności zależności |
| --- | --- | --- |
| A. Fundamenty, decyzje techniczne i kontrakt | Sprawdzalne środowisko, wybrane dopuszczalne źródła i jeden model/kontrakt przed podłączaniem kolejnych funkcji. | T-01, T-02, T-03, T-04, T-05, T-06 |
| B. Globalny stan, tożsamość i trwałość | Modele i repozytoria Fluttera, Firebase, zachowanie istniejących kont oraz podstawy lokalnej bazy i synchronizacji. | T-08, T-09, T-27, T-10, T-11, T-23, T-29, T-32, T-28 |
| C. Przepisy i obliczenia | Źródła i produkty, jawny rachunek, wykluczenia, rzeczywiste wyszukiwanie i detal. | T-07, T-12, T-13, T-14, T-15, T-16, T-17, T-18 |
| D. Plan, dziennik i synchronizacja | Pełny przepływ rzeczywistych danych oraz odzyskiwanie po błędach i konfliktach. | T-19, T-20, T-21, T-30 |
| E. Aparat, szkic OCR i usuwanie konta | Pierwszy odczyt offline, poprawki, trwały szkic i kompletny proces usuwania konta. | T-22, T-31, T-33 |
| F. Dowody odbioru, obciążenie i wydanie | Regresja, pomiar do 10 użytkowników, artefakt i demonstracja po uzgodnieniu jej warunków. | T-24, T-34, T-25, T-26 |

**Start:** T-01, T-02 i T-03 można rozpocząć niezależnie. Następnie T-04/T-05 odblokowują modele, API i globalny stan T-27; T-06 weryfikuje istniejące środowisko dostarczenia.

## Indeks zadań

| ID | Zadanie | Priorytet | Status | Zależności |
| --- | --- | --- | --- | --- |
| T-01 | Zweryfikować lokalne środowisko i wersje narzędzi | P0 | ukończone | brak |
| T-02 | Zweryfikować użycie źródła przepisów AniaGotuje | P0 | ukończone | brak |
| T-03 | Wybrać bezpłatne źródło danych żywieniowych | P0 | ukończone | brak |
| T-04 | Doprecyzować techniczne reguły tożsamości, synchronizacji i usuwania | P0 | ukończone | T-01 |
| T-05 | Ujednolicić modele, OpenAPI, schemat bazy i klienta | P0 | w toku | T-01, T-04 |
| T-06 | Zweryfikować i rozszerzyć istniejące kontenery oraz CI | P0 | w toku | T-01 |
| T-08 | Zintegrować Firebase Authentication z backendem | P0 | w toku | T-04, T-05 |
| T-09 | Dokończyć profil i historię dziennych celów | P0 | ukończone | T-08 |
| T-27 | Wprowadzić modele domenowe, repozytoria i globalny stan Fluttera | P0 | do weryfikacji | T-05 |
| T-10 | Dokończyć powłokę ekranów i stany interfejsu | P1 | do weryfikacji | T-27 |
| T-11 | Podłączyć logowanie, trwałą sesję i profil we Flutterze | P0 | w toku | T-08, T-10, T-27 |
| T-23 | Dodać lokalną bazę danych i trwałą kolejkę operacji | P0 | do weryfikacji | T-05, T-27 |
| T-29 | Dodać serwerowy protokół synchronizacji i potwierdzenia operacji | P0 | ukończone | T-05, T-08 |
| T-32 | Wdrożyć i sprawdzić backup oraz odtworzenie z usunięciami | P0 | do wykonania | T-04, T-05 |
| T-28 | Przeprowadzić zachowawczą migrację istniejących kont do Firebase | P0 | do wykonania | T-08, T-32 |
| T-07 | Sprawdzić adaptery AI, fallback i trwałość zadań | P0 | ukończone | T-06 |
| T-12 | Zaimplementować adapter wybranego API żywieniowego | P0 | do wykonania | T-03, T-05 |
| T-13 | Rozbudować kalkulator i zweryfikowane przeliczniki | P0 | do wykonania | T-05 |
| T-14 | Dokończyć odkrywanie dozwolonych przepisów | P0 | do wykonania | T-02, T-05 |
| T-15 | Dokończyć ekstrakcję i wersjonowanie przepisu | P0 | do wykonania | T-07, T-14 |
| T-16 | Wdrożyć wykluczenia, ranking i najbliższe propozycje | P0 | do wykonania | T-09, T-12, T-13, T-15 |
| T-17 | Uzgodnić API zadań wyszukiwania i cykl życia wyników | P0 | do wykonania | T-05, T-07, T-16 |
| T-18 | Dokończyć Odkrywaj i szczegóły rzeczywistego przepisu | P0 | do wykonania | T-10, T-17 |
| T-19 | Dokończyć backend planu i ponowną ocenę wykluczeń | P0 | do wykonania | T-05, T-08, T-13 |
| T-20 | Dokończyć backend dziennika i niezależne migawki spożycia | P0 | do wykonania | T-19 |
| T-21 | Podłączyć Dziś, Plan, Dziennik i Profil do rzeczywistych danych | P0 | w toku | T-09, T-18, T-19, T-20 |
| T-30 | Zaimplementować synchronizację klienta i rozwiązywanie konfliktów | P0 | do weryfikacji | T-11, T-23, T-29 |
| T-22 | Zintegrować lokalne OCR z aparatem i galerią | P0 | w toku | T-10, T-13, T-20 |
| T-31 | Dodać usuwanie całego konta w aplikacji i backendzie | P0 | do wykonania | T-30, T-32 |
| T-33 | Zapisać szkic OCR i zakończyć przepływ etykieta→dziennik offline | P0 | w toku | T-22, T-23, T-30 |
| T-24 | Domknąć testy, śladowanie wymagań i regresję MVP | P0 | do wykonania | T-21, T-28, T-30, T-31, T-32, T-33 |
| T-34 | Ustalić i wdrożyć zachowanie przy zajętym modelu | P1 | ukończone | T-07 |
| T-25 | Zmierzyć zasoby i obciążenie do 10 użytkowników | P1 | do wykonania | T-21, T-30, T-33, T-34 |
| T-26 | Przygotować lokalne wydanie i demonstrację | P0 | w toku | T-06, T-24, T-25 |

## Etap A — Fundamenty, decyzje techniczne i kontrakt

### T-01 — Zweryfikować lokalne środowisko i wersje narzędzi (P0)

- **Status:** ukończone.
- **Powiązanie:** ADR-009–010/026; NFR-11.
- **Zależności:** brak.
- **Zakres i produkt:** Spisać wersje Pythona, PostgreSQL, Fluttera i konfigurację AVD. Ujednolicić uruchamianie emulatora z lokalnym API oraz środowisko testów; wyjaśnić dotychczasowe problemy dostępu do cache SDK i zgodności pakietów walidatora OpenAPI.
- **Kryteria odbioru:**
  - Nowa konfiguracja uruchamia istniejący klient i API według jednej instrukcji, bez odtwarzania lub czyszczenia danych użytkowników.
  - Analiza Fluttera i testy kontraktu mają powtarzalne polecenia oraz zapis wyniku albo konkretny defekt środowiska.
- **Testy i dowód:** Wyniki uruchomienia w zapisanym AVD, testów kontraktu i analizy; wersje i instrukcja bez sekretów.
- [x] Odbiór 30 listopada 2026. Na AVD Pixel 6 z Androidem 35 uruchomiono podpisany APK 1.0.0+2, zalogowano się do lokalnego API i odtworzono profil po restarcie bez sieci. Flutter 3.47.8, Python w kontenerze 3.13.18 i PostgreSQL 17.12. Analiza Fluttera i 10 testów OpenAPI przeszły. Testy kontraktu uruchomiono w Pythonie 3.14 zgodnym z lokalnym modułem `rpds`. [Instrukcja lokalna](../app/README.md#uruchomienie-na-emulatorze-androida)

### T-02 — Zweryfikować użycie źródła przepisów AniaGotuje (P0)

- **Status:** ukończone.
- **Powiązanie:** RF-M05/09; ADR-012/103.
- **Zależności:** brak.
- **Zakres i produkt:** Dla już wybranego źródła sprawdzić aktualne warunki, robots.txt, limity i dopuszczalny zakres przetwarzania/retencji. Przygotować reprezentatywne próbki i zasady wyłączenia pobierania, gdy wymagane warunki nie są spełnione.
- **Kryteria odbioru:**
  - Wynik zawiera datę, dowody, dozwolone pola i ograniczenia; wybór domeny nie jest traktowany jako potwierdzenie praw do pełnego tekstu lub zdjęć.
  - Adapter ma jednoznaczną konfigurację aktywacji; niepotwierdzone przetwarzanie pozostaje wyłączone.
- **Testy i dowód:** Przegląd źródła i fixture pełnego/niepełnego przepisu; decyzja ADR-103.
- [x] Odbiór 30 listopada 2026. Przegląd i testy [warunków oraz trybu metadanych](integracje-zewnetrzne.md#publiczne-przepisy). Dalsze automatyczne użycie wymaga potwierdzenia podstawy.

### T-03 — Wybrać bezpłatne źródło danych żywieniowych (P0)

- **Status:** ukończone.
- **Powiązanie:** RF-M10; ADR-104/021–022.
- **Zależności:** brak.
- **Zakres i produkt:** Porównać bezpłatne źródła na próbie polskich produktów markowych i podstawowych składników. Zweryfikować limity, licencję/cache, identyfikatory, jednostki i kompletność kcal/makro. Nie uznawać żadnego dostawcy za wybranego przed tą próbą.
- **Kryteria odbioru:**
  - Wybrane rozwiązanie mieści się w budżecie 0 zł miesięcznie i ma udokumentowane zasady użycia.
  - Próba zawiera dokładne trafienie, brak marki, wariant produktu i braki danych; brak dokładnego produktu prowadzi do etykiety/OCR lub ręcznego wpisu.
- **Testy i dowód:** Tabela porównania i wyniki próby co najmniej 10 polskich produktów oraz 5 składników; ADR wyboru.
- [x] Odbiór 30 listopada 2026. [Próba 10 produktów i 5 składników](integracje-zewnetrzne.md#dane-żywieniowe). Wybrano Open Food Facts i USDA FoodData Central SR Legacy.

### T-04 — Doprecyzować techniczne reguły tożsamości, synchronizacji i usuwania (P0)

- **Status:** ukończone.
- **Powiązanie:** RF-M01/02/20/22; ADR-016–018/025.
- **Zależności:** T-01.
- **Zakres i produkt:** Na podstawie przyjętych odpowiedzi opracować kontrakt tokenów Firebase z API, mapowanie UID na istniejące account_id, świeże potwierdzenie tożsamości dla łączenia/usuwania oraz retencję logów, potwierdzeń i znaczników usunięcia. Ustalić obsługę wygasłego kursora i klientów długo pozostających offline.
- **Kryteria odbioru:**
  - Nie otwieramy ponownie zamkniętych wyborów produktowych; nowe rozstrzygnięcia techniczne mają uzasadnienie i wpływ na kontrakt.
  - Odwołana sesja blokuje dostęp bez utraty kolejki; usunięcie konta nie jest odtwarzane przez stare operacje ani odtworzenie backupu.
- **Testy i dowód:** ADR techniczny i scenariusze kont A/B, utraty odpowiedzi, starego kursora oraz usuniętego konta.
- [x] Odbiór 30 listopada 2026. [ADR-027](decyzje-projektowe.md#adr-027--kontrakt-tożsamości-synchronizacji-i-usuwania-t-04) określa reguły i scenariusze odbioru. Implementację sprawdzają zadania zależne.

### T-05 — Ujednolicić modele, OpenAPI, schemat bazy i klienta (P0)

- **Status:** w toku.
- **Powiązanie:** RF-M01–RF-M22; ADR-016–026.
- **Zależności:** T-01, T-04.
- **Zakres i produkt:** Uzgodnić jeden kontrakt dla bieżącej implementacji i nowych ustaleń. Naprawić query/dish_name, local_date/date, format filtrów oraz DELETE/version. Uwzględnić historię celów, ilości opakowania i dania, sumy częściowe z licznikami braków, grupy wyników, synchronizację i usuwanie konta. Przygotować bezpieczne migracje przyrostowe.
- **Kryteria odbioru:**
  - Opis API, maszynowy OpenAPI, DTO i żądania klienta zgadzają się; brakujące operacje są jawnie oznaczone do implementacji.
  - Migracja działa na pustej bazie i bazie z istniejącymi kontami/danymi, bez resetowania schematu lub utraty właścicieli.
  - Lokalne OCR nie wymaga serwerowego przesyłania zdjęć; kontrakt nie sugeruje obowiązkowego uploadu etykiet.
- **Testy i dowód:** Test zgodności rzeczywistych żądań klienta z API oraz próba migracji na kopii danych; walidacja pliku OpenAPI jest osobnym sprawdzeniem.
- **Postęp z 30 listopada 2026.** 10 testów projektowego OpenAPI i regresje transportu przechodzą. Flutter i FastAPI mają zgodne pola wyszukiwania, daty i wersję DELETE. Rzeczywiste odpowiedzi synchronizacji przeszły walidację zapisanego OpenAPI. Pozostaje uzgodnienie usuwania konta, ilości odżywczych i pozostałych docelowych DTO.
- [ ] Odebrano; wynik, dowód i ograniczenia: do uzupełnienia.

### T-06 — Zweryfikować i rozszerzyć istniejące kontenery oraz CI (P0)

- **Status:** w toku.
- **Powiązanie:** wymagania zaliczeniowe GitHub/CI/CD; NFR-11/12.
- **Zależności:** T-01.
- **Zakres i produkt:** Wykorzystać istniejące compose.yaml, Dockerfile, workflow i testy readiness/profilu. Sprawdzić start db→migrate→server, trwałość wolumenu i ścieżki CI. Kolejne testy dodawać wraz z funkcjami; przygotować wersjonowany artefakt zgodnie z wymaganiem CI/CD.
- **Kryteria odbioru:**
  - Compose i CI mają zapis udanego przebiegu; awaria migracji/readiness oraz celowo psujący się test nie przechodzą niezauważone.
  - Restart zachowuje dane, obraz i logi nie ujawniają sekretów, a nowy kod przechodzi wymagane kontrole.
  - Wersjonowany artefakt i sposób cofnięcia są opisane; nie deklarujemy wdrożenia na nieustalony publiczny serwer.
- **Testy i dowód:** Wyniki lokalnego startu, CI i próbnego dostarczenia artefaktu; istniejące pliki nie są same dowodem odbioru.
- **Postęp z 30 listopada 2026.** Lokalny Compose przeszedł start i migracje, testy kontenerowe, symulację awarii bazy i odtworzenie wolumenu. Do odbioru pozostaje wykonanie workflow w GitHub Actions i sposób dostarczenia artefaktu CI.
- [ ] Odebrano; wynik, dowód i ograniczenia: do uzupełnienia.

## Etap B — Globalny stan, tożsamość i trwałość

### T-08 — Zintegrować Firebase Authentication z backendem (P0)

- **Status:** w toku.
- **Powiązanie:** RF-M01/02; ADR-016–018.
- **Zależności:** T-04, T-05.
- **Zakres i produkt:** Dodać weryfikację poświadczeń Firebase i powiązanie z istniejącym kontem. Egzekwować weryfikację email nowych kont hasłowych i izolację danych. Łączenie Google z istniejącym kontem wymaga potwierdzenia dostępu, a nie tylko równego emaila.
- **Kryteria odbioru:**
  - Nieważne/odwołane poświadczenie i niezweryfikowane nowe konto nie uzyskują dostępu do prywatnego API.
  - Połączenie metod zachowuje jedno konto i jego dane; konto B nie może odczytać ani zmienić zasobów A.
  - Odnowienie i ponowienia nie gubią sesji przy utracie odpowiedzi; pozostawienie starego refresh flow wymaga naprawy ryzyka rotacji tokenu.
- **Testy i dowód:** Integracja Firebase testowego środowiska/emulatora Auth, próba rzeczywistego Google w przygotowanym środowisku i testy kont A/B.
- **Postęp z 30 listopada 2026.** Emulator Firebase i PostgreSQL potwierdziły weryfikację emaila, odwołanie sesji oraz połączenie istniejącego konta po podaniu dotychczasowego hasła. Test z atrapą sprawdził zgodny i błędny identyfikator Google. Pozostaje próba logowania przez rzeczywiste Google w skonfigurowanym projekcie Firebase.
- [ ] Odebrano; wynik, dowód i ograniczenia: do uzupełnienia.

### T-09 — Dokończyć profil i historię dziennych celów (P0)

- **Status:** ukończone.
- **Powiązanie:** RF-M03; ADR-024.
- **Zależności:** T-08.
- **Zakres i produkt:** Rozszerzyć istniejący CRUD profilu o historię celów z dniem obowiązywania w strefie konta. Dzień zmiany offline zachować niezależnie od daty synchronizacji. Obsłużyć migrację nieznanych celów i konkurencyjne zmiany.
- **Kryteria odbioru:**
  - Zmiana dziś 2000→2200 kcal zachowuje wcześniejsze dni przy dawnym celu; brak historycznej wartości nie jest uzupełniany zgadywaniem.
  - Profil i historia są trwałe, wersjonowane i odizolowane per konto; usuwanie bieżącego profilu ma jawne reguły dla historii.
- **Testy i dowód:** Testy CRUD, dwóch kont, zmiany offline, dnia granicznego, konfliktu i aktualizacji istniejącej bazy.
- [x] Odbiór 30 listopada 2026. Emulator Firebase i PostgreSQL zachowały dotychczasowego właściciela, cel oraz wersję profilu po migracji i połączeniu konta. Testy API sprawdziły lokalny dzień zmiany, brak celu przed pierwszym znanym dniem, izolację i konflikt starszej edycji. Historia jest używana w odczycie planu i dziennika.

### T-27 — Wprowadzić modele domenowe, repozytoria i globalny stan Fluttera (P0)

- **Status:** do weryfikacji.
- **Powiązanie:** RF-M01–04/16–20; ADR-016–026.
- **Zależności:** T-05.
- **Zakres i produkt:** Wybrać i uzasadnić mechanizm stanu oraz wstrzykiwania zależności. Wydzielić typowane modele/DTO i repozytoria sesji, profilu, przepisów, planu i dziennika; odseparować sieć, lokalny magazyn i widoki.
- **Kryteria odbioru:**
  - UI nie wywołuje bezpośrednio HttpClient i nie przechowuje domeny jako indeksów statycznej listy lub swobodnych map.
  - Wspólny stan odróżnia ładowanie, cache, błąd, oczekującą zmianę, konflikt wersji, niezgodność profilu i odwołanie sesji.
  - Podmiana repozytorium atrapą pozwala testować widoki; stan globalny nie jest traktowany jako trwały magazyn.
- **Testy i dowód:** Testy przejść stanu i repozytoriów oraz uzasadnienie wyboru w ADR; brak potrzeby rzeczywistych usług w testach widoków.
- [ ] Odbiór końcowy. Stan z 30 listopada 2026. Usunięto indeksy demonstracyjne. Aplikacja przejmuje wstrzyknięte repozytorium i magazyn sesji. [Testy klienta](../app/test/account_sync_test.dart) pokrywają stany offline, oczekiwania, konflikt i odwołanie sesji. [ADR-028](decyzje-projektowe.md#adr-028--stan-klienta-flutter-i-lokalna-baza-danych) dokumentuje wybór. Formalny odbiór po T-05.

### T-10 — Dokończyć powłokę ekranów i stany interfejsu (P1)

- **Status:** do weryfikacji.
- **Powiązanie:** RF-M03/04/16–18; NFR-08.
- **Zależności:** T-27.
- **Zakres i produkt:** Wykorzystać istniejące zakładki i komponenty, wydzielając widoki z main.dart. Ujednolicić ładowanie, puste dane, błąd, brak cache i oznaczenia synchronizacji; zachować kontekst nawigacji.
- **Kryteria odbioru:**
  - Każda zakładka jest dostępna na małym ekranie i przy większym tekście; podstawowe działania mają etykiety dostępności.
  - Widok błędu nie usuwa formularza lub lokalnych zmian; demonstracyjne liczby nie są prezentowane jako dane konta.
- **Testy i dowód:** Rozszerzone testy widgetów nawigacji/stanu i przegląd na zapisanym AVD.
- [ ] Odbiór końcowy. Stan z 30 listopada 2026. Widoki danych konta wydzielono z `main.dart`. Wszystkie zakładki sprawdzono przy tekście 135% w testach na dwóch rozmiarach oraz na AVD Pixel 6 z Androidem 35. Formalny odbiór po T-27.

### T-11 — Podłączyć logowanie, trwałą sesję i profil we Flutterze (P0)

- **Status:** w toku.
- **Powiązanie:** RF-M01–03; ADR-016–018/024.
- **Zależności:** T-08, T-10, T-27.
- **Zakres i produkt:** Zbudować rejestrację, potwierdzanie emaila, logowanie hasłem/Google, odzyskiwanie dostępu, łączenie metod i edycję profilu. Zintegrować trwałe poświadczenia oraz wspólny stan sesji.
- **Kryteria odbioru:**
  - Restart zachowuje sesję; brak sieci nie wylogowuje, a zwykłe wygaśnięcie dostępu uruchamia odnowienie.
  - Potwierdzone odwołanie blokuje wszystkie prywatne widoki i synchronizację bez kasowania danych/kolejki.
  - Ręczne wylogowanie z niewysłanymi zmianami daje ustalone wybory; inne konto nie widzi poprzednich danych.
- **Testy i dowód:** Testy formularzy i sesji, restartu, odwołania, nieudanej synchronizacji przed wylogowaniem oraz kont A/B.
- [ ] Odbiór końcowy. Stan z 7 grudnia 2026. Na Androidzie 35 potwierdzono rejestrację, blokadę przed weryfikacją emaila, logowanie i wznowienie sesji po restarcie offline. Próba z Auth Emulatorem i lokalnym PostgreSQL potwierdziła też reset hasła, odnowienie tokenu, izolację kont, zachowanie kolejki po odwołaniu oraz dostęp do wcześniejszego profilu po potwierdzonym połączeniu kont. Logowanie Google jest dostępne w kompilacji Androida ze skonfigurowanym projektem OAuth. Pozostaje sprawdzenie rzeczywistego Google i formalny odbiór zależności T-08, T-10 i T-27. [Testy sesji Firebase](../app/test/firebase_session_test.dart)

### T-23 — Dodać lokalną bazę danych i trwałą kolejkę operacji (P0)

- **Status:** do weryfikacji.
- **Powiązanie:** RF-M19/20; ADR-018.
- **Zależności:** T-05, T-27.
- **Zakres i produkt:** Wybrać magazyn lokalny, utworzyć migracje oraz zapis zasobów i outbox per konto. Zachować UUID, wersję bazową, stały ID operacji i zależności między wpisami.
- **Kryteria odbioru:**
  - Zmiana zasobu i kolejka zapisują się atomowo; restart w trakcie wysyłania nie gubi ani nie zmienia ID operacji.
  - Konto B nie widzi danych A; pobrane zasoby, wyniki i przepisy mają uzgodniony cache i odrębny stan braku danych.
- **Testy i dowód:** Testy migracji lokalnej bazy, restartu, awarii transakcji, zależności plan→dziennik i izolacji kont.
- [ ] Odbiór końcowy. Stan z 30 listopada 2026. SQLite przechowuje zasoby, ostatnie wyniki, otwarte detale i trwałe operacje per konto. Na Androidzie 35 zapis dziennika offline przetrwał restart i trafił do API po wznowieniu. Testy pokrywają też migrację bazy, izolację, cofnięcie transakcji i zależność plan–dziennik. Formalny odbiór po weryfikacji T-05 i T-27. [Testy klienta](../app/test/account_sync_test.dart)

### T-29 — Dodać serwerowy protokół synchronizacji i potwierdzenia operacji (P0)

- **Status:** ukończone.
- **Powiązanie:** RF-M19/20; ADR-015/018.
- **Zależności:** T-05, T-08.
- **Zakres i produkt:** Zaimplementować uzgodnione operacje odczytu potwierdzeń, zmian konta i pełnego odtworzenia stanu. Wprowadzić znaczniki usunięcia, porządek zmian/kursory i odczyty zasobów potrzebne do konfliktów.
- **Kryteria odbioru:**
  - Mutacja, potwierdzenie i wpis zmiany są atomowe; identyczna operacja ma jeden skutek, a ta sama operacja z inną treścią jest odrzucana.
  - Drugie urządzenie rozpoznaje usunięcie i nie odtwarza zasobu; stary kursor ma jawny sposób ponownego uzgodnienia.
  - Cały protokół sprawdza właściciela i obejmuje profil, cele, plan i dziennik zgodnie z T-05.
- **Testy i dowód:** Testy na PostgreSQL: utrata odpowiedzi, współbieżność, usunięcie na drugim kliencie, paginacja zmian i reset kursora.
- [x] Odbiór 30 listopada 2026. [Test HTTP na PostgreSQL](../tests/integration/test_api.py) potwierdził atomowy zapis, stronicowanie, skuteczne ponowienia z równoczesnych żądań oraz znacznik usunięcia dla drugiego klienta. Próba z planem, dziennikiem i historią celu przeszła walidację OpenAPI. Wygasły kursor uruchamia odczyt pełnej migawki. T-30 obejmuje obsługę kolejki i rozwiązywanie konfliktów we Flutterze.

### T-32 — Wdrożyć i sprawdzić backup oraz odtworzenie z usunięciami (P0)

- **Status:** do wykonania.
- **Powiązanie:** RF-M19/22; ADR-025; NFR-09.
- **Zależności:** T-04, T-05.
- **Zakres i produkt:** Dobrać częstotliwość, miejsce i narzędzia kopii dla lokalnego PostgreSQL. Zrealizować rotację gwarantującą maksymalnie 7 dni pozostałości usuniętych danych i procedurę odtworzenia respektującą usunięcia.
- **Kryteria odbioru:**
  - Backup i restore są odtwarzalne na oddzielnej bazie; samo istnienie wolumenu nie jest backupem.
  - Rotacja wszystkich kopii objętych procedurą spełnia limit, a odtworzenie nie udostępnia usuniętych kont lub wpisów.
  - Procedura nie zapisuje sekretów w repozytorium i oddziela historię aktywnego konta od retencji kopii i metadanych.
- **Testy i dowód:** Protokół kopii/restore, symulacja upływu retencji i usunięć; próba przed migracją istniejących kont.
- [ ] Odebrano; wynik, dowód i ograniczenia: do uzupełnienia.

### T-28 — Przeprowadzić zachowawczą migrację istniejących kont do Firebase (P0)

- **Status:** do wykonania.
- **Powiązanie:** RF-M01/19; ADR-016–017.
- **Zależności:** T-08, T-32.
- **Zakres i produkt:** Zinventaryzować istniejące konta i relacje bez ujawniania danych. Przygotować mapowanie UID, migrację ponawialną, ustawienie nowego hasła przez link email, obsługę kolizji i plan cofnięcia. Najpierw wykonać próbę na kopii.
- **Kryteria odbioru:**
  - Istniejące account_id i powiązane profile, plany, dzienniki pozostają przypisane do tej samej osoby; nie powstają puste konta zastępcze.
  - Powtórzenie/awaria migracji nie dubluje tożsamości ani nie traci danych; reset nie oznacza automatycznie pominięcia wymaganej weryfikacji email.
  - Próba i odtworzenie są udokumentowane przed zmianą istniejących kont.
- **Testy i dowód:** Zanonimizowane porównanie liczebności i relacji przed/po, log próbnego przebiegu, test resetu oraz cofnięcia.
- [ ] Odebrano; wynik, dowód i ograniczenia: do uzupełnienia.

## Etap C — Przepisy i obliczenia

### T-07 — Sprawdzić adaptery AI, fallback i trwałość zadań (P0)

- **Status:** ukończone.
- **Powiązanie:** RF-M21; istniejący fallback; ADR-006/112.
- **Zależności:** T-06.
- **Zakres i produkt:** Zweryfikować wybór OpenAI/LM Studio, konfigurację, timeouty, restart i anulowanie. Zachować jawne oznaczenie obecnych szablonów fallback; nie traktować szablonu jako pozyskanego pełnego przepisu ani wyliczenia. Politykę przeciążenia wydziela T-34.
- **Kryteria odbioru:**
  - Brak modelu nie wytwarza nieudokumentowanych składników lub kcal i nie przełącza samoczynnie dostawcy.
  - Restart nie gubi zadania ani nie uruchamia go wielokrotnie; anulowanie i limit 5 minut mają jednoznaczny wynik.
- **Testy i dowód:** Testy atrap obu dostawców, błędnej konfiguracji, fallbacku, restartu, anulowania i limitu.
- [x] Odbiór 30 listopada 2026. [Testy adapterów](../tests/server/test_ai.py) sprawdzają timeout obu dostawców, błąd konfiguracji i szablon. [Testy kolejki z PostgreSQL](../tests/server/test_search_queue.py) sprawdzają odtworzenie przerwanego wyszukiwania z tym samym identyfikatorem, zachowanie wyniku, anulowanie i timeout.

### T-12 — Zaimplementować adapter wybranego API żywieniowego (P0)

- **Status:** do wykonania.
- **Powiązanie:** RF-M10/15; ADR-021–022.
- **Zależności:** T-03, T-05.
- **Zakres i produkt:** Wdrożyć adapter, cache zgodny z zasadami dostawcy i dopasowania z identyfikowalnym źródłem. Stosować automatycznie tylko jednoznaczne produkty; wątpliwe wymagają potwierdzenia.
- **Kryteria odbioru:**
  - Dokładny produkt ma właściwe jednostki i pochodzenie; podobna nazwa lub jedyny wynik nie wystarczają do stanu jednoznacznego.
  - Brak dokładnej marki prowadzi do OCR/ręcznego uzupełnienia, bez danych innej marki; limit i awaria mają osobne stany.
- **Testy i dowód:** Testy fixture, braku produktu, wariantów, limitu/timeoutu i kontrolowana próba prawdziwego źródła.
- [ ] Odebrano; wynik, dowód i ograniczenia: do uzupełnienia.

### T-13 — Rozbudować kalkulator i zweryfikowane przeliczniki (P0)

- **Status:** do wykonania.
- **Powiązanie:** RF-M07/11/12/17; ADR-020/023.
- **Zależności:** T-05.
- **Zakres i produkt:** Obsłużyć ilości odniesienia, część opakowania, masę gotowego dania, miary domowe i osobne sumy znanych kcal/makro z licznikami braków. Wybrać udokumentowane przeliczniki konkretnych składników. Uzgodnić lokalny podgląd offline i rachunek backendu.
- **Kryteria odbioru:**
  - Połowa 250 g daje 125 g; 300 g z dania 1200 g stanowi 1/4 całkowitego wyliczenia; masa surowa nie zastępuje masy gotowej.
  - Braki nie stają się zerami; sumy częściowe i liczby niepełnych wpisów są osobne dla każdej wielkości.
  - Nieznany przelicznik wymaga g/ml; nie stosujemy korekt strat obróbki, a wynik pozostaje szacunkiem.
- **Testy i dowód:** Wspólne przypadki referencyjne dla klienta i serwera: jednostki, ułamki, braki, znane zero, kompletność, precyzja i zaokrąglanie.
- [ ] Odebrano; wynik, dowód i ograniczenia: do uzupełnienia.

### T-14 — Dokończyć odkrywanie dozwolonych przepisów (P0)

- **Status:** do wykonania.
- **Powiązanie:** RF-M04/05/09/15; ADR-012/103.
- **Zależności:** T-02, T-05.
- **Zakres i produkt:** Wykorzystać istniejący adapter AniaGotuje. Dopracować wyszukiwanie, limity, deduplikację URL i obsługę braku danych bez zastępowania prawdziwych wyników demonstracją.
- **Kryteria odbioru:**
  - Brak trafień, zakaz pobierania i awaria źródła są rozróżniane; kandydaci zachowują źródło i datę.
  - Zakres pobranej i zachowanej treści jest zgodny z T-02; puste kryterium nie zawęża wyników.
- **Testy i dowód:** Fixture stron/sitemap, ograniczeń i duplikatów; kontrolowany test źródła po weryfikacji warunków.
- [ ] Odebrano; wynik, dowód i ograniczenia: do uzupełnienia.

### T-15 — Dokończyć ekstrakcję i wersjonowanie przepisu (P0)

- **Status:** do wykonania.
- **Powiązanie:** RF-M06–09; ADR-013/023.
- **Zależności:** T-07, T-14.
- **Zakres i produkt:** Walidować składniki, ilości, instrukcje, porcje, masę i czasy. Oddzielić deklarację portalu od własnego szacunku. Zachować jawne braki, pochodzenie i prywatne warianty.
- **Kryteria odbioru:**
  - Model nie dopowiada ilości, przeliczników ani wartości; utrwalone instrukcje i pola mają potwierdzone źródło i dozwolony zakres.
  - Zmiana składnika tworzy wersję zamiast nadpisywać źródło; nieznana liczba porcji nie udaje jednej porcji.
- **Testy i dowód:** Fixture pełnego/niepełnego przepisu, błędnego JSON, brakujących jednostek oraz izolacji wariantów.
- [ ] Odebrano; wynik, dowód i ograniczenia: do uzupełnienia.

### T-16 — Wdrożyć wykluczenia, ranking i najbliższe propozycje (P0)

- **Status:** do wykonania.
- **Powiązanie:** RF-M08/13/14; ADR-022/024.
- **Zależności:** T-09, T-12, T-13, T-15.
- **Zakres i produkt:** Zdefiniować słownik/synonimy wykluczeń i zastosować filtr przed rankingiem. Gdy brak potwierdzonych pełnych trafień liczbowych, utworzyć osobną grupę najbliższych z konkretnymi powodami.
- **Kryteria odbioru:**
  - Rozpoznane wykluczenie usuwa przepis z każdej grupy; brak składu nie daje etykiety zgodności ani bezpieczeństwa.
  - Najbliższe propozycje nie zmieniają po cichu kryteriów; zamienniki AI tworzą propozycję wymagającą akceptacji.
  - Już zapisany plan zachowuje wpis z ostrzeżeniem po zmianie profilu; nie jest czyszczony filtrem wyszukiwania.
- **Testy i dowód:** Przypadki synonimów, braków składu, niespełnionych/nieznanych kryteriów oraz zmiany profilu.
- [ ] Odebrano; wynik, dowód i ograniczenia: do uzupełnienia.

### T-17 — Uzgodnić API zadań wyszukiwania i cykl życia wyników (P0)

- **Status:** do wykonania.
- **Powiązanie:** RF-M04–15/21; ADR-112/022.
- **Zależności:** T-05, T-07, T-16.
- **Zakres i produkt:** Dostosować istniejące zadania, statusy, paginację i błędy do jednego kontraktu. Zapewnić ponowienie tego samego zadania, potwierdzone anulowanie, limit 5 minut i 30 dni historii bez kasowania potrzebnych migawek.
- **Kryteria odbioru:**
  - Zagubiona odpowiedź nie uruchamia drugiego LLM; restart i anulowanie zachowują spójny wynik.
  - API przenosi grupy wyników oraz ostrzeżenia bez ukrywania częściowych danych; retencja nie usuwa danych użytych w planie/dzienniku.
- **Testy i dowód:** Testy działającego API: idempotencja, polling, paginacja, częściowy wynik, przerwanie, restart i retencja.
- [ ] Odebrano; wynik, dowód i ograniczenia: do uzupełnienia.

### T-18 — Dokończyć Odkrywaj i szczegóły rzeczywistego przepisu (P0)

- **Status:** do wykonania.
- **Powiązanie:** RF-M04–15; ADR-018/022.
- **Zależności:** T-10, T-17.
- **Zakres i produkt:** Podłączyć spójne DTO, grupy wyników, źródła, braki i korekty. Dodać rzeczywiste przejście przepisu do planu. Powiązać polling z cyklem życia aplikacji.
- **Kryteria odbioru:**
  - Przejście w tło zatrzymuje polling; powrót wznawia odczyt tego samego zadania bez ponownego tworzenia.
  - Detal przepisu z API może prowadzić do planu; ostrzeżenia i najbliższe propozycje są czytelne, a powrót zachowuje kontekst.
- **Testy i dowód:** Testy widgetów i emulator: tło/powrót, utrata sieci, wygasłe zadanie, źródło i dodanie do planu.
- [ ] Odebrano; wynik, dowód i ograniczenia: do uzupełnienia.

## Etap D — Plan, dziennik i synchronizacja

### T-19 — Dokończyć backend planu i ponowną ocenę wykluczeń (P0)

- **Status:** do wykonania.
- **Powiązanie:** RF-M16/19; ADR-024.
- **Zależności:** T-05, T-08, T-13.
- **Zakres i produkt:** Zweryfikować pełny CRUD planu, stabilne UUID, daty, porcje, migawki, wersje i własność. Dodać stan niezgodności po zmianie profilu bez automatycznej utraty wpisu.
- **Kryteria odbioru:**
  - Ponowienie nie dubluje wpisu, konkurencyjna edycja daje konflikt, a usunięcie nie kasuje dziennika.
  - Nowe wykluczenie zostawia wpis z ostrzeżeniem i możliwością działania; sumy planu odnoszą się do celu właściwego dla dnia.
- **Testy i dowód:** Testy PostgreSQL: CRUD, A/B, wersje, idempotencja, zmiana profilu i zachowanie istniejącej historii.
- [ ] Odebrano; wynik, dowód i ograniczenia: do uzupełnienia.

### T-20 — Dokończyć backend dziennika i niezależne migawki spożycia (P0)

- **Status:** do wykonania.
- **Powiązanie:** RF-M17/19; ADR-020/023–024.
- **Zależności:** T-19.
- **Zakres i produkt:** Obsłużyć wpisy z planu, ręczne i z etykiety z własną ilością, pochodzeniem i migawką. Dopuścić kilka wpisów spożycia tego samego dania i korektę danych.
- **Kryteria odbioru:**
  - Plan nie zwiększa spożycia automatycznie; jego zmiana lub usunięcie nie zmienia historycznego dziennika.
  - Edycja/usunięcie wpisu przelicza właściwe sumy, zachowuje braki i izolację; dwie porcje tego samego dania mają osobne ID.
- **Testy i dowód:** Testy CRUD, ułamków/masy, dwóch wpisów tego samego dania, korekty i rozdzielenia planu/dziennika.
- [ ] Odebrano; wynik, dowód i ograniczenia: do uzupełnienia.

### T-21 — Podłączyć Dziś, Plan, Dziennik i Profil do rzeczywistych danych (P0)

- **Status:** w toku.
- **Powiązanie:** RF-M03/16/17/19; ADR-020/024.
- **Zależności:** T-09, T-18, T-19, T-20.
- **Zakres i produkt:** Zastąpić indeksy demonstracyjnych przepisów modelami i repozytoriami. Podłączyć CRUD, daty, historyczne cele, rzeczywiste makro oraz sumy częściowe.
- **Kryteria odbioru:**
  - Przepis z wyszukiwania przechodzi do planu i niezależnego dziennika; stan przeżywa odświeżenie/restart dzięki warstwie danych.
  - Liczby nie są stałymi UI; niezgodność planu nie usuwa posiłku; część opakowania i masa dania mają poprawny podgląd rachunku.
- **Testy i dowód:** Emulator: pełny przepływ, zmiana ilości/dat/celu, błędy formularza, pusty stan i częściowy bilans.
- [ ] Odbiór końcowy. Stan z 30 listopada 2026. Test Flutter–FastAPI–PostgreSQL potwierdził dodanie syntetycznego przepisu do planu, zapis połowy porcji i zachowanie dziennika po usunięciu planu. Na Androidzie potwierdzono profil i ręczny wpis dziennika. Pozostają pełny przebieg wyszukiwanie–plan–dziennik na AVD oraz rachunek z masy dania i części opakowania.

### T-30 — Zaimplementować synchronizację klienta i rozwiązywanie konfliktów (P0)

- **Status:** do weryfikacji.
- **Powiązanie:** RF-M02/20; ADR-018/024.
- **Zależności:** T-11, T-23, T-29.
- **Zakres i produkt:** Wysyłać trwałą kolejkę po uruchomieniu, wznowieniu i odzyskaniu sieci przy otwartej aplikacji. Rozpoznawać potwierdzenia, wersje, usunięcia i zależności; udostępnić wybór wersji przy konflikcie.
- **Kryteria odbioru:**
  - Restart lub zagubiona odpowiedź nie dubluje skutku; lokalne dane i potwierdzenie są trwale uzgadniane przed usunięciem operacji.
  - Konflikt blokuje dany zasób/zależności, a niezależne operacje idą dalej; wybór użytkownika nie kasuje cichej lokalnej wersji.
  - Odwołanie sesji zatrzymuje synchronizację bez utraty kolejki; synchronizacja w tle nie jest wymagana.
- **Testy i dowód:** Dwa konta/klienci, utrata sieci i odpowiedzi, wznowienie procesu, konflikty edycja/usunięcie oraz zmiana celu offline.
- [ ] Odbiór końcowy. Na Androidzie 35 edycja dziennika zapisana przy wyłączonym API przetrwała restart. Po usunięciu wpisu przez drugiego klienta dialog utworzył jeden nowy wpis z zachowanymi wartościami 125 kcal i 0 g tłuszczu. Testy na lokalnym PostgreSQL potwierdziły też powiązanie oczekujących zapisów spożycia z nowym planem albo zapisanie ich samodzielnie po przyjęciu usunięcia. Pokryto odtworzenie profilu, odrzucenie nieaktualnego dialogu oraz wspólne zatwierdzenie konfliktów i potwierdzeń w SQLite. 7 grudnia 2026 powtórzono na Androidzie próbę restartu offline z sesją Firebase i potwierdzono dokładnie jeden wpis w lokalnym PostgreSQL po wznowieniu API. Formalny odbiór po T-11 i T-23. [Testy klienta](../app/test/account_sync_test.dart) · [Testy sesji Firebase](../app/test/firebase_session_test.dart)

## Etap E — Aparat, szkic OCR i usuwanie konta

### T-22 — Zintegrować lokalne OCR z aparatem i galerią (P0)

- **Status:** w toku. Kod: aparat i galeria przez `image_picker`, OCR ML Kit z dołączonym modelem łacińskim, parser polskich tabel, korekta i zatwierdzenie przed zapisem, uprawnienie `CAMERA` pytane przy pierwszym użyciu. Testy jednostkowe parsera i test ekranu z atrapą skanera przechodzą. Brak jeszcze próby na AVD offline, próby rzeczywistych etykiet oraz pomiaru pamięci i rozmiaru APK. [Parser](../app/lib/label/label_reading.dart) · [Ekran](../app/lib/label_views.dart) · [Testy](../app/test/label_reading_test.dart)
- **Powiązanie:** RF-M18; ADR-019.
- **Zależności:** T-10, T-13, T-20.
- **Zakres i produkt:** Wybrać i sprawdzić lokalny silnik z modelem dostępnym po instalacji. Zintegrować aparat/wybór zdjęcia, rozpoznanie pól i korektę przed zapisem; nie uzależniać pierwszego OCR od pobrania modułu.
- **Kryteria odbioru:**
  - Na świeżej instalacji bez sieci działa odczyt fixture z aparatu emulatora/galerii; brak uprawnień i zły odczyt dają ręczny wpis.
  - Żaden wynik nie staje się wpisem bez potwierdzenia; zdjęcie nie jest archiwizowane ani synchronizowane, a oryginał galerii pozostaje nienaruszony.
- **Testy i dowód:** Próba polskich tabel, jednostek i kolumn oraz test czystej instalacji offline na zapisanym AVD; pomiar pamięci/rozmiaru.
- [ ] Odebrano; wynik, dowód i ograniczenia: do uzupełnienia.

### T-31 — Dodać usuwanie całego konta w aplikacji i backendzie (P0)

- **Status:** do wykonania.
- **Powiązanie:** RF-M22; ADR-017–018/025.
- **Zależności:** T-30, T-32.
- **Zakres i produkt:** Dodać potwierdzony proces usuwania tożsamości Firebase i danych we własnej bazie, z trwałym stanem wyniku i ponowieniem po częściowej awarii. Ustalić los prywatnych wariantów i danych lokalnych.
- **Kryteria odbioru:**
  - Usuwanie wymaga połączenia i potwierdzenia tożsamości; offline nie tworzy żądania do późniejszego wysłania.
  - Usunięcie samego profilu, wylogowanie lub skasowanie samego UID nie jest sukcesem całej operacji; cudze konto nie może być usunięte.
  - Po zakończeniu stare klienty nie mogą odtworzyć konta/danych przez kolejkę; brak odpowiedzi nie jest przedstawiany jako potwierdzone zakończenie.
- **Testy i dowód:** Integracja Firebase–PostgreSQL, awaria każdej części, ponowienie, A/B, niewysłane zmiany i ponowne połączenie starego klienta.
- [ ] Odebrano; wynik, dowód i ograniczenia: do uzupełnienia.

### T-33 — Zapisać szkic OCR i zakończyć przepływ etykieta→dziennik offline (P0)

- **Status:** w toku. Szkic pól bez zdjęcia jest zapisywany w SQLite per konto i wraca po restarcie. Zatwierdzenie zapisuje wpis i operację w kolejce, a szkic usuwa w tej samej transakcji. Odrzucenie i wylogowanie usuwają szkic, a odwołana sesja go blokuje. Test w `account_sync_test.dart` to potwierdza. Dane opakowania zostają tylko w szkicu, bo wpis dziennika ma w API wyłącznie `quantity` i `unit` (ADR-020 wymaga uzgodnienia kontraktu). Brak próby emulatora offline.
- **Powiązanie:** RF-M18/20; ADR-019/025.
- **Zależności:** T-22, T-23, T-30.
- **Zakres i produkt:** Zachowywać ostatni szkic samych pól i korekt per konto, bez obrazu. Zintegrować wznowienie, część opakowania, potwierdzony zapis lokalnego dziennika/outbox oraz usuwanie szkicu.
- **Kryteria odbioru:**
  - Restart odtwarza pola i korekty bez zdjęcia; konto B i odwołana sesja nie uzyskują dostępu do szkicu A.
  - Zatwierdzenie trwale zapisuje wpis i operację przed zakończeniem szkicu; anulowanie lub ręczne wylogowanie usuwa szkic.
  - Synchronizacja nie przesyła obrazu, a oryginał galerii nie jest zmieniany; błąd zapisu nie gubi zatwierdzanych pól.
- **Testy i dowód:** Emulator offline: pierwszy skan, korekta, restart, zatwierdzenie, ponowna sieć, anulowanie i wylogowanie.
- [ ] Odebrano; wynik, dowód i ograniczenia: do uzupełnienia.

## Etap F — Dowody odbioru, obciążenie i wydanie

### T-24 — Domknąć testy, śladowanie wymagań i regresję MVP (P0)

- **Status:** do wykonania.
- **Powiązanie:** RF-M01–RF-M22; NFR-01–13.
- **Zależności:** T-21, T-28, T-30, T-31, T-32, T-33.
- **Zakres i produkt:** Zebrać dowody testów dodawanych wraz z funkcjami, rozszerzyć plany i macierz o nowe zasady i RF-M22. Testować realny klient–API/PostgreSQL obok walidacji pliku kontraktu.
- **Kryteria odbioru:**
  - Każde RF ma konkretny dowód albo jawny defekt; brak samych deklaracji zaliczenia.
  - Przechodzą: migracja kont, weryfikacja email, linking, odebranie sesji, utrata odpowiedzi, konflikty/usunięcia, rachunek, wykluczenia, OCR offline i restore.
- **Testy i dowód:** Raport na wskazanym commicie/środowisku, wyniki CI oraz lista niezaliczonych przypadków; emulator i telefon opisane osobno.
- [ ] Odebrano; wynik, dowód i ograniczenia: do uzupełnienia.

### T-34 — Ustalić i wdrożyć zachowanie przy zajętym modelu (P1)

- **Status:** ukończone.
- **Powiązanie:** RF-M15/21, ADR-026/110.
- **Decyzja z 30 listopada 2026:** właściciel wybrał krótką kolejkę z widocznym oczekiwaniem.
- **Wdrożenie:** PostgreSQL trwale przechowuje kolejkę w kolejności zgłoszeń. Jedno wyszukiwanie może trwać równocześnie, a do trzech czekać. Czas oczekiwania wlicza się do limitu 5 minut. Przy braku miejsca API zwraca `429 SEARCH_QUEUE_FULL` i `Retry-After`. Klient pokazuje „Oczekuje w kolejce” i pozwala anulować.
- [x] Odbiór 30 listopada 2026. [Test PostgreSQL](../tests/server/test_search_queue.py) sprawdził limit, kolejność, ponowienie żądania, anulowanie i wygaśnięcie przy kontrolowanej atrapie.

### T-25 — Zmierzyć zasoby i obciążenie do 10 użytkowników (P1)

- **Status:** do wykonania.
- **Powiązanie:** ADR-026/110; NFR-10/13.
- **Zależności:** T-21, T-30, T-33, T-34.
- **Zakres i produkt:** Zmierzyć referencyjny scenariusz klienta i mieszane żądania do 10 kont. Oddzielić koszt API/DB od kosztu LLM. Na podstawie pomiaru ustalić progi czasu, transferu i pamięci oraz potrzebne ograniczenia.
- **Kryteria odbioru:**
  - Wyniki zawierają parametry AVD, hosta i modelu, liczbę błędów, czasy i zasoby; nie są arbitralną obietnicą wydajności.
  - Test respektuje ustaloną w T-34 obsługę zajętego modelu; brak testu telefonu nie jest przedstawiany jako pomiar jego baterii lub aparatu.
- **Testy i dowód:** Powtarzalny raport obciążenia i propozycja progów; ponowny pomiar po uzasadnionej optymalizacji.
- [ ] Odebrano; wynik, dowód i ograniczenia: do uzupełnienia.

### T-26 — Przygotować lokalne wydanie i demonstrację (P0)

- **Status:** w toku.
- **Powiązanie:** RF-M01–RF-M22; wymagania zaliczeniowe.
- **Zależności:** T-06, T-24, T-25.
- **Zakres i produkt:** Przygotować wersjonowany APK, konfigurację przykładową, instrukcję emulator–lokalne API i scenariusz demonstracji. Dostęp lokalny jest przyjęty. Pozostaje ustalić termin demonstracji.
- **Kryteria odbioru:**
  - Instrukcja działa na czystym środowisku i pokazuje CRUD, API zewnętrzne, aparat/galerię, OCR offline, synchronizację oraz Firebase bez sekretów.
  - Wydanie ma dowody CI, ograniczenia i procedurę cofnięcia; nie przedstawia funkcji planowanej jako działającej.
- **Testy i dowód:** Artefakt, protokół demonstracji i checklista odbioru; warunki terminu/sieci uzupełnione przed odpowiednim udostępnieniem.
- **Postęp z 1 grudnia 2026.** Podpisany APK debug 1.0.0+3 dla `10.0.2.2:8000` zainstalowano na emulatorze Android 35. Plik znajduje się w `.tools/miara-local-apk/miara-local-1.0.0+3.apk`. Pozostają demonstracja i odbiór przepływu MVP.
- **Postęp z 7 grudnia 2026.** Podpisany APK debug 1.0.0+4 dla lokalnego Firebase Auth Emulatora zainstalowano na Androidzie 35. Plik `.tools/miara-local-apk/miara-firebase-demo-1.0.0+4.apk` korzysta z lokalnego FastAPI na porcie 18011 oraz emulatora Auth na porcie 19099.
- [ ] Odebrano; wynik, dowód i ograniczenia: do uzupełnienia.

## Pokrycie wymagań

| Wymaganie | Zadania realizujące |
| --- | --- |
| RF-M01 | T-08, T-11, T-28 |
| RF-M02 | T-04, T-08, T-11, T-23, T-30, T-31 |
| RF-M03 | T-09, T-11, T-21, T-23, T-29, T-30 |
| RF-M04 | T-05, T-14, T-17, T-18 |
| RF-M05 | T-02, T-14, T-17 |
| RF-M06 | T-15 |
| RF-M07 | T-13, T-15 |
| RF-M08 | T-16, T-18 |
| RF-M09 | T-02, T-14, T-15, T-18 |
| RF-M10 | T-03, T-12, T-22, T-33 |
| RF-M11 | T-13, T-19, T-20, T-21 |
| RF-M12 | T-13, T-18, T-21 |
| RF-M13 | T-16, T-17, T-18 |
| RF-M14 | T-16, T-18, T-19, T-21 |
| RF-M15 | T-07, T-12, T-14, T-17, T-18, T-34 |
| RF-M16 | T-19, T-21, T-23, T-29, T-30 |
| RF-M17 | T-20, T-21, T-23, T-29, T-30, T-33 |
| RF-M18 | T-22, T-33 |
| RF-M19 | T-05, T-09, T-19, T-20, T-23, T-28, T-29, T-32 |
| RF-M20 | T-04, T-23, T-29, T-30, T-33 |
| RF-M21 | T-07, T-17, T-34 |
| RF-M22 | T-04, T-11, T-31, T-32 |
| GitHub, CI/CD, unit, zasoby i odbiór | T-01, T-06, T-24, T-25, T-26 |

Szczegółową mapę planowanych przypadków utrzymuje [macierz śladowania](macierz-sladowania.md). Nowe kryteria z kart stanowią obowiązkowe rozszerzenie testów; stare numery przypadków nie dowodzą ich pokrycia.

## Bramka odbioru i następny zakres

Przed zamknięciem MVP trzeba wykazać pełny przepływ: zachowane konto/Firebase → profil → rzeczywisty przepis i szacunek → plan → niezależny dziennik → zapis offline i synchronizacja → OCR od pierwszego użycia bez sieci → usunięcie konta oraz odtworzenie z respektowaniem usunięć. Każde RF-M01–RF-M22 musi mieć dowód na wskazanej wersji. Ograniczenia emulatora, danych źródłowych i niezamkniętych decyzji są jawne.

RF-R01–RF-R05 (plan wielodniowy jako funkcja rozwojowa, lista zakupów, koszty, dodatkowe składniki odżywcze i uczenie preferencji) pozostają po MVP. Nie są dodatkowymi zależnościami T-26.
