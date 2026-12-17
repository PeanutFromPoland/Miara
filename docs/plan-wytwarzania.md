# Plan wytwarzania Miary

## 1. Punkt wyjścia i cel

Miara ma być mobilną aplikacją wspierającą planowanie posiłków i prowadzenie dziennika, zgodnie z [wymaganiami funkcjonalnymi](wymagania_funkcjonalne_i_przypadki_uzycia.md). Wersja MVP obejmuje RF-M01–RF-M22. Funkcje RF-R01–RF-R05 pozostają w backlogu rozwoju po odbiorze MVP. Wyniki żywieniowe są **szacunkami**, a brak danych musi pozostać widoczny.

Stan na 29 listopada 2026: repozytorium zawiera klienta Flutter, backend FastAPI, migrację startową, kontenery/CI i część testów. Nie oznacza to odbioru funkcji. Profil, plan i dziennik klienta wymagają podłączenia rzeczywistych danych; modele, kontrakt i implementacja mają rozbieżności do usunięcia. Właściciel pracuje na emulatorze Androida, z FastAPI/PostgreSQL lokalnie i skalą do 10 użytkowników (ADR-026). Po próbie z 30 listopada wybrano Open Food Facts i USDA FoodData Central SR Legacy jako źródła żywieniowe. AniaGotuje pozostaje wybranym źródłem przepisów i wymaga potwierdzenia warunków automatycznego użycia.

13 listopada 2026 przyjęto [ustalenia API i stanów klienta](ustalenia-api-i-stany.md): stały JSON po walidacji narzędzia LLM, asynchroniczne wyszukiwanie z limitem 5 minut, trwałą sesję bez automatycznego wylogowania, CRUD offline z kolejką, ręczny wybór przy konflikcie i zachowanie danych w UI. Zasady odblokowują projektowanie modeli i klienta na atrapach; nie zastępują uruchomienia serwera, migracji i testów. Zakres T-23 obejmuje teraz zapisy offline, a nie tylko odczyt cache.

16 listopada 2026 przyjęto kolejność **model danych → przegląd → formaty komunikacji → OpenAPI** (ADR-014). Pierwszym produktem T-05 jest [wstępny model v0.1](model-danych.md) z typami, relacjami, migawkami i regułami offline. Wersje usług i wybór bazy żywieniowej nie blokują przygotowania tego szkicu; zostaną uwzględnione przy projekcie fizycznym i adapterach. OpenAPI opracowujemy na podstawie przejrzanego modelu.

Po poleceniu przejścia do kontraktu przygotowano [OpenAPI v0.1.0](api/openapi.json) i [opis jego reguł](kontrakt-api.md) (ADR-015). [Walidacja](api/README.md) sprawdza specyfikację i przykłady; migracje, implementacja serwera oraz testy rzeczywistego przepływu nadal należą do dalszej realizacji T-05 i zależnych zadań.

29 listopada 2026 przyjęto ADR-016–026: zachowanie kont przy Firebase, doprecyzowanie offline, lokalne OCR, rachunek, wykluczenia, historyczne cele i retencję. [Ustalenia](ustalenia-api-i-stany.md) są podstawą zadań; nie oznaczają wykonania migracji lub testów. Wymaganie RF-M22 obejmuje usuwanie całego konta.

## 2. Produkty pracy

| Produkt | Minimalna zawartość | Gdzie utrzymywać |
| --- | --- | --- |
| Specyfikacja produktu | Wymagania, przypadki użycia, zakres MVP, ograniczenia i kryteria odbioru | `docs/` |
| Rejestr decyzji | Uzasadnienie wyborów, alternatywy, wpływ i warunki zmiany | `docs/decyzje/` po utworzeniu |
| Projekt techniczny | Granice komponentów, model danych, kontrakt API, przepływy i błędy | `docs/` |
| Kod i konfiguracja | Klient Flutter, serwer, migracje, przykładowa konfiguracja bez sekretów | `app/` i wybrany katalog serwera |
| Testy i dowody | Testy automatyczne, wyniki CI, scenariusze integracyjne, checklisty odbioru | Kod testów, `docs/` i GitHub Actions |
| Instrukcja uruchomienia | Wymagania środowiska, lokalny start, konfiguracja dostawców, migracje i demo | główny `README.md` lub `docs/` |

Dokumentację i kod zmienia się w tym samym zadaniu. Każda istotna zmiana zachowania aktualizuje powiązane wymaganie, kontrakt, test i instrukcję.

## 3. Bramki decyzji przed implementacją zależnych modułów

