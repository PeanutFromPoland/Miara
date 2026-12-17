# Ustalenia API aplikacji i stanów klienta

> Rozmowa decyzyjna zakończona 13 listopada 2026 r. Właściciel decyzji: właściciel projektu. Poniżej zapisano odpowiedzi dotyczące wszystkich siedmiu obszarów oraz doprecyzowań wyszukiwania i offline. Powiązane dokumenty: [kontrakt API](kontrakt-api.md), [model danych](model-danych.md), [rejestr decyzji](decyzje-projektowe.md). Przyjęcie decyzji nie oznacza implementacji ani zaliczenia testów.

## Zakres

API oznacza własny serwer aplikacji (Python/FastAPI), z którym komunikuje się Flutter na Androidzie. Serwer zwraca m.in. przepisy pozyskane przez narzędzie LLM. Wybór zewnętrznego dostawcy danych żywieniowych jest osobnym zagadnieniem.

## 1. Format danych — przyjęte

- Serwer zwraca jeden ustalony format JSON niezależny od struktury odpowiedzi narzędzia LLM.
- Serwer przekształca i waliduje wynik narzędzia przed udostępnieniem go aplikacji.
- Zakres przepisu obejmuje składniki, ilości, instrukcje, czas, porcje lub masę dania, wartości odżywcze i link do źródła, o ile dane są dostępne i dopuszczone do użycia zgodnie z decyzjami dotyczącymi źródła.
- Brakujące informacje mają wartość `null` i jawne oznaczenie braków. Brak nie jest zerem; nie odrzucamy przepisu wyłącznie dlatego, że ma niepełne informacje.
- Nazwy pól, typy i przykłady opisuje kontrakt API. Maszynowa specyfikacja OpenAPI i testy zgodności są produktami zadania T-05, nie kolejną decyzją o formacie danych.

## 2. Przebieg wyszukiwania — przyjęte

- Serwer tworzy zadanie wyszukiwania i od razu zwraca jego identyfikator.
- Aplikacja sprawdza stan krótkimi zapytaniami do serwera.
- Po chwilowej utracie połączenia aplikacja odczytuje stan tego samego zadania, zamiast ponownie uruchamiać LLM.
- Opuszczenie ekranu lub utrata sieci nie anuluje zadania na serwerze.
- Przycisk „Anuluj” wysyła wyraźne żądanie przerwania; aplikacja potwierdza anulowanie dopiero po odpowiedzi serwera. Brak sieci nie jest potwierdzeniem anulowania.
- Maksymalny czas jednego zadania na serwerze wynosi 5 minut. Jest to konfigurowalny parametr startowy, wymagający późniejszego pomiaru.
- Aplikacja odpytuje co 2 sekundy przez pierwsze 20 sekund, następnie co 5 sekund. Odpytywanie ustaje, gdy aplikacja przechodzi w tło; samo zadanie nadal działa.
- Po przekroczeniu limitu czasu serwer kończy zadanie wynikiem częściowym albo błędem, zależnie od dostępnych wyników.
- Serwer przechowuje status zakończonego zadania i odnośniki do wyników przez 30 dni. Usunięcie zadania nie usuwa przepisów potrzebnych do planu lub dziennika ani migawek zapisanych wpisów.

## 3. Znaczenie wyników i błędów — przyjęte

- Prawidłowo zakończone wyszukiwanie bez trafień oznacza brak wyników, nie błąd.
- Gdy część wyszukiwania zawiedzie, ale dostępne są wyniki, aplikacja pokazuje je wraz z ostrzeżeniem o ograniczeniach.
- Gdy awaria uniemożliwia uzyskanie wyników, aplikacja pokazuje błąd z możliwością ponowienia.
- Błąd części integracji nie przerywa automatycznie całego wyszukiwania. Nie tworzymy danych zastępczych.

## 4. Sesja użytkownika — przyjęte

