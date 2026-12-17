# Rejestr decyzji projektowych

> Status: żywy rejestr. Odróżnia ustalenia wynikające z [wymagań](wymagania_funkcjonalne_i_przypadki_uzycia.md) od decyzji, których nie podjęto. ADR-009–010 dokumentują wybory T-01 z 9 listopada 2026 r.; ADR-011 przegląd źródeł z 9 listopada; ADR-012 wybór AniaGotuje.pl z 13 listopada. ADR-013, ADR-108 i ADR-112 oraz część sesyjna ADR-106 odzwierciedlają [rozmowę o API i stanach aplikacji](ustalenia-api-i-stany.md) z 13 listopada 2026 r. Decyzja przyjęta nie oznacza gotowego kodu lub zaliczonego testu.

## Jak podejmować i zapisywać decyzje

Każda decyzja ma właściciela, datę, porównane warianty, kryteria, dowody z krótkiej próby, konsekwencje oraz termin przeglądu. Statusy: **przyjęta**, **otwarta**, **zastąpiona**. Dla decyzji otwartej zadanie implementacyjne może przygotować adapter lub eksperyment, lecz nie powinno wbudowywać niezweryfikowanego dostawcy w logikę domenową. Gdy wybór zapadnie, należy uaktualnić [architekturę](architektura.md), [kontrakt API](kontrakt-api.md), testy i plan wytwarzania.

Szablon nowego wpisu:

```text
ID i tytuł:
Status / data / właściciel:
Problem i ograniczenia z RF:
Warianty:
Kryteria i dowody (próba, pomiar, licencja, koszt):
Decyzja i uzasadnienie:
Konsekwencje, ryzyka, zadania następcze:
Data przeglądu:
```

## Ustalenia przyjęte na podstawie wymagań