| Bramka | Decyzja i dowód | Blokuje |
| --- | --- | --- |
| G1: stos serwera | Python/FastAPI, PostgreSQL, on-premise i Android jako platforma MVP wybrane; pozostało ustalić wersje, migracje, backup/odtworzenie oraz minimalne środowisko uruchomieniowe. | Uruchomienie serwera, fizyczne migracje i CI serwera; nie blokuje wstępnego modelu logicznego. |
| G2: przepisy | AniaGotuje.pl jest źródłem podstawowym (ADR-012); wcześniejszą listę kandydatów i próbę HTML dokumentuje ADR-011. W pierwszej kolejności zweryfikować adapter `aniagotuje.pl`; produkcyjny odczyt i retencja treści wymagają potwierdzenia podstawy/licencji per domena (ADR-103). | Produkcyjny scraping, ekstrakcję i trwałe przechowywanie pól przepisu/mediów. |
| G3: wartości żywieniowe | Wybrane API/baza, licencja, limity, pokrycie typowych polskich składników, jednostki odniesienia, polityka cache i przykłady niejednoznacznych dopasowań. | Adapter danych, normalizację i kalkulator. |
| G4: dane i prywatność | Reguły sesji, cache, zapisów offline i konfliktów przyjęte (ADR-106 w części sesji, ADR-108, ADR-112). Pozostaje wykonać schematy i kontrakt, doprecyzować rejestrację/powiązanie kont oraz pełną retencję danych serwera. | Pozostałe decyzje dotyczą konta i danych rzeczywistych; przyjęte modele klienta, stany sieciowe i kolejkę można projektować bez ponownego wyboru wariantów. |
| G5: model AI | Kontrakt adaptera dla OpenAI API i LM Studio, pola konfiguracji, sprawdzenie połączenia, obsługa błędów i limitów. Operator wybiera dostawcę przy starcie; brak samoczynnego przełączania. | Orkiestrację agenta i testy obu konfiguracji. |

W bramkach G2 i G3 wynikiem może być również stwierdzenie, że kandydat nie spełnia wymagań. Wtedy należy wybrać inne źródło przed rozpoczęciem zależnej implementacji. Wybór nie może opierać się wyłącznie na działaniu pojedynczego przykładu.

## 4. Sekwencja iteracji

Aktualna kolejka znajduje się w [backlogu wykonawczym](backlog-mvp.md): 34 karty z zachowanymi ID T-01–T-26 i nowymi T-27–T-34. Kolejność wynika z zależności kart, a nie z samych numerów.

| Etap | Zadania | Wynik |
| --- | --- | --- |
| A. Fundamenty i kontrakt | T-01, T-02, T-03, T-04, T-05, T-06 | Środowisko, źródła i dane żywieniowe, techniczne reguły kont/synchronizacji, zgodne modele/API oraz weryfikacja istniejących kontenerów/CI. |
| B. Stan, tożsamość i trwałość | T-08, T-09, T-10, T-11, T-23, T-27, T-28, T-29, T-32 | Globalny stan i repozytoria, Firebase, profil i cele, bezpieczny backup/migracja kont, lokalna baza/outbox i protokół zmian serwera. |
| C. Przepisy i liczby | T-07, T-12, T-13, T-14, T-15, T-16, T-17, T-18 | Adaptery źródeł i produktów, kalkulator, ekstrakcja, wykluczenia, grupy wyników i detale przepisu. |
| D. Rzeczywiste dane i synchronizacja | T-19, T-20, T-21, T-30 | Trwały plan/dziennik, podłączone widoki i synchronizacja foreground z kontrolą konfliktów. |
| E. OCR i usuwanie | T-22, T-31, T-33 | Pierwszy odczyt offline, aparat/galeria, trwały szkic bez obrazu i zakończony proces usuwania konta. |
| F. Odbiór i wydanie | T-24, T-25, T-26, T-34 | Dowody RF-M01–RF-M22, obciążenie do 10 kont, przyjęte zachowanie zajętego modelu i lokalny artefakt demonstracyjny. |

Niezależnie można rozpocząć T-01, T-02 i T-03. T-04/T-05 odblokowują kontrakt i globalny stan T-27, a T-06 korzysta z istniejącej konteneryzacji oraz CI. Backup T-32 i próba odtworzenia poprzedzają zmianę istniejących kont T-28.

30 listopada 2026 właściciel potwierdził lokalny dostęp do backendu. T-26 obejmuje uruchomienie na komputerze dewelopera i emulatorze Androida. Właściciel wybrał krótką kolejkę wyszukiwania z widocznym czasem oczekiwania. Do ustalenia pozostaje termin demonstracji.

Prace na atrapach mogą ruszać po ustaleniu granicy modułu. Testy jednostkowe i integracyjne powstają wraz z funkcją; T-24 scala dowody i zamyka luki, zamiast odkładać testowanie na koniec.

## 5. Przepływ pojedynczego zadania