- Odpowiedź właściciela: „Bez wylogowywania”. Interpretacja przedstawiona w rozmowie: brak automatycznego wylogowania wyłącznie z powodu upływu czasu.
- Odrzucono proponowany stały limit 30 dni od logowania. Sesja odnawia się bez takiego limitu.
- Krótki czas ważności tokenu dostępu nie oznacza zakończenia sesji; klient odnawia dostęp automatycznie. Szczegóły techniczne zostaną opisane w kontrakcie.
- Brak sieci nie wylogowuje użytkownika. Ręczne wylogowanie pozostaje dostępne; odwołana przez serwer sesja wymaga ponownego logowania.
- Doprecyzowanie z 29 listopada 2026 (ADR-018): po potwierdzonym odwołaniu sesji aplikacja blokuje odczyt i edycję danych oraz synchronizację do ponownego zalogowania. Dane i niewysłane zmiany pozostają zachowane, przypisane do dotychczasowego konta; logowanie do innego konta nie uprawnia do ich udostępnienia lub wysłania. Sam brak sieci i zwykłe wygaśnięcie tokenu dostępu nie oznaczają odwołania sesji.
- Nie oznacza to usunięcia funkcji wylogowania ani obowiązku akceptowania przez serwer odwołanych poświadczeń.

> Uzupełnienie zasad konta z 29 listopada 2026 (ADR-016–018): przejście na Firebase zachowuje istniejące konta i ich dane; nowa rejestracja emailem i hasłem wymaga potwierdzenia emaila przed dostępem do funkcji; połączenie logowania Google z istniejącym kontem wymaga potwierdzenia dostępu do tego konta. Dotychczasowi użytkownicy hasłowi mogą jednorazowo ustawić nowe hasło przez link email przy migracji. W MVP aplikacja udostępnia żądanie trwałego usunięcia konta wraz z profilem, planami i dziennikiem wyłącznie online, bez kolejkowania żądania offline. Szczegóły potwierdzenia, przebiegu usuwania i retencji pozostają otwarte. Uzupełnienie nie zmienia przyjętej trwałości sesji ani zakresu offline CRUD profilu, planu i dziennika.

## 5. Cache i zakres offline — przyjęte

- Wybrano odczyt i zmiany offline, synchronizowane po odzyskaniu połączenia.
- Odrzucono wariant ograniczający offline do samego odczytu.
- Wymagana jest trwała lokalna kolejka operacji i obsługa konfliktów. Lokalny zapis nie oznacza potwierdzenia operacji przez serwer.
- Na telefonie przechowujemy profil, wszystkie pobrane wpisy planu i dziennika, ostatnie wyniki wyszukiwania i otwarte szczegóły przepisów.
- Pobrane dane profilu, planu i dziennika są przechowywane do wylogowania i dostępne z zastrzeżeniem blokady po odwołaniu sesji (ADR-018). Podręczne wyniki i przepisy można usuwać po 30 dniach, jeżeli nie są potrzebne do wpisów planu lub dziennika ani niewysłanych operacji. Jest to zakres lokalnej pamięci podręcznej; nie rozstrzyga retencji danych na serwerze ani uprawnień do treści źródłowych.
- Nowe wyszukiwanie przez LLM wymaga połączenia; offline można przeglądać wcześniej pobrane wyniki i przepisy.
- Przy ręcznym wylogowaniu z niewysłanymi zmianami aplikacja pokazuje ich liczbę i oferuje: synchronizację teraz, powrót do aplikacji albo wylogowanie z jawnym usunięciem zmian. Bez wyboru użytkownika niewysłane zmiany nie są kasowane. Gdy synchronizacja jest niemożliwa lub nieudana, nie traktujemy jej jako zakończonej i nie usuwamy zmian.

## 6. Ponowienia i konflikty zapisów — przyjęte

- Przy konflikcie tego samego profilu lub wpisu użytkownik wybiera wersję.
- Aplikacja zachowuje niewysłane zmiany i pobiera aktualną wersję z serwera; nie nadpisuje jej automatycznie.
- Po zdalnym usunięciu użytkownik może zapisać ostatnią lokalną edycję planu lub dziennika jako nowy wpis. Oczekujące zapisy spożycia z usuniętego planu zostają powiązane z nowym planem lub zapisane samodzielnie, zależnie od decyzji o planie. Zachowują datę, ilość i wartości odżywcze.
- Odtworzenie usuniętego profilu oraz zastosowanie lokalnego celu do profilu utworzonego na drugim urządzeniu wymagają wyraźnego wyboru. Zmieniony w ten sposób cel obowiązuje od dnia decyzji.
- Konflikt blokuje synchronizację danego zasobu i operacji od niego zależnych, a pozostałe niezależne wpisy synchronizują się dalej.
- Przejściowe błędy odczytów i zabezpieczonych zapisów uruchamiają maksymalnie 3 próby łącznie, z odstępami 2 i 5 sekund.
- Po wyczerpaniu prób aplikacja pokazuje komunikat i przycisk „Ponów”. Niewysłane zmiany pozostają w kolejce; po odzyskaniu połączenia synchronizacja rusza ponownie.
- Stały identyfikator operacji zapobiega podwójnemu zapisowi przy ponowieniu, także gdy poprzednia odpowiedź zaginęła.
- Doprecyzowanie z 29 listopada 2026 (ADR-018): automatyczna synchronizacja MVP działa przy otwartej aplikacji — po uruchomieniu, powrocie na pierwszy plan i odzyskaniu połączenia w trakcie używania. Synchronizacja w tle i przy zamkniętej aplikacji nie jest wymagana. Odwołana sesja wstrzymuje synchronizację do ponownego zalogowania; oczekujące operacje pozostają w trwałej kolejce.
- Nie ponawiamy automatycznie błędnych danych ani konfliktów wersji.