| ID | Ustalenie | Podstawa | Konsekwencja |
| --- | --- | --- | --- |
| ADR-001 | Klient mobilny powstaje we Flutterze; repozytorium ma startowy projekt w `app/`. | [Wymagania zaliczeniowe](wymagania.md), istniejący `app/pubspec.yaml` | Ekran licznika w `app/lib/main.dart` jest szablonem do zastąpienia. |
| ADR-002 | Własny serwer i własna baza przechowują konta, profile, plany i dzienniki; dla trzech ostatnich jest pełny CRUD. | RF-M01–M03, RF-M16–M19 | Serwer egzekwuje własność zasobów. |
| ADR-003 | Plan i dziennik są oddzielne; plan nie potwierdza spożycia. | RF-M16–M17, PU-M04–M05 | Osobne encje i sumy. |
| ADR-004 | Wartości kcal i makro są obliczane z ilości składników i zewnętrznej bazy żywieniowej. Braki są jawne. | RF-M10–M12 | AI nie dostarcza „gotowych” liczb bez podstawy. |
| ADR-005 | Przepisy pochodzą z publicznych stron dostępnych bez płatnego planu API z przepisami; przy wyniku widać link i zmiany. | RF-M05–M09 | Potrzebny przegląd źródeł oraz ograniczeń użycia. |
| ADR-006 | Operator przy starcie serwera wybiera OpenAI API albo LM Studio. Błędna konfiguracja daje błąd, bez automatycznego przełączenia. | RF-M21 | Jeden adapter domenowy i walidacja konfiguracji. |
| ADR-007 | OCR etykiety daje szkic do korekty; zapis następuje po potwierdzeniu użytkownika. | RF-M18 | Aparat jest sensorem MVP, a obraz nie tworzy automatycznie wpisu. |
| ADR-008 | Rozpoznany alergen/wykluczenie eliminuje oznaczenie zgodności; brak danych nie potwierdza bezpieczeństwa. | RF-M14 | Wynik ma stan niezweryfikowany. |
| ADR-009 | Backend MVP: Python z FastAPI; własna baza danych: PostgreSQL; wdrożenie serwera i bazy on-premise. | Wybór właściciela projektu w ramach T-01, 9 listopada 2026 | Serwer i PostgreSQL działają w środowisku zarządzanym przez zespół; przygotować instrukcję lokalnego uruchomienia, konfigurację bez sekretów, migracje, backup i odtworzenie. Szczegóły systemu operacyjnego, kontenerów i lokalizacji wdrożenia pozostają do ustalenia. |
| ADR-010 | Pierwszą platformą mobilną MVP jest Android; klient pozostaje we Flutterze. | Wybór właściciela projektu w ramach T-01, 9 listopada 2026 | CI, konfiguracja aparatu/OCR, testy, instalator i demonstracja skupiają się na Androidzie; inne platformy nie są kryterium odbioru MVP. |
| ADR-011 | Źródła do prototypowej ekstrakcji: `centrumrespo.pl`, `przepisy.pl`, `kwestiasmaku.com` i `zdrowe-odzywianie-przepisy.blogspot.com`. Scraping HTML jest technicznie wykonalny dla publicznych stron z przepisami, ale wolno utrwalać domyślnie tylko URL, tytuł i niezbędne metadane. Pełne teksty przepisów i obrazy wymagają uprzedniej licencji/zgody; do tego czasu treści źródłowe prezentujemy przez link. | Przegląd stron, przykładów HTML, regulaminów/oznaczeń praw autorskich i `robots.txt` 9 listopada 2026; wybór właściciela projektu w ramach T-02. `robots.txt` nie udało się odczytać w tej weryfikacji i wymaga sprawdzenia bezpośrednio przed implementacją/uruchomieniem. | Zastosować allowlistę domen, sprawdzać warunki i `robots.txt` przed każdym źródłem, pobierać z limitem i identyfikacją klienta. Nie kopiować ani hostować zdjęć; nie przechowywać pełnych instrukcji. Dla analizy obliczeniowej utrwalać tylko pola niezbędne i krótkotrwałe po potwierdzeniu podstawy prawnej; w innym przypadku wymagać licencji/zgody lub pominąć źródło. Okresowo ponawiać przegląd praw i struktury. |
| ADR-012 | Podstawowym źródłem danych o przepisach jest [AniaGotuje.pl](https://aniagotuje.pl/). Pozostałe domeny z ADR-011 pozostają kandydatami uzupełniającymi. | Przyjęta 13 listopada 2026; właściciel: właściciel projektu. Wybór po porównaniu bezpłatnych serwisów i przeglądzie przykładowego przepisu. | W pierwszej kolejności przygotować adapter i próbki ekstrakcji dla `aniagotuje.pl`; zakres danych obejmuje dostępne składniki, ilości, instrukcje, czasy, porcje lub masę dania oraz wartości odżywcze z jednostką odniesienia. Nadal obowiązują zasady użycia z ADR-011 i otwarty ADR-103; wybór zewnętrznej bazy żywieniowej pozostaje w ADR-104. |

### ADR-012 — AniaGotuje.pl jako podstawowe źródło przepisów

- **Status / data / właściciel:** przyjęta / 13 listopada 2026 / właściciel projektu.
- **Problem i ograniczenia:** RF-M05–M09 wymagają publicznych przepisów z widocznym źródłem. Potrzebne są możliwie szczegółowe dane bez płatnego planu API z przepisami.
- **Porównane warianty:** AniaGotuje, Kuchnia Lidla, Moje Wypieki, Kwestia Smaku, RecipeTin Eats, Serious Eats, Budget Bytes, Sally’s Baking, King Arthur Baking i The Woks of Life; wcześniejszą listę kandydatów dokumentuje ADR-011.
- **Kryteria i dowody:** bezpłatny dostęp do treści przepisu, język polski, gramatury, opis etapów, czasy, informacje o porcji lub masie dania i wartości odżywcze. W przeglądzie serwisów w rozmowie projektowej sprawdzono m.in. [lazanię](https://aniagotuje.pl/przepis/lazania): zawiera składniki z ilościami, instrukcje ze zdjęciami pomocniczymi, czas przygotowania i pieczenia, wymiary formy, tryb piekarnika, masę gotowego dania oraz kcal i makroskładniki na 100 g. Przegląd treści nie jest testem adaptera ani potwierdzeniem warunków automatycznego pobierania i retencji.
- **Decyzja i uzasadnienie:** przyjmujemy `aniagotuje.pl` jako podstawowe źródło danych o przepisach ze względu na szczegółowość opisów, polskie nazwy składników i dostępność danych ilościowych. Pozostałe źródła mają rolę uzupełniającą.
- **Konsekwencje i zadania następcze:** w T-02 i T-14 priorytet otrzymuje adapter AniaGotuje. Brakujące pola pozostają jawnie nieznane; masa całego dania nie jest liczbą porcji, a wartości na 100 g nie są wartościami na porcję. Wartości deklarowane przez portal zachowują źródło i podstawę odniesienia; obliczenia dla składników i zmienionych przepisów nadal realizują ADR-004 oraz osobna baza żywieniowa wybierana w ADR-104. Zasady retencji tekstu i obrazów z ADR-011 oraz weryfikacja z ADR-103 pozostają obowiązujące.
- **Termin przeglądu:** przed implementacją adaptera i uruchomieniem pobierania; ponownie po zmianie struktury strony lub warunków użycia.

### Próbka weryfikacyjna T-02 (9 listopada 2026, ADR-011)

| Domena | Przykład HTML i pola widoczne w treści | Warunki/oznaczenia sprawdzone | Wniosek |
| --- | --- | --- | --- |
| `centrumrespo.pl` | [Kaszotto z kurczakiem i warzywami](https://centrumrespo.pl/przepisy/kaszotto-kurczakiem-warzywami/): składniki z gramaturą, wartości na porcję, instrukcje, czas, obrazy. | Regulamin stwierdza, że treści serwisu i materiały mogą należeć do RESPO lub podmiotów trzecich i podlegają prawu autorskiemu; samo przeglądanie publiczne nie stanowi licencji na kopiowanie. | Parsowalne; zdjęcia i pełny przepis wyłączyć z pobierania/retencji do czasu licencji lub zgody. |
| `przepisy.pl` | [Danie pełne warzyw i tofu](https://www.przepisy.pl/przepis/danie-pelne-warzyw-i-tofu): składniki i karta przepisu; serwis opisuje też fotografie, instrukcje i multimedia. | Regulamin wiąże licencję Unilever z pracami wgranymi przez użytkowników na potrzeby portalu; nie daje licencji naszej aplikacji do kopiowania innych treści. | Parsowalne; brak potwierdzonej licencji dla aplikacji. Zachować link/metadane; treści i zdjęcia dopiero po zgodzie. |
| `kwestiasmaku.com` | [Sernik dyniowy](https://www.kwestiasmaku.com/przepis/sernik-dyniowy-nowy): składniki, instrukcje i fotografia. | Stopka strony wprost informuje „Kopiowanie i rozpowszechnianie bez zgody [...] zabronione”. | Parsowalne, lecz pełne scrapowanie/archiwizacja i zdjęcia wymagają zgody; bez zgody tylko link i minimalne metadane. |
| `zdrowe-odzywianie-przepisy.blogspot.com` | [Odmień swoje kanapki – zrób pastę!](https://zdrowe-odzywianie-przepisy.blogspot.com/2014/02/odmien-swoje-kanapki-zrob-paste.html): składniki, instrukcje, wartości żywieniowe; strona ma również obrazy. | Nie odnaleziono jawnej licencji ani warunków przyznających prawa do dalszego użycia; brak widocznej zgody nie jest licencją. `robots.txt` wymaga ponownej kontroli bezpośredniej. | Parsowalne, ale utrwalanie/wyświetlanie skopiowanej treści i zdjęć wymaga zgody lub potwierdzonej podstawy prawnej; do tego czasu tylko link/metadane. |

## Decyzje przyjęte w rozmowie o API (13 listopada 2026)

| ID | Status / właściciel | Decyzja i konsekwencje |
| --- | --- | --- |
| ADR-013 | Przyjęta / właściciel projektu | Serwer normalizuje i waliduje dane narzędzia LLM do stałego JSON. Braki pozostają `null`. Wyniki częściowe mają ostrzeżenia, brak trafień różni się od awarii. Odświeżanie zachowuje dane, lokalny zapis od razu zmienia widok z oznaczeniem oczekiwania na synchronizację, a błąd nie kasuje formularza. |
| ADR-106 — sesje | Przyjęta w tym zakresie / właściciel projektu | Brak automatycznego wylogowania po upływie czasu. Token dostępu odnawia się automatycznie, bez stałego limitu sesji 7/30 dni. Utrata sieci nie wylogowuje. Ręczne wylogowanie i odwołanie sesji pozostają obsługiwane. Kwestie rejestracji i łączenia kont poniżej pozostają otwarte. |
| ADR-108 | Przyjęta / właściciel projektu | CRUD profilu, planu i dziennika offline, trwała kolejka operacji i synchronizacja po odzyskaniu sieci. Cache obejmuje również ostatnie wyniki i otwarte przepisy. Konflikt rozstrzyga użytkownik; pozostałe niezależne operacje są wysyłane dalej. Niewysłanych zmian nie kasujemy bez wyboru przy wylogowaniu. |
| ADR-112 | Przyjęta — zasady kontraktu / właściciel projektu | REST/JSON `/v1`, stałe DTO i wspólny format błędów. Wyszukiwanie: `202 + search_id`, odpytywanie co 2 s przez pierwsze 20 s, potem co 5 s; limit zadania 5 minut. Wyjście z ekranu nie anuluje; anulowanie wymaga potwierdzenia serwera. Historia zakończonych zadań: 30 dni. Mutacje są idempotentne i kontrolują wersję; 3 próby łącznie, odstępy 2 i 5 s. OpenAPI i testy zgodności pozostają produktami T-05. |

- **Porównane warianty:** stały lub zależny od LLM JSON, odrzucanie niepełnych przepisów, jedno długie żądanie lub zadanie asynchroniczne, różne zasady anulowania, limity 1/3/5 minut, sesja 7/30 dni lub bez automatycznego wylogowania, offline tylko do odczytu lub także do zapisu, ręczne i automatyczne rozstrzyganie konfliktów, ponowienia samych odczytów lub także zabezpieczonych zapisów, różne okresy retencji zadań.
- **Podstawa i dowód:** odpowiedzi właściciela zapisane w [ustaleniach](ustalenia-api-i-stany.md). Są dowodem decyzji produktowych, a nie próbą techniczną. Nie wykonano jeszcze pomiaru czasu ani implementacji synchronizacji.
- **Retencja lokalna:** profil i pobrane wpisy pozostają do wylogowania. Podręczne przepisy i wyniki można usuwać po 30 dniach, jeśli nie są potrzebne do wpisów lub operacji. Nie zmienia to zasad źródeł ani retencji danych rzeczywistych z ADR-111.
- **Zadania następcze:** T-04 utrwala sesje i synchronizację, T-05 dostarcza schematy i OpenAPI, T-08/T-11 sesję klient–serwer, T-10 stany widoków, T-17 zadania wyszukiwania, T-23 bazę lokalną i kolejkę. Aktualizacji wymagają plany testów; ich przypadki nadal mają status planowany.
- **Termin przeglądu:** przy pierwszym działającym przepływie klient–serwer, po pomiarach i przed odbiorem MVP; ponownie po zmianie zasad synchronizacji lub kontraktu.

## ADR-014 — najpierw model danych, następnie OpenAPI

- **Status / data / właściciel:** przyjęta / 16 listopada 2026 / właściciel projektu.
- **Problem:** zbyt wczesne doprecyzowanie formatów HTTP może utrwalić nieprzejrzane relacje i braki modelu domenowego. Potrzebny jest najpierw wspólny opis danych aplikacji.
- **Warianty:** równoległe rozpisywanie modelu i szczegółowego OpenAPI albo wstępny model z przeglądem przed specyfikacją transportu.
- **Decyzja i podstawa:** zgodnie ze wskazaniem właściciela najpierw opracowujemy model danych przynajmniej w wersji wstępnej, a następnie formaty komunikacji i OpenAPI. Przyjęte 13 listopada reguły zachowania aplikacji pozostają podstawą modelu.
- **Produkt:** [model v0.1](model-danych.md): encje i obiekty wartości, typy, relacje, własność danych, historia szacunków, odrębne migawki planu/dziennika oraz kolejka i znaczniki usunięcia dla offline.
- **Konsekwencje:** T-05 ma następujące etapy: model → przegląd → mapowanie na bazę i klasy domenowe → DTO/kontrakt → OpenAPI. Wstępny model nie wymaga wyboru konkretnego API żywieniowego, ORM ani uruchomienia serwera. Szczegóły fizyczne oraz kontrakt mogą później rozwijać model iteracyjnie.
- **Dowód i ograniczenia:** polecenie właściciela i przygotowany dokument. v0.1 jest propozycją do przeglądu; nie oznacza zatwierdzenia wszystkich nowych pól i stanów technicznych, wykonania migracji ani zaliczenia testów bazy.
- **Termin przeglądu:** przed utrwaleniem schematu bazy i przygotowaniem maszynowego OpenAPI.

## ADR-015 — kontrakt v0.1.0 na podstawie modelu v0.1

- **Status / data / właściciel:** przyjęta / 16 listopada 2026 / właściciel projektu.
- **Podstawa:** po przygotowaniu modelu właściciel polecił przejść do kontraktu. To upoważnia do doprecyzowania komunikacji na tej podstawie, bez oczekiwania na fizyczną migrację bazy.
- **Produkt:** [OpenAPI 3.1.0, kontrakt v0.1.0](api/openapi.json), [opis reguł](kontrakt-api.md), przykłady i [walidacja](api/README.md).
- **Warianty i decyzje techniczne:** osobne DTO od encji bazy, `version` w PATCH i query DELETE, UUID operacji w `Idempotency-Key`, minimalne potwierdzenie zastosowania operacji, pełna migawka/przyrost zmian z kursorem i znacznikami usunięcia. Stronicowanie samych widoków dnia nie wystarcza do pewnego wykrywania usunięć na innych urządzeniach.
- **Doprecyzowanie modelu:** `AccountChange` utrwala porządek zmian konta, a osobny token odwołania sesji umożliwia odwołanie po wylogowaniu offline bez zachowywania tokenu logowania. Wpis dziennika ma własną nazwę. Dopasowanie produktu tworzy szacunek, natomiast zmiana ilości składnika tworzy wersję przepisu.
- **Zakres i ograniczenia:** serwerowe OCR jest opcjonalne i ogłaszane przez capabilities; wybór OCR i dostawców nie jest zamknięty. Polityki konta/retencji nadal wymagają odpowiednich ADR. Nie utworzono backendu ani nie dowiedziono jego transakcji/autoryzacji.
- **Dowód:** walidacja standardu, definicji, odwołań, przykładów i przypadków formatów danych. Przyszłe testy implementacji muszą wykazać opisane gwarancje.
- **Termin przeglądu:** przy implementacji pierwszego przepływu klient–serwer i każdej zmianie schematu danych.

## ADR-016 — zachowanie kont, weryfikacja email i łączenie metod logowania

- **Status / data / właściciel:** przyjęta w zakresie poniższych zasad / 29 listopada 2026 / właściciel projektu, runda 1 rozmowy interaktywnej.
- **Problem:** planowane przejście na Firebase Authentication musi zachować istniejące konta oraz ich dane i określać warunki dostępu oraz łączenia logowania hasłem z Google.
- **Porównane warianty:** rozpoczęcie od pustej bazy albo zachowanie kont; dostęp przed weryfikacją email albo po niej; połączenie metod po potwierdzeniu dostępu do istniejącego konta albo zablokowanie drugiej metody w MVP.
- **Decyzje właściciela:**
  1. Zachowujemy obecne konta i wszystkie przypisane im dane. Migracja nie może polegać na wyczyszczeniu bazy lub utworzeniu pustego konta zamiast dotychczasowego.
  2. Użytkownik rejestrujący się emailem i hasłem uzyskuje dostęp do funkcji aplikacji po potwierdzeniu adresu email.
  3. Gdy logowanie Google dotyczy adresu istniejącego konta, aplikacja umożliwia połączenie metod dopiero po potwierdzeniu dostępu do tego konta. Sama zgodność adresu email nie upoważnia do połączenia.
- **Konsekwencje dla implementacji:** potrzebne jest powiązanie tożsamości Firebase z istniejącym kontem i jego zasobami, egzekwowanie weryfikacji email po stronie API oraz przepływ potwierdzenia i połączenia metod bez rozdzielania danych między dwa konta. Ekran oczekiwania na weryfikację musi umożliwiać dokończenie tego procesu.
- **Dalsze ustalenia:** runda 2 rozstrzygnęła dopuszczalność jednorazowego ustawienia nowego hasła przy migracji i obecność usuwania konta w MVP (ADR-017). Otwarte pozostają szczegóły pierwszego logowania i weryfikacji dotychczasowych adresów, kontrakt tokenów Firebase z własnym API, odzyskiwanie dostępu oraz szczegóły usuwania i retencji.
- **Kryteria przyszłej weryfikacji:** dotychczasowy użytkownik po migracji widzi ten sam profil, plany i dzienniki; nowy użytkownik hasłowy bez potwierdzonego emaila nie uzyskuje dostępu przez API; połączenie metod wymaga potwierdzenia dostępu i zachowuje jedno konto z jego danymi; nieudane łączenie nie zmienia przypisania danych.
- **Dowód i ograniczenia:** trzy odpowiedzi właściciela w rozmowie. To decyzje produktowe, a nie wykonana migracja, implementacja Firebase ani wynik testów.
- **Termin przeglądu:** przy ustaleniu migracji i kontraktu uwierzytelniania, przed zmianą istniejących kont.

## ADR-017 — ustawienie hasła przy migracji i usuwanie konta w MVP

- **Status / data / właściciel:** przyjęta w zakresie poniższych zasad / 29 listopada 2026 / właściciel projektu, runda 2 rozmowy interaktywnej.
- **Problem:** zachowanie danych istniejących kont przy przejściu na Firebase nie określa jeszcze sposobu migracji haseł. Trzeba też ustalić dostępność usuwania konta dla użytkownika.
- **Porównane warianty:** jednorazowe ustawienie nowego hasła przez link email albo wymagane zachowanie dotychczasowego hasła; samodzielne żądanie usunięcia konta w aplikacji albo wyłącznie zgłoszenie administratorowi w MVP.
- **Decyzje właściciela:**
  1. Dopuszczalne jest jednorazowe ustawienie nowego hasła przez dotychczasowych użytkowników hasłowych za pomocą linku email podczas przejścia na Firebase. Nie wymaga się zachowania dotychczasowego hasła. Nadal zachowujemy istniejące konta i ich dane zgodnie z ADR-016.
  2. Już w MVP użytkownik może samodzielnie zażądać w aplikacji trwałego usunięcia konta wraz z profilem, planami i dziennikiem. Wymaganie RF-M22 rozszerza dotychczasowy zakres konta.
- **Konsekwencje dla implementacji:** przepływ migracji musi przywrócić dostęp do tego samego konta i jego danych po ustawieniu hasła. Usuwanie musi objąć tożsamość Firebase i dane konta we własnym backendzie; usunięcie samego profilu lub tożsamości Firebase nie spełnia wymagania. Proces musi mieć rozpoznawalny wynik i umożliwiać dokończenie po częściowej awarii bez przywracania konta ze starej kolejki zmian.
- **Dalsze ustalenia i otwarte szczegóły:** ADR-018 rozstrzyga, że usunięcie konta wymaga połączenia i nie trafia do kolejki offline. Otwarte pozostają ponowne potwierdzenie tożsamości, niewysłane operacje i pozostałe urządzenia; czas realizacji, usuwanie danych z kopii zapasowych, retencja logów i los powiązanych wariantów przepisów; szczegóły realizacji migracji i odzyskiwania dostępu.
- **Kryteria przyszłej weryfikacji:** po ustawieniu nowego hasła użytkownik uzyskuje dostęp do dotychczasowego profilu, planów i dziennika; żądanie usunięcia nie może dotyczyć cudzego konta; pomyślne zakończenie usuwania usuwa konto, profil, plan i dziennik z aktywnego systemu oraz uniemożliwia dalszą synchronizację pod usuniętą tożsamością; częściowa awaria nie jest prezentowana jako zakończone usunięcie.
- **Dowód i ograniczenia:** dwie odpowiedzi właściciela w rozmowie. Zapis nie wykonuje resetu hasła, migracji ani usuwania jakichkolwiek danych; testy pozostają do implementacji.
- **Termin przeglądu:** przy projektowaniu migracji, usuwania i synchronizacji, przed użyciem na istniejących kontach.

## ADR-018 — odwołana sesja, synchronizacja na pierwszym planie i usuwanie online

- **Status / data / właściciel:** przyjęta / 29 listopada 2026 / właściciel projektu, runda 3 rozmowy interaktywnej.
- **Problem:** zasady offline wymagają rozróżnienia braku sieci od potwierdzonego odwołania sesji, określenia momentu synchronizacji oraz zakresu usuwania całego konta bez połączenia.
- **Porównane warianty:** blokada dostępu albo dalsza praca lokalna po odwołaniu sesji; synchronizacja przy otwartej aplikacji albo także w tle; usuwanie konta wyłącznie online albo zapamiętanie zamiaru offline.
- **Decyzje właściciela:**
  1. Gdy aplikacja dowie się, że serwer odwołał sesję, blokuje dostęp do danych do ponownego zalogowania. Zachowuje dane i niewysłane zmiany. Nie jest to ręczne wylogowanie ani zgoda na skasowanie kolejki; sam brak internetu i zwykłe wygaśnięcie tokenu dostępu nie uruchamiają tej blokady.
  2. W MVP automatyczna synchronizacja działa, gdy aplikacja jest otwarta: po jej uruchomieniu, powrocie na pierwszy plan oraz odzyskaniu połączenia podczas używania. Nie wymaga się synchronizacji w tle ani przy zamkniętej aplikacji. Kolejka pozostaje trwała do kolejnej możliwości synchronizacji.
  3. Usunięcie całego konta wymaga połączenia z serwerem. Aplikacja nie kolejkuje takiego żądania offline i nie wykonuje go później automatycznie. Nie zmienia to przyjętego offline CRUD profilu, planu i dziennika.
- **Konsekwencje dla implementacji:** potrzebny jest osobny stan sesji odwołanej z blokadą widoków, edycji i synchronizacji oraz zachowaniem danych przypisanych do dotychczasowego konta; ponowne logowanie innym kontem nie może udostępniać ani wysyłać jego kolejki. Synchronizacja reaguje na uruchomienie, wznowienie i odzyskanie sieci w aktywnej aplikacji. Błąd sieci przy usuwaniu nie jest potwierdzeniem jego wykonania; odzyskiwanie wyniku żądania już wysłanego pozostaje osobnym zagadnieniem od zakazu tworzenia żądania offline.
- **Kryteria przyszłej weryfikacji:** potwierdzone odwołanie sesji blokuje dostęp, ale kolejka i dane przetrwają restart; ponowne zalogowanie do tego samego konta umożliwia wznowienie; utrata sieci nie jest traktowana jak odwołanie sesji; zmiany oczekujące po pobycie w tle synchronizują się po powrocie z połączeniem; wybranie usunięcia bez sieci nie tworzy operacji i nie usuwa konta ani danych.
- **Dowód i ograniczenia:** trzy odpowiedzi właściciela. Zapis określa zachowanie produktu; nie implementuje blokady, synchronizacji ani usuwania.
- **Termin przeglądu:** przy implementacji sesji, lokalnej bazy, kolejki i usuwania konta.

## ADR-019 — lokalne OCR od pierwszego użycia, brak retencji zdjęć i import z galerii

- **Status / data / właściciel:** przyjęta / 29 listopada 2026 / właściciel projektu, runda 4 rozmowy interaktywnej; doprecyzowuje ADR-007 i rozstrzyga produktowy zakres ADR-107.
- **Problem:** trzeba ustalić dostępność skanowania bez sieci, źródła obrazu oraz los fotografii po potwierdzeniu danych z etykiety.
- **Porównane warianty:** OCR offline od pierwszego użycia, po jednorazowym pobraniu modułu albo wyłącznie online; brak retencji zdjęcia, opcjonalne zachowanie na telefonie albo synchronizacja obrazu; sam aparat albo aparat i galeria.
- **Decyzje właściciela:**
  1. Odczytywanie etykiet działa bez internetu już od pierwszego skanowania, bez wcześniejszego przygotowania online.
  2. Po zatwierdzeniu odczytu aplikacja zachowuje zatwierdzone dane z etykiety, a nie zdjęcie. Dotyczy to kopii używanej przez aplikację, nie oryginału wybranego z galerii.
  3. Użytkownik może wykonać nowe zdjęcie aparatem albo wybrać istniejące zdjęcie z telefonu.
- **Konsekwencje dla implementacji:** OCR wykonuje się lokalnie, a niezbędny silnik i modele muszą być dostępne po instalacji bez pobierania przy pierwszym skanowaniu. Wybór konkretnego silnika wymaga próby technicznej i nie został narzucony odpowiedzią właściciela. Obraz służy do uzyskania szkicu; po zatwierdzeniu pozostają dane liczbowe, jednostka odniesienia i pochodzenie danych potrzebne do wpisu. Zdjęcie nie należy do synchronizowanego wpisu ani trwałego archiwum aplikacji; oryginał galerii pozostaje nienaruszony. Odczyt nadal wymaga korekty i potwierdzenia zgodnie z ADR-007.
- **Kryteria przyszłej weryfikacji:** na świeżej instalacji bez sieci da się wykonać pierwszy odczyt z aparatu i ze zdjęcia na telefonie; po korekcie zatwierdzone dane tworzą lokalny wpis i operację synchronizacji bez załącznika obrazu; kopia fotografii aplikacji nie jest zachowana po zatwierdzeniu, a oryginał w galerii pozostaje dostępny; błędny odczyt nie zapisuje się sam; odmowa dostępu lub nieczytelny obraz pozostawiają możliwość ręcznego wpisu.
- **Otwarte szczegóły:** dobór i licencja silnika OCR, jakość odczytu polskich tabel, obsługiwane układy i jednostki, pomiar czasu/pamięci/rozmiaru aplikacji oraz cykl życia tymczasowych danych przed zatwierdzeniem i po przerwaniu procesu. Zasady rachunku i kompletności pozostają w ADR-105.
- **Dowód i ograniczenia:** trzy odpowiedzi właściciela; nie są wynikiem testu OCR ani potwierdzeniem gotowej integracji aparatu.
- **Termin przeglądu:** przy wyborze silnika OCR i próbie na docelowym urządzeniu z czystą instalacją bez sieci.

## ADR-020 — część opakowania i częściowe sumy bilansu dnia

- **Status / data / właściciel:** przyjęta / 29 listopada 2026 / właściciel projektu, runda 5 rozmowy interaktywnej; doprecyzowuje ADR-105 oraz RF-M12/RF-M17/RF-M18.
- **Problem:** wpis z etykiety wymaga przeliczenia faktycznie spożytej ilości, a dzienny bilans musi pozostać użyteczny przy brakujących wartościach odżywczych.
- **Porównane warianty:** podawanie wyłącznie g/ml albo także części opakowania; prezentacja sum znanych wartości z oznaczeniem niepełności albo brak częściowej sumy.
- **Decyzje właściciela:**
  1. Użytkownik może podać masę lub objętość opakowania i zjedzoną część; aplikacja oblicza odpowiadającą jej ilość. Przykład: połowa opakowania 250 g daje 125 g.
  2. Dla kcal i każdego makroskładnika oddzielnie pokazujemy sumę znanych wartości. Niepełny wynik ma wyraźne oznaczenie „suma częściowa” oraz liczbę wpisów z brakami dotyczącymi tej wielkości. Brak białka nie zmienia kompletnej sumy kcal w sumę częściową.
- **Reguły wynikające z przyjętych zasad:** ilość zjedzona = ilość w opakowaniu × zjedzona część; dane odniesienia z etykiety pozostają odrębne od masy/objętości opakowania i ilości spożytej. Nie zgadujemy pojemności opakowania ani przelicznika g↔ml. Brakujące wartości pozostają nieznane i nie są zastępowane zerem; gdy żaden wpis nie dostarcza danej wartości, pokazujemy brak znanej sumy i liczbę braków, a nie 0. Znane zero nadal jest poprawną wartością. Liczbę braków liczymy po wpisach, osobno dla każdej wielkości, bez wielokrotnego liczenia jednego wpisu.
- **Konsekwencje dla implementacji:** formularz i model lokalny muszą zachować dane opakowania, wybraną część oraz wynikową ilość wraz z jednostką i podstawą przeliczenia, aby możliwa była późniejsza korekta bez zdjęcia. Podsumowanie dnia rozróżnia sumę znanych wartości, kompletność i liczbę niepełnych wpisów dla każdej wielkości. Częściowa suma nie może być przedstawiana jako pełny bilans ani potwierdzenie osiągnięcia celu. Model i kontrakt API wymagają uzgodnienia tych pól przed implementacją; nie zmieniamy po cichu znaczenia dotychczasowych pól sum.
- **Kryteria przyszłej weryfikacji:** połowa 250 g daje 125 g; przy etykiecie 100 kcal/100 g wynik wynosi 125 kcal; brak masy lub niezgodne jednostki nie tworzą wymyślonego wyniku. Dwa wpisy z kcal 100 i 200 oraz białkiem 10 g i brakiem białka dają pełne 300 kcal oraz częściowe 10 g białka z jednym niepełnym wpisem. Same braki nie dają zerowego spożycia; potwierdzone 0 nie jest brakiem.
- **Otwarte szczegóły:** techniczny format danych, sposób wprowadzania ułamka/procentu, precyzja i zaokrąglenia oraz pozostałe przeliczniki i reguły surowy/gotowany z ADR-105.
- **Dowód i ograniczenia:** dwie odpowiedzi właściciela; przykłady określają oczekiwany rachunek, nie są wykonanymi testami kodu.
- **Termin przeglądu:** przy uzgadnianiu modeli, kontraktu API i implementacji formularza oraz podsumowania dnia.

## ADR-021 — bezpłatne dane żywieniowe, polskie marki i automatyczne dopasowania

- **Status / data / właściciel:** przyjęta w zakresie kryteriów i zachowania / 29 listopada 2026 / właściciel projektu, runda 6 rozmowy interaktywnej; doprecyzowuje ADR-104 i RF-M10.
- **Problem:** wybór danych żywieniowych wymaga ustalenia kosztu, priorytetu pokrycia oraz zakresu automatyzacji dopasowania składników do produktów.
- **Porównane warianty:** budżet 0/50/100 zł miesięcznie; pierwszeństwo produktów ogólnych, polskich marek albo obu grup; automatyczne użycie jednoznacznych dopasowań albo ręczna akceptacja każdego wyniku.
- **Decyzje właściciela:**
  1. Budżet na zewnętrzną bazę produktów i wartości odżywczych wynosi 0 zł miesięcznie. Korzystamy wyłącznie z bezpłatnych źródeł danych żywieniowych.
  2. Przy wyborze źródła pierwszeństwo ma pokrycie polskich produktów opakowanych konkretnych marek, np. jogurtów, pieczywa i gotowych dań. Nie usuwa to wymagania danych dla składników przepisów.
  3. Jednoznaczne dopasowania można stosować automatycznie w obliczeniach. Wątpliwe dopasowania wymagają potwierdzenia użytkownika przed użyciem; nie są traktowane jak zatwierdzony produkt tylko dlatego, że istnieje kandydat.
- **Konsekwencje dla implementacji:** porównanie dostawców musi uwzględniać bezpłatny dostęp, warunki użycia i cache, limity oraz rzeczywiste polskie produkty markowe. Automatyczny wybór musi mieć możliwą do sprawdzenia podstawę identyfikacji produktu i wariantu; pojedynczy wynik wyszukiwania lub podobna nazwa same nie dowodzą jednoznaczności. Wątpliwy wynik ma stan wymagający potwierdzenia; do tego czasu zachowujemy brak wkładu i niepełność szacunku. Wybrane źródło, produkt i sposób wyboru pozostają widoczne oraz zachowane we wkładzie historycznego wyliczenia.
- **Kryteria przyszłej weryfikacji:** kandydat na dostawcę przechodzi próbę polskich produktów markowych oraz kontrolę limitów i zasad przechowywania; jednoznaczny produkt może wejść do rachunku bez dodatkowego kliknięcia; niejednoznaczna marka, odmiana lub stan surowy/gotowany wymaga potwierdzenia i nie tworzy cichego dopasowania; źródło i wybrany produkt są identyfikowalne.
- **Dalsze ustalenia i otwarte szczegóły:** ADR-022 rozstrzyga uzupełnienie brakującego dokładnego produktu etykietą/OCR lub ręcznie, bez zastępowania innym produktem. Otwarte pozostają konkretny dostawca lub zestaw bezpłatnych źródeł, jakość i pokrycie sprawdzone na próbie, licencja/cache oraz reguły dowodzące jednoznaczności. Nie zatwierdzono konkretnej usługi ani nie zweryfikowano jej oferty tą rozmową.
- **Dowód i ograniczenia:** trzy odpowiedzi właściciela; nie są testem integracji, pokrycia ani wiarygodności danych dostawcy.
- **Termin przeglądu:** przy wyborze i próbie dostawcy ADR-104 oraz implementacji dopasowania produktów.

## ADR-022 — brak dokładnego produktu, najbliższe propozycje i ukrywanie wykluczeń

- **Status / data / właściciel:** przyjęta / 29 listopada 2026 / właściciel projektu, runda 7 rozmowy interaktywnej; doprecyzowuje RF-M10/RF-M13–RF-M15 oraz ADR-109.
- **Problem:** trzeba określić zachowanie przy braku produktu konkretnej marki, braku pełnych dopasowań kryteriów liczbowych oraz rozpoznanym wykluczeniu z profilu.
- **Porównane warianty:** uzupełnienie etykietą/ręcznie albo zatwierdzone użycie podobnego produktu; sam brak trafień albo dodatkowa sekcja najbliższych propozycji; ukrywanie rozpoznanych wykluczeń albo osobna sekcja niezgodnych przepisów.
- **Decyzje właściciela:**
  1. Gdy nie ma dokładnego produktu wybranej marki, dane uzupełniamy z jego etykiety przez OCR albo ręcznie. Nie zastępujemy go innym produktem ani inną marką tylko w celu uzyskania wartości liczbowych.
  2. Jeżeli żaden przepis nie ma potwierdzonego spełnienia wszystkich kryteriów liczbowych, pokazujemy dodatkową, oddzielną sekcję najbliższych propozycji. Każda wskazuje konkretne kryteria niespełnione lub niemożliwe do sprawdzenia. Nie przedstawiamy tych propozycji jako pełnych dopasowań i nie zmieniamy po cichu kryteriów użytkownika.
  3. Przepisy z rozpoznanym alergenem lub produktem wykluczonym w profilu są całkowicie ukrywane w wynikach wyszukiwania. Nie pojawiają się także w sekcji najbliższych propozycji ani w dodatkowej sekcji niezgodnych przepisów.
- **Konsekwencje dla implementacji:** brak produktu prowadzi do lokalnego formularza etykiety lub ręcznego uzupełnienia, z zachowaniem źródła i braków do czasu zatwierdzenia. Wynik wyszukiwania musi odróżniać potwierdzone spełnienie kryteriów liczbowych od propozycji z odstępstwami lub brakami danych. Rozpoznane wykluczenie jest filtrem przed podziałem na sekcje i rankingiem; propozycje najbliższe nie obchodzą tego filtra. Niepełny skład nadal nie potwierdza zgodności ani bezpieczeństwa. Słownik wykluczeń, reguły rozpoznawania i aktualizacja oceny po zmianie profilu wymagają dalszego doprecyzowania.
- **Kryteria przyszłej weryfikacji:** brak marki A nie prowadzi do wpisania danych marki B; użytkownik może zatwierdzić dane z etykiety marki A. Przy braku potwierdzonych pełnych trafień kandydat przekraczający czas lub z nieznaną wartością kcal trafia tylko do oznaczonej sekcji najbliższych propozycji, z właściwym powodem. Kandydat z rozpoznanym wykluczeniem nie pojawia się w żadnej sekcji, nawet jeśli jest najbliższy pozostałym kryteriom; brak trafień po filtrowaniu pozostaje prawidłowym wynikiem.
- **Dalsze ustalenia i otwarte szczegóły:** ADR-024 określa zachowanie zapisanych posiłków po zmianie wykluczeń: wpis planu zostaje z ostrzeżeniem, bez automatycznego usunięcia; historia spożycia pozostaje zachowana. Otwarte są format grup i powodów w API, miara bliskości i limity tej sekcji oraz mapowanie synonimów/odmian wykluczeń. Weryfikacja automatycznego rozpoznawania nie została wykonana.
- **Dowód i ograniczenia:** trzy odpowiedzi właściciela; zapis nie wdraża filtrów ani nie dowodzi skuteczności wykrywania alergenów.
- **Termin przeglądu:** przy uzgodnieniu kontraktu wyszukiwania, dopasowania produktów i implementacji filtra profilu.

## ADR-023 — masa gotowego dania, miary domowe i brak korekt strat w MVP

- **Status / data / właściciel:** przyjęta / 29 listopada 2026 / właściciel projektu, runda 8 rozmowy interaktywnej; doprecyzowuje ADR-105 i RF-M07/RF-M11/RF-M17.
- **Problem:** porcje przepisu nie wystarczają do rozliczenia zważonego gotowego dania, a miary domowe i straty obróbki wymagają jawnych zasad rachunku.
- **Porównane warianty:** spożycie tylko w porcjach albo także według masy gotowego dania; obsługa zweryfikowanych miar domowych albo ręczne uzupełnianie wszystkich ilości w g/ml; korekty strat obróbki albo suma użytych składników oznaczona jako szacunek.
- **Decyzje właściciela:**
  1. Użytkownik może podać masę całego gotowego dania i masę zjedzonej części; aplikacja oblicza udział i odpowiadające mu wartości odżywcze. Przykład: 300 g z dania o masie 1200 g oznacza 1/4 wyliczenia dla całego dania.
  2. MVP przelicza sztuki, łyżki i szklanki tylko na podstawie zweryfikowanego przelicznika dla konkretnego składnika. Pozostałe ilości użytkownik uzupełnia w g/ml; bez tego zachowujemy brak i częściowy szacunek.
  3. MVP nie koryguje wyliczeń o straty podczas obróbki, np. odlany płyn lub tłuszcz. Sumujemy wartości użytych składników i rozdzielamy je według porcji lub masy gotowego dania; wynik pozostaje wyraźnie oznaczonym szacunkiem.
- **Reguły rachunku:** wartość spożyta = wyliczona wartość całego dania × masa spożyta / masa całego gotowego dania. Wymagana jest dodatnia, znana masa dania oraz zgodne jednostki. Nie utożsamiamy sumy mas surowych składników z masą gotowego dania i nie wyprowadzamy automatycznie uzysku po obróbce. Stan produktu surowy/gotowany pozostaje częścią jego tożsamości; brak korekt strat jest uproszczeniem rachunku, a nie dowodem braku strat.
- **Konsekwencje dla implementacji:** zachowujemy obie masy, podstawę całkowitego wyliczenia i wynikowy udział w prywatnych danych konkretnego przeliczenia/migawki; pomiar użytkownika nie nadpisuje współdzielonego przepisu. Przelicznik domowy zachowuje identyfikację składnika, warunki miary, źródło i wersję; nie przenosimy np. gramatury łyżki jednego składnika na inny bez podstawy. Dane o surowym i gotowym produkcie nie są zamieniane po cichu. Brak ilości lub przelicznika pozostaje widoczny zgodnie z ADR-020.
- **Kryteria przyszłej weryfikacji:** przy wyliczeniu 2000 kcal dla całego dania 1200 g, spożycie 300 g daje 500 kcal; brak masy gotowego dania nie prowadzi do użycia sumy mas surowych składników. Zweryfikowana miara danego składnika jest przeliczana z zachowaniem źródła, a nieznana wymaga uzupełnienia; ilość „do smaku” nie staje się zerem. Test rachunku MVP nie stosuje ukrytych współczynników strat i zachowuje oznaczenie szacunku.
- **Otwarte szczegóły:** katalog i źródła przeliczników, warunki miar i ich wersjonowanie, sposób zachowania masy konkretnego przygotowania, format DTO, precyzja i zaokrąglanie. Nie wybrano tabeli przeliczników ani nie potwierdzono jakości jej danych.
- **Dowód i ograniczenia:** trzy odpowiedzi właściciela; przykłady definiują oczekiwania, nie są testami wdrożonego kalkulatora.
- **Termin przeglądu:** przy uzgadnianiu modelu i kontraktu rachunku, wyborze przeliczników oraz implementacji wpisu spożycia.

## ADR-024 — historyczne cele i niezgodność zapisanego planu po zmianie profilu

- **Status / data / właściciel:** przyjęta / 29 listopada 2026 / właściciel projektu, runda 9 rozmowy interaktywnej; doprecyzowuje RF-M03/RF-M16 i ADR-022.
- **Problem:** aktualizacja celu lub wykluczeń nie określa sama w sobie wpływu na ocenę wcześniejszych dni i już zapisany plan.
- **Porównane warianty:** wcześniejsze dni zachowują ówczesny cel albo są porównywane z aktualnym; niezgodny wpis planu pozostaje z ostrzeżeniem albo jest automatycznie usuwany z dzisiejszego i przyszłego planu.
- **Decyzje właściciela:**
  1. Wcześniejsze dni zachowują cel obowiązujący w danym dniu. Nowy cel obowiązuje od dnia zmiany; np. zmiana dziś z 2000 na 2200 kcal nie przelicza wcześniejszych bilansów względem 2200 kcal.
  2. Dodanie nowego alergenu lub wykluczenia nie usuwa automatycznie niezgodnego wpisu dzisiejszego lub przyszłego planu. Wpis pozostaje, otrzymuje wyraźne oznaczenie niezgodności i umożliwia zamianę lub usunięcie przez użytkownika. Historia spożycia pozostaje zachowana.
- **Konsekwencje dla implementacji:** model i API muszą zachować historyczne cele z dniem wejścia w życie, zamiast odczytywać bieżący cel profilu dla wszystkich dni. Dzień zmiany wynika z daty konta w momencie zmiany, także offline, a nie z późniejszego dnia synchronizacji. Dla nieznanego celu historycznego nie wymyślamy wartości. Ocena istniejącego planu reaguje na aktualne wykluczenia, zachowując sam wpis i jego migawkę. Ostrzeżenie o niezgodności z profilem jest odrębne od konfliktu wersji przy synchronizacji. Filtr ukrywający kandydatów wyszukiwania z ADR-022 nie usuwa zapisanych planów.
- **Kryteria przyszłej weryfikacji:** przy zmianie celu dnia D wcześniejsze dni nadal odwołują się do poprzedniego celu, a dzień D i kolejne do nowego; późniejsza synchronizacja nie przesuwa dnia obowiązywania. Nowe wykluczenie oznacza odpowiedni wpis planu bez jego usunięcia lub zmiany zapisanych wartości; użytkownik może samodzielnie zamienić/usunąć wpis. Wpisy dziennika i migawki spożycia nie są usuwane ani nadpisywane.
- **Otwarte szczegóły:** format i synchronizacja historii celów, rozstrzyganie konkurencyjnych zmian tego samego dnia, migracja dni bez znanego celu, odświeżanie ostrzeżeń i zachowanie historii celu po usunięciu bieżącego profilu. Nie zatwierdzono wstecznego ustawiania celu ani harmonogramu przyszłych zmian.
- **Dowód i ograniczenia:** dwie odpowiedzi właściciela; zapis nie wdraża historii celów ani ponownej oceny planu.
- **Termin przeglądu:** przy aktualizacji modelu, kontraktu profilu/podsumowań i implementacji stanu planu.

## ADR-025 — historia bez limitu wieku, backup do 7 dni i trwały szkic OCR

- **Status / data / właściciel:** przyjęta / 29 listopada 2026 / właściciel projektu, runda 10 rozmowy interaktywnej; doprecyzowuje ADR-111 i ADR-019.
- **Problem:** trzeba ustalić retencję historii aktywnego konta, maksymalny okres obecności usuniętych danych w backupach oraz zachowanie niezatwierdzonego odczytu po restarcie.
- **Porównane warianty:** historia do ręcznego usunięcia albo limit 12/24 miesięcy; backupy z usuniętymi danymi do 7/30 dni; wznowienie lokalnego szkicu pól OCR albo ponowny odczyt po zamknięciu formularza.
- **Decyzje właściciela:**
  1. Serwer przechowuje historię planów, dziennika i celów aktywnego konta do ręcznego usunięcia danych lub całego konta, bez automatycznego limitu wieku.
  2. Po usunięciu danych z aktywnego systemu mogą one pozostawać w niedostępnych dla użytkowników kopiach zapasowych maksymalnie 7 dni; rotacja kopii musi zapewniać ten limit.
  3. Ostatni niedokończony odczyt etykiety jest zachowywany lokalnie jako szkic odczytanych i poprawionych pól, bez zdjęcia. Przetrwa restart do zatwierdzenia, anulowania lub ręcznego wylogowania.
- **Konsekwencje dla implementacji:** historia użytkownika nie podlega automatycznemu czyszczeniu według wieku. Kopie i procedura odtworzenia muszą respektować usunięcia; odtworzenie starszego stanu nie może udostępnić ponownie usuniętych danych. Limit 7 dni dotyczy pozostałości w backupach, nie aktywnej historii ani osobno projektowanych potwierdzeń operacji i znaczników usunięcia. Szkic jest przypisany do konta i nie jest wpisem dziennika ani operacją synchronizacji; po odwołaniu sesji pozostaje zachowany, ale zablokowany zgodnie z ADR-018. Wznowienie nie wymaga przechowania obrazu; oryginał galerii pozostaje nienaruszony. Zatwierdzenie trwale zapisuje dane wpisu zgodnie z zasadami offline i kończy szkic, a anulowanie lub ręczne wylogowanie go usuwa.
- **Kryteria przyszłej weryfikacji:** historia starsza niż 24 miesiące nadal jest dostępna na aktywnym koncie, jeśli nie została usunięta; inwentaryzacja i rotacja kopii wykazują brak usuniętych danych po upływie 7 dni; odtworzenie nie przywraca usuniętych danych do dostępnego systemu. Po restarcie wracają ostatnie pola i korekty szkicu bez obrazu; inne konto nie może ich odczytać, a zatwierdzenie/anulowanie/wylogowanie kończy szkic.
- **Otwarte szczegóły:** narzędzia, częstotliwość i lokalizacja backupów, procedura odtworzenia z uwzględnieniem usunięć, czas zakończenia usuwania w aktywnym systemie, retencja logów oraz metadanych synchronizacji. Limit i procedury wymagają weryfikacji w rzeczywistym środowisku; nie są deklaracją obecnego działania.
- **Dowód i ograniczenia:** trzy odpowiedzi właściciela; nie wykonano retencji, backupu, odtworzenia ani usuwania danych.
- **Termin przeglądu:** przy implementacji lokalnego szkicu, usuwania konta i procedur backup/restore przed użyciem danych rzeczywistych.

## ADR-026 — emulator, lokalny backend i skala do 10 użytkowników

- **Status / data / właściciel:** przyjęta w zakresie środowiska i skali / 29 listopada 2026 / właściciel projektu, runda 11 rozmowy interaktywnej; doprecyzowuje ADR-101/102/110.
- **Problem:** testy i wymagania wydajnościowe muszą odpowiadać dostępnemu klientowi, środowisku backendu i przewidywanej skali.
- **Ustalenia właściciela:**
  1. Obecnie dostępny jest emulator Androida. Nie wskazano fizycznego telefonu, jego modelu ani wersji Androida.
  2. FastAPI i PostgreSQL działają lokalnie na komputerze dewelopera. 30 listopada 2026 właściciel potwierdził lokalny dostęp do backendu. API jest osiągalne pod `127.0.0.1` na komputerze i pod `10.0.2.2` na emulatorze Androida. W Compose PostgreSQL jest dostępny usługom wewnątrz sieci projektu.
  3. Przewidywana liczba użytkowników wynosi maksymalnie 10. Przyjmujemy tę wartość jako górną skalę planowania testów równoczesnego korzystania; nie jest to potwierdzenie obsłużenia 10 równoczesnych wywołań modelu.
- **Konsekwencje dla implementacji i testów:** pierwsze testy klienta, odczytu zdjęć, stanów offline i integracji z lokalnym API planujemy na emulatorze, zapisując konfigurację AVD i wersję Androida w dowodach testów. Adres backendu jest konfigurowalny i musi być osiągalny z klienta; localhost dewelopera nie jest tym samym kontekstem sieciowym co localhost klienta lub kontenera. Próba 10 kont powinna objąć mieszane odczyty/zapisy i izolację danych; kosztowne wyszukiwania modelowe wymagają oddzielnego profilu obciążenia. Wynik emulatora nie stanowi pomiaru zużycia baterii fizycznego telefonu ani potwierdzenia odczytu jego aparatem.
- **Kryteria przyszłej weryfikacji:** emulator łączy się z lokalnym API, loguje, wykonuje CRUD i scenariusze offline; test do 10 równoczesnych kont nie miesza danych, nie dubluje operacji i zapisuje wyniki czasów/błędów. Próba OCR obejmuje świeżą instalację bez sieci oraz zdjęcia testowe, z jawnym oznaczeniem środowiska. Cele czasowe i zasobowe wymagają pomiaru bazowego, nie są domniemaną gwarancją.
- **Otwarte szczegóły:** parametry AVD, dostęp z innych urządzeń lub sieci, termin demonstracji, obsługa równoczesnych żądań modelu i konkretne progi wydajności; fizyczny telefon nie jest obecnie wskazanym środowiskiem pomiarowym.
- **Dowód i ograniczenia:** informacja właściciela, a nie wykonana próba połączenia lub obciążenia. Nie zmieniono konfiguracji ani nie udostępniono serwera w sieci.
- **Termin przeglądu:** przy przygotowaniu scenariuszy integracyjnych, pomiaru bazowego i demonstracji.

## ADR-027 — kontrakt tożsamości, synchronizacji i usuwania (T-04)

**Przyjęto 30 listopada 2026** jako rozwinięcie ADR-016–018 i ADR-025. Implementacje i dowody odbioru opisują T-05, T-08, T-28–T-32.

| Obszar | Reguła techniczna |
| --- | --- |
| Uwierzytelnianie | W trybie Firebase Flutter przekazuje aktualny ID token w `Authorization: Bearer`. Backend weryfikuje podpis i projekt przez Firebase Admin SDK, sprawdza odwołanie oraz stan użytkownika. Błąd łączności z usługą daje błąd przejściowy, a potwierdzone odwołanie lub blokada daje `401 SESSION_REVOKED`. Tryb Firebase ma odrębną konfigurację i wyłącza wydawanie sesji przez dotychczasowe endpointy hasłowe i Google. |
| Tożsamość | Klucz zewnętrzny to projekt Firebase i UID. Powiązanie jest unikalne i przypisuje token do bieżącego `account_id` zasobów. Nowe konto hasłowe wymaga `email_verified`. Adres dotychczasowego konta wymaga dowodu jego posiadania przed powiązaniem. Migracja może użyć jednorazowego linku do wcześniej zweryfikowanego adresu lub potwierdzenia dotychczasową metodą. |
| Łączenie i usuwanie | Operacje wymagają ponownego uwierzytelnienia Firebase. Serwer sprawdza `auth_time` nie starsze niż 5 minut i zgodność UID z operacją. Świeże odświeżenie tokenu nie zastępuje ponownego logowania. Po przyjęciu usunięcia konto traci dostęp do mutacji i odczytów. Proces można dokończyć po awarii po identyfikatorze żądania, bez przywrócenia konta. |
| Potwierdzenia i usunięcia | Identyfikator operacji, skrót żądania, rezultat, identyfikator zasobu i jego wersja wystarczą do weryfikacji powtórzenia. Minimalne potwierdzenia oraz znaczniki usuniętych zasobów zachowujemy przez życie konta, ponieważ wznowienie kolejki nie ma ustalonej granicy czasowej. Usunięcie zasobu obejmuje oczyszczenie jego treści z wcześniejszych odpowiedzi utrwalonych na potrzeby ponowień. |
| Zmiany i kursory | Odczyt daje migawkę albo przyrost. Nieprzezroczysty kursor należy do jednego konta i jest ważny 30 dni. Wygasły kursor daje `410 SYNC_CURSOR_EXPIRED`. Klient pobiera nową migawkę, zachowuje kolejkę i uzgadnia konflikty przed ponowieniem z tymi samymi identyfikatorami operacji. |
| Logi i odtworzenie | Logi operacyjne rotują po 7 dniach. Zapisują czas, identyfikator żądania, szablon ścieżki i wynik. Dziennik usunięć potrzebny do odtworzenia zawiera minimalne, pseudonimizowane identyfikatory i musi być dostępny poza przywracaną kopią. Odtworzona baza pozostaje odłączona od API do zastosowania wszystkich usunięć. Dziennik można usunąć po wygaśnięciu ostatniej kopii, z której dane mogłyby wrócić. Maksymalna retencja takich kopii wynosi 7 dni. |

Scenariusze odbioru obejmują izolację kont A i B, utratę odpowiedzi po zapisaniu operacji, stary kursor wraz z oczekującą kolejką oraz odtworzenie bazy po usunięciu konta. Logika blokady sesji zachowuje kolejkę powiązaną z pierwotnym kontem. Dane odwołanego konta mogą wrócić do klienta wyłącznie po ponownym zalogowaniu do tego konta.

[Weryfikacja tokenów Firebase](https://firebase.google.com/docs/auth/admin/verify-id-tokens) i [odwoływanie sesji Firebase](https://firebase.google.com/docs/auth/admin/manage-sessions).

## ADR-028 — stan klienta Flutter i lokalna baza danych

**Przyjęto 30 listopada 2026.** `AccountController` korzysta z wbudowanego we Fluttera `ChangeNotifier`. Stan konta jest współdzielony przez zakładki. Konstruktor aplikacji umożliwia podmianę repozytorium i magazynu sesji w testach oraz zachowanie normalnej ścieżki uruchomienia Androida.

SQLite oddziela stan pobrany z serwera od zmian w kolejce. Wspólny klucz lokalny obejmuje adres API i identyfikator konta. Zapis lokalny obejmuje widoczną zmianę oraz wpis kolejki w jednej transakcji. Po potwierdzeniu operacji nowe zasoby, kursor i usunięcie operacji z kolejki zatwierdzają się razem. Magazyn systemowy przechowuje poświadczenia. Otwarte okna z danymi konta zamykają się po odwołaniu sesji, a dane konta pozostają w lokalnej bazie.

Otwarta aplikacja sprawdza synchronizację co 20 sekund oraz przy uruchomieniu, wznowieniu i żądaniu użytkownika. Testy SQLite i integracja z lokalnym PostgreSQL obejmują restart, izolację, potwierdzenia i konflikt wersji. [Testy klienta](../app/test/account_sync_test.dart)

## Decyzje otwarte przed implementacją odpowiednich etapów

| ID | Pytanie i moment rozstrzygnięcia | Warianty do porównania | Kryteria i dowód wymagany do zamknięcia |
| --- | --- | --- | --- |
| ADR-101 | Wersje Pythona/FastAPI, układ katalogów backendu, ASGI, konfiguracja i sposób uruchamiania usługi — przed pierwszym endpointem | Wspierane wersje Pythona/FastAPI; proces lokalny lub kontenery | Minimalny endpoint z walidacją i testem; czysty start w docelowym on-premise środowisku oraz CI; konfiguracja bez sekretów. |
| ADR-102 | Wersja PostgreSQL, narzędzie migracji, backup i odtworzenie — przed CRUD profilu | Wspierane wersje PostgreSQL i narzędzia migracji | Próba relacji profil–plan–dziennik, migracja na pustej bazie i aktualizacja, kopia i odtworzenie w on-premise środowisku. |
| ADR-103 | Przegląd T-02 zakończono 30 listopada 2026. Automatyczne użycie AniaGotuje i przetwarzanie treści pozostają domyślnie wyłączone. | Zakres dopuszczalnego pobierania, limity i retencję potwierdzić z wydawcą przed włączeniem adaptera. | [Wynik przeglądu, źródła i testy](integracje-zewnetrzne.md#publiczne-przepisy). |
| ADR-104 | 30 listopada 2026 po próbie T-03 wybrano Open Food Facts dla produktów markowych i USDA FoodData Central SR Legacy dla podstawowych składników. | Oba źródła mieszczą się w budżecie 0 zł. Wdrożenie adaptera i zasad cache obejmuje T-12. | [Próba 10 polskich produktów i 5 składników](integracje-zewnetrzne.md#dane-żywieniowe). |
| ADR-105 | Pozostałe szczegóły rachunku — przed RF-M11; część opakowania i częściowe sumy dnia w ADR-020, masa gotowego dania, zweryfikowane miary domowe i brak korekt strat w MVP w ADR-023 | Konkretne źródła i wersje przeliczników, warunki miar, zachowanie masy przygotowanego dania, formaty danych, precyzja i zaokrąglanie | Przykłady referencyjne i testy ADR-020/023; jawne źródła przeliczników; brak ukrytej konwersji surowy/gotowany i korekt strat. |
| ADR-106 — konto | Pozostałe szczegóły migracji i uwierzytelniania — przed wdrożeniem Firebase/RF-M01; trwała sesja przyjęta powyżej, zasady kont w ADR-016, ustawienie hasła i usuwanie konta w ADR-017 | Pierwsze logowanie i weryfikacja dotychczasowego użytkownika, kontrakt tokenów z API, odzyskiwanie dostępu i szczegóły usuwania konta; jednorazowe ustawienie nowego hasła przez link email jest już dopuszczone | Test zachowania danych po migracji, rejestracji, weryfikacji email, izolacji kont, połączenia metod i usuwania. Implementacja sesji musi dodatkowo wykazać automatyczne odnowienie, odwołanie oraz bezpieczne przechowywanie poświadczeń. |
| ADR-107 — wykonanie | Wybór i weryfikacja lokalnego silnika OCR — przed RF-M18; działanie offline od pierwszego użycia, brak retencji zdjęć po zatwierdzeniu i aparat/galeria są przyjęte w ADR-019 | Silniki lokalne z modelami dostępnymi po instalacji, biblioteka aparatu i systemowy wybór zdjęcia; ocena licencji i obsługiwanych urządzeń | Próba polskich tabel na świeżej instalacji bez sieci, jakość odczytu, rozmiar/pamięć/czas, uprawnienia i usunięcie kopii obrazu bez naruszenia oryginału. |
| ADR-109 | Słownik alergenów i niepewność — przed rankingiem RF-M14 | Reguły jawnych składników oraz ich synonimów, manualna weryfikacja | Zestaw przypadków z alergenami ukrytymi i brakami składu; zero fałszywych deklaracji „bezpieczne” na próbce. |
| ADR-110 | Budżety wydajności i zasobów — przed stabilizacją MVP; emulator, lokalny backend i skala do 10 użytkowników przyjęte w ADR-026 | Parametry AVD, mieszane obciążenie API i osobny profil wyszukiwań modelowych; progi czasu, transferu, pamięci i kosztu; pomiary telefonu po wskazaniu urządzenia | Pomiar bazowy w zapisanym środowisku, jawna obsługa przeciążenia i limity uzgodnione na podstawie wyników; emulator nie zastępuje pomiaru baterii telefonu. |
| ADR-111 — wykonanie | Pozostałe szczegóły retencji i prywatności — przed danymi rzeczywistymi; historia do ręcznego usunięcia, backup do 7 dni i lokalny szkic pól OCR przyjęte w ADR-025 | Narzędzia i lokalizacja backupów, bezpieczne odtworzenie, czas usunięcia z aktywnego systemu, retencja logów i metadanych synchronizacji; retencja obrazów po zatwierdzeniu w ADR-019 | Mapa danych, weryfikacja rotacji do 7 dni, odtworzenie bez przywracania usuniętych danych, izolacja i cykl życia szkicu, informacja dla użytkownika. |

## Kolejność rozstrzygnięć

Zgodnie z ADR-014 pierwszym krokiem T-05 jest model danych v0.1 i jego przegląd; dopiero potem doprecyzowanie formatów API i OpenAPI. Równolegle można dopracować środowisko ADR-101–102 i pozostałe kwestie konta z ADR-106. Przyjętych zasad zachowania sieci, wyszukiwania i offline nie trzeba wybierać ponownie. Dla przepisów ADR-012 wskazuje AniaGotuje.pl, a ADR-103 nadal dotyczy produkcyjnego użycia źródła. ADR-104–105 odblokowują rachunek, ADR-109 oznaczenie zgodności, a ADR-019 określa zakres aparatu i OCR; ADR-107 wymaga wyboru silnika i próby technicznej. ADR-108 wymaga realizacji lokalnej bazy, kolejki i testów konfliktów z doprecyzowaniami ADR-018. ADR-110–111 wymagają pomiarów oraz pełnych zasad przed odbiorem MVP. Każdy wybór dostawcy trafia także do [integracji zewnętrznych](integracje-zewnetrzne.md).