1. Utworzyć zadanie z [szablonu](szablony-zadan.md), podając ID wymagania, zależności, wynik pracy, kryteria i testy.
2. Przed rozpoczęciem potwierdzić gotowość: zamknięte bramki i zależności, dostępne próbki danych, uzgodniony kontrakt, brak blokujących pytań.
3. Wprowadzić najmniejszy użyteczny przekrój pionowy. Kod domenowy oddzielić od interfejsów do sieci, bazy, OCR i modelu, aby można było testować go bez usług zewnętrznych.
4. Dodać testy właściwe dla zmiany i sprawdzić scenariusze błędu, brak danych, granice ilości oraz izolację kont tam, gdzie ma zastosowanie.
5. Zaktualizować dokumenty i instrukcję uruchomienia. Umieścić w PR dowody uruchomienia oraz wskazać zrealizowane RF.
6. Przeprowadzić przegląd kodu, przejść CI i checklistę Definition of Done. Dopiero wtedy zamknąć zadanie.

Gałęzie robocze i PR są domyślnym sposobem integracji. Nazwę gałęzi powiązać z ID zadania, np. `codex/T-13-kalkulator`. Nie umieszczać kluczy API, tokenów, zdjęć prywatnych etykiet ani danych użytkowników w repozytorium lub logach CI. Zewnętrzne wywołania w testach automatycznych zastępować kontrolowanymi fixture lub testowymi serwerami; osobne testy kontraktowe uruchamiać w świadomie przygotowanym środowisku.

## 6. Standard jakości i odbioru

**Definition of Ready:** zadanie ma jednoznaczny rezultat, zakres i powiązanie z RF; zależności są zamknięte; wybrano dane wejściowe i oczekiwany wynik; wiadomo, jak sprawdzić scenariusz poprawny i błędny.

**Definition of Done:** kod i migracje są przeglądnięte; testy jednostkowe i wymagane integracyjne są w CI; wszystkie kryteria akceptacji mają dowód; komunikaty o błędach i brakach danych są zrozumiałe; dokumentacja/kontrakt są aktualne; sekrety i dane osobowe nie trafiają do repozytorium; zmiana działa w środowisku wskazanym w instrukcji.

Szczególne reguły domenowe:

- `brak danych` nie jest równy zeru. Niepełna suma pozostaje oznaczona jako niepełna.
- Wartości kcal i makroskładników wynikają z jawnych ilości i źródeł, a nie z odpowiedzi modelu językowego.
- Niepewna informacja o składzie lub alergenach nie daje statusu „bezpieczne”.
- Plan oznacza zamiar, dziennik potwierdzone spożycie. Ich sum nie miesza się.
- OCR i zamiany zaproponowane przez agenta wymagają zatwierdzenia użytkownika.
- Niedostępność strony, API żywieniowego albo modelu skutkuje błędem lub ograniczonym wynikiem z wyjaśnieniem, nigdy danymi wymyślonymi.

## 7. Ryzyka i kontrola zakresu

| Ryzyko | Wczesny sygnał | Reakcja |
| --- | --- | --- |
| Strony z przepisami nie pozwalają na automatyczny odczyt lub zmieniają strukturę | Błędy ekstrakcji na próbkach, ograniczenia warunków użycia | Zmienić źródło w G2, ograniczyć obsługiwany zbiór stron, utrzymywać fixture i pokazywać brak wyniku. |
| API żywieniowe ma słabe dopasowanie polskich produktów | Wysoki odsetek ręcznych korekt | Zmienić dostawcę w G3 lub wymagać zatwierdzenia dopasowania; nie wypełniać luk zgadywaniem. |
| Model językowy zwraca niepełne lub niezgodne struktury | Błędy walidacji odpowiedzi | Walidować strukturę, nie używać modelu do rachunków, zachować ślad źródłowy. |
| Zakres MVP jest zbyt duży na dostępny czas | Nieprzechodzące bramki lub rosnące zależności | Najpierw ukończyć przekrój: konto → przepis → szacunek → plan → dziennik; zakres rozwoju pozostawić po odbiorze MVP. Nie oznaczać RF-M01–M22 jako spełnionych bez implementacji. |
| Prywatność i synchronizacja kont | Dane poprzedniego konta widoczne po wylogowaniu | Test izolacji, czyszczenia cache i odmowy dostępu w każdej iteracji. |

Zmiana decyzji projektowej wymaga aktualizacji ADR, kontraktu, dotkniętych zadań i testów. Każde RF ma być powiązane z zadaniem oraz scenariuszem testowym; mapę utrzymuje dokument śladowania.

## 8. Warunki wydania MVP

MVP jest gotowe do demonstracji, gdy RF-M01–RF-M22 mają działającą implementację i dowód odbioru, CI jest zielone na aktualnym kodzie, baza przechodzi migracje od zera, da się uruchomić aplikację według instrukcji, a checklisty testów jednostkowych, integracyjnych i odbioru są podpisane wynikiem. Ograniczenia danych źródłowych i znane błędy są opisane. Funkcje rozwojowe nie są warunkiem wydania MVP.