## 7. Stany ładowania i zachowanie ekranów — przyjęte

- Pierwsze pobranie bez danych pokazuje stan ładowania.
- Odświeżanie zachowuje widoczne dane; błąd nie usuwa formularza ani niewysłanych zmian.
- Offline aplikacja pokazuje dane podręczne z datą synchronizacji, a brak cache oznacza komunikat „Brak danych na urządzeniu”.
- Lokalny zapis od razu aktualizuje widok i ma oznaczenie „Oczekuje na synchronizację”. Potwierdzony zapis serwerowy ma osobny stan.
- Wyszukiwanie pokazuje rzeczywisty stan zadania bez zmyślonego procentu postępu.

## 8. Aparat i OCR — uzupełnienie z 29 listopada 2026

- ADR-019 wymaga lokalnego odczytu etykiet bez internetu od pierwszego skanowania, bez wcześniejszego pobrania modułu. Użytkownik może skorzystać z aparatu albo wybrać zdjęcie z telefonu.
- Odczyt daje szkic do korekty i potwierdzenia. Po zatwierdzeniu zachowane są zatwierdzone dane, bez fotografii w aplikacji lub synchronizacji; kopia aplikacji jest usuwana, a oryginał w galerii pozostaje nienaruszony.
- Wybór silnika i próba jakości pozostają do weryfikacji. Reguły rachunku doprecyzowują ADR-020/023, a ADR-025 zachowuje ostatni lokalny szkic samych pól bez zdjęcia do zatwierdzenia, anulowania lub ręcznego wylogowania, także po restarcie.

## 9. Ilość produktu i bilans dnia — uzupełnienie z 29 listopada 2026

- ADR-020 dopuszcza wpisanie masy lub objętości opakowania i zjedzonej części; aplikacja oblicza ilość spożytą. Zachowuje podstawę rachunku oddzielnie od wartości odniesienia z etykiety.
- Dla kcal i każdego makroskładnika bilans dnia pokazuje sumę znanych wartości, a przy brakach oznaczenie „suma częściowa” i liczbę niepełnych wpisów. Brak jednej wielkości nie zmienia kompletności pozostałych. Gdy brak jakiejkolwiek znanej wartości, nie wyświetlamy wymyślonego zera.
- Dokładny model i format API tych danych wymagają uzgodnienia; dotychczasowy kontrakt i implementacja nie są dowodem realizacji nowych zasad.

## 10. Kryteria danych żywieniowych — uzupełnienie z 29 listopada 2026

- ADR-021 ustala budżet zewnętrznych danych żywieniowych na 0 zł miesięcznie i pierwszeństwo pokrycia polskich produktów opakowanych konkretnych marek przy wyborze źródła.
- Jednoznaczne dopasowania produktów stosujemy automatycznie; wątpliwe wymagają potwierdzenia użytkownika przed użyciem w rachunku. Brak potwierdzenia pozostawia brak danych, a nie cichy wybór produktu.
- Konkretny dostawca, zasady użycia/cache, limity, próba pokrycia i reguły identyfikacji wymagają dalszego sprawdzenia; nie są zatwierdzone samym przyjęciem kryteriów.

## 11. Brak produktu i sekcje wyszukiwania — uzupełnienie z 29 listopada 2026

- ADR-022 wymaga uzupełniania brakującego dokładnego produktu etykietą/OCR albo ręcznie, bez zastępowania inną marką lub podobnym produktem.
- Przy braku przepisów o potwierdzonym spełnieniu wszystkich kryteriów liczbowych pokazujemy oddzielną sekcję najbliższych propozycji z kryteriami niespełnionymi lub niemożliwymi do sprawdzenia; nie zmieniamy kryteriów po cichu.
- Rozpoznany alergen lub wykluczony produkt powoduje ukrycie przepisu w każdej sekcji wyników, także w najbliższych propozycjach. Niepełny skład nadal nie potwierdza zgodności ani bezpieczeństwa.

## 12. Masa gotowego dania i przeliczniki — uzupełnienie z 29 listopada 2026

- ADR-023 pozwala podać masę całego gotowego dania i masę zjedzonej części; ich stosunek określa udział w całkowitym wyliczeniu. Nie zastępujemy masy gotowego dania sumą mas surowych składników.
- Sztuki, łyżki i szklanki przeliczamy tylko przy zweryfikowanej podstawie dla konkretnego składnika i warunków miary. Pozostałe ilości wymagają uzupełnienia w g/ml.
- MVP nie koryguje strat obróbki: sumuje wartości użytych składników i rozdziela je według porcji lub masy, z oznaczeniem szacunku. Konkretne przeliczniki, formaty i precyzja nadal wymagają doboru i weryfikacji.

## 13. Historyczne cele i zapisany plan — uzupełnienie z 29 listopada 2026

- ADR-024 wymaga zachowania celu obowiązującego we wcześniejszych dniach; nowy cel działa od dnia zmiany. Synchronizacja zmiany utworzonej offline nie przesuwa tej daty na dzień wysłania.
- Nowy alergen lub wykluczenie nie usuwa niezgodnego wpisu dzisiejszego lub przyszłego planu. Zachowujemy wpis z wyraźnym ostrzeżeniem i możliwością zamiany lub usunięcia; historia spożycia pozostaje zachowana.
- Format historii celów, migracja nieznanych wartości historycznych i konkurencyjne zmiany wymagają uzgodnienia z modelem i API. Ostrzeżenie profilu nie jest konfliktem wersji synchronizacji.

## 14. Historia, backup i szkic OCR — uzupełnienie z 29 listopada 2026

- ADR-025 zachowuje historię planów, dziennika i celów aktywnego konta bez limitu wieku, do ręcznego usunięcia danych lub konta.
- Usunięte dane mogą pozostawać w niedostępnych dla użytkowników backupach maksymalnie 7 dni. Procedura odtworzenia musi respektować usunięcia i nie udostępniać ponownie skasowanych danych.
- Ostatni niezatwierdzony szkic OCR zachowuje lokalnie odczytane i poprawione pola bez zdjęcia, do zatwierdzenia, anulowania lub ręcznego wylogowania. Przetrwa restart i pozostaje odizolowany per konto; nie jest wpisem dziennika ani operacją synchronizacji.
- Narzędzia i próba backup/restore, czas zakończenia usuwania z aktywnego systemu oraz retencja logów i metadanych synchronizacji pozostają do doprecyzowania.

## 15. Środowisko i skala — uzupełnienie z 29 listopada 2026

- ADR-026 wskazuje emulator Androida jako obecne środowisko testów klienta oraz FastAPI i PostgreSQL lokalnie na komputerze dewelopera. Nie wskazano fizycznego telefonu ani nowej lokalizacji wdrożenia.
- Pierwszą wersję planujemy dla maksymalnie 10 użytkowników; testy mieszanej pracy API i obciążenia modelu są oddzielne. Parametry AVD, progi wydajności i wyniki pomiarów pozostają do zebrania.
- Adres API musi być konfigurowalny i osiągalny z klienta; kontekst localhost zależy od miejsca uruchomienia procesu. Sam opis środowiska nie jest dowodem udanego połączenia ani testu obciążenia.

## Dalsza praca

Decyzje odblokowały projektowanie modeli klienta i kontraktu. 16 listopada przygotowano model v0.1, a następnie na polecenie właściciela [OpenAPI v0.1.0](api/openapi.json) i [opis kontraktu](kontrakt-api.md). Nadal trzeba zbudować serwer, lokalną bazę i kolejkę oraz sprawdzić zgodność implementacji testami. Walidacja pliku OpenAPI nie jest takim dowodem. Osobnymi otwartymi zagadnieniami są m.in. dostawca danych żywieniowych, szczegółowe reguły obliczeń, OCR oraz warunki produkcyjnego użycia źródeł. Nie zostały rozstrzygnięte w rozmowie z 13 listopada.
